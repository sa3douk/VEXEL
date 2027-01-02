import SwiftUI
import AVFoundation
import MediaPlayer
import AVKit
import UIKit

// MARK: - Playback host
//
// One object owns the AVPlayer so the picture can move between the inline view
// and the full-screen one without the video restarting.
final class PlayerHost: ObservableObject {
    let player = AVPlayer()

    @Published var isPlaying = false
    @Published var progress: Double = 0
    @Published var duration: Double = 0
    @Published var buffering = false
    @Published var failed: String?
    @Published var speed: Double = 1
    @Published var qualityCap: Int?          // bits per second handed to AVPlayer
    @Published var qualityLabel: String?

    var onEnded: (() -> Void)?
    var onProgress: ((Double) -> Void)?

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var loadedURL: URL?
    private var lastSeekAt = Date.distantPast
    private var interruptionObserver: NSObjectProtocol?
    private var backgroundObserver: NSObjectProtocol?
    private var wasPlayingBeforeInterruption = false

    /// false (the default) means audio stops the moment the app leaves the screen
    var backgroundAudio: Bool = false

    /// The player on screen, for the lock screen and headphone buttons.
    private static weak var activeHost: PlayerHost?
    private static var remoteReady = false

    private var nowTitle: String = ""
    private var nowChannel: String = ""

    init() {
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        PlayerHost.activeHost = self
        PlayerHost.setUpRemoteCommands()
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            // headphones pulled out: stop rather than blast the speaker
            if reason == .oldDeviceUnavailable { self.pause() }
        }
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("UIApplicationDidEnterBackgroundNotification"), object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, !self.backgroundAudio else { return }
            self.pause()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let kind = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch kind {
            case .began:
                // an incoming call: pause, and remember to pick up where it stopped
                self.wasPlayingBeforeInterruption = self.isPlaying
                self.player.pause()
                self.isPlaying = false
            case .ended:
                let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
                if self.wasPlayingBeforeInterruption,
                   AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                    self.play()
                }
                self.wasPlayingBeforeInterruption = false
            @unknown default:
                break
            }
        }
    }

    func load(_ url: URL, autoplay: Bool) {
        guard loadedURL != url else { return }
        loadedURL = url
        activateSession()
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        failed = nil
        progress = 0
        duration = 0
        attachObservers(item)
        if autoplay { play() }
    }

    private var lastPublish = Date.distantPast

    func attachObservers(_ item: AVPlayerItem) {
        detachObservers()
        // twice a second is plenty for a scrubber, and every publish redraws
        // the player: publishing per frame was what made it feel heavy
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            guard let self = self else { return }
            let total = self.player.currentItem?.duration.seconds ?? 0
            guard total.isFinite, total > 0 else { return }
            self.duration = total
            let value = time.seconds / total
            guard !value.isNaN else { return }
            let clamped = min(1, max(0, value))
            guard abs(clamped - self.progress) > 0.0005 else { return }
            self.progress = clamped
            self.onProgress?(clamped)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            // dragging the scrubber to the end must not start the next video
            guard Date().timeIntervalSince(self.lastSeekAt) > 1.2 else { return }
            self.isPlaying = false
            self.progress = 1
            self.onEnded?()
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                switch item.status {
                case .failed:
                    self?.failed = item.error?.localizedDescription ?? TR("مش قادر أشغّل الفيديو")
                    self?.buffering = false
                case .readyToPlay:
                    self?.failed = nil
                    let seconds = item.duration.seconds
                    if seconds.isFinite, seconds > 0 { self?.duration = seconds }
                default:
                    break
                }
            }
        }
        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            DispatchQueue.main.async {
                self?.buffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
                self?.isPlaying = player.timeControlStatus == .playing
            }
        }
    }

    deinit {
        if let o = backgroundObserver { NotificationCenter.default.removeObserver(o) }
        if let o = interruptionObserver { NotificationCenter.default.removeObserver(o) }
    }

    private func detachObservers() {
        if let t = timeObserver { player.removeTimeObserver(t) }
        timeObserver = nil
        if let e = endObserver { NotificationCenter.default.removeObserver(e) }
        endObserver = nil
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
    }

    private func activateSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // soloAmbient is silenced by the silent switch and by leaving the app;
            // playback keeps going, which is only what was asked for when the
            // background-audio setting is on
            try session.setCategory(backgroundAudio ? .playback : .soloAmbient, mode: .moviePlayback)
            try session.setActive(true)
        } catch { }
    }

    /// Called when the setting changes, including while a video is playing.
    func setBackgroundAudio(_ on: Bool) {
        backgroundAudio = on
        if player.currentItem != nil { activateSession() }
    }

    func play() {
        if player.currentItem == nil { return }
        player.play()
        player.rate = Float(speed)
        isPlaying = true
        publishNowPlaying()
    }

    /// Title and channel for the lock screen and the Now Playing card.
    func setNowPlaying(title: String, channel: String) {
        nowTitle = title
        nowChannel = channel
        publishNowPlaying()
    }

    private func publishNowPlaying() {
        var info: [String: Any] = [
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? speed : 0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0
        ]
        if !nowTitle.isEmpty { info[MPMediaItemPropertyTitle] = nowTitle }
        if !nowChannel.isEmpty { info[MPMediaItemPropertyArtist] = nowChannel }
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private static func setUpRemoteCommands() {
        guard !remoteReady else { return }
        remoteReady = true
        let centre = MPRemoteCommandCenter.shared()
        centre.playCommand.addTarget { _ in
            PlayerHost.activeHost?.play()
            return .success
        }
        centre.pauseCommand.addTarget { _ in
            PlayerHost.activeHost?.pause()
            return .success
        }
        centre.togglePlayPauseCommand.addTarget { _ in
            PlayerHost.activeHost?.toggle()
            return .success
        }
        centre.changePlaybackPositionCommand.addTarget { event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent,
                  let host = PlayerHost.activeHost else { return .commandFailed }
            host.seek(to: e.positionTime)
            return .success
        }
        centre.nextTrackCommand.addTarget { _ in
            PlayerHost.activeHost?.onEnded?()
            return .success
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
        publishNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func skip(_ delta: Double) {
        let target = player.currentTime().seconds + delta
        seek(to: max(0, min(target, duration > 0 ? duration : target)))
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        lastSeekAt = Date()
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        if duration > 0 { progress = min(1, max(0, seconds / duration)) }
    }

    func seek(fraction: Double) {
        guard duration > 0 else { return }
        seek(to: fraction * duration)
    }

    func setSpeed(_ value: Double) {
        speed = value
        if isPlaying { player.rate = Float(value) }
    }

    func setQuality(_ quality: StreamQuality?) {
        qualityCap = quality?.bitrate
        qualityLabel = quality?.label
        if let cap = quality?.bitrate, cap > 0 {
            player.currentItem?.preferredPeakBitRate = Double(cap)
        } else {
            player.currentItem?.preferredPeakBitRate = 0
        }
    }

    func stop() {
        player.pause()
        detachObservers()
        player.replaceCurrentItem(with: nil)
        loadedURL = nil
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        if PlayerHost.activeHost === self { PlayerHost.activeHost = nil }
    }

    func currentTime() -> Double { player.currentTime().seconds }
}

// MARK: - The picture
struct PlayerLayerView: UIViewRepresentable {
    let host: PlayerHost

    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView()
        v.attach(host.player)
        PlayerUIView.current = v
        return v
    }

    var fill: Bool = false

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.attach(host.player)
        uiView.playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }
}

final class PlayerUIView: UIView {
    /// The player on screen, so the picture-in-picture button can reach it.
    static weak var current: PlayerUIView?

    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    private var pip: AVPictureInPictureController?

    func attach(_ player: AVPlayer) {
        if playerLayer.player !== player { playerLayer.player = player }
        if pip == nil, AVPictureInPictureController.isPictureInPictureSupported() {
            pip = AVPictureInPictureController(playerLayer: playerLayer)
        }
    }

    var pipPossible: Bool { pip?.isPictureInPicturePossible ?? false }
    var pipActive: Bool { pip?.isPictureInPictureActive ?? false }

    func togglePiP() {
        guard let pip else { return }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else if pip.isPictureInPicturePossible {
            pip.startPictureInPicture()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        playerLayer.videoGravity = .resizeAspect
        backgroundColor = .black
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

// MARK: - Player chrome
/// Screenshot-only switches, set from the launch arguments.
enum NXDebug {
    static var forceRipple = false
    /// CI only: open settings scrolled to the audio card so it can be photographed
    static var scrollSettingsToAudio = false
}

struct NXPlayer: View {
    @ObservedObject var host: PlayerHost
    var url: URL?
    var poster: URL?
    var source: String?
    var durationHint: Double = 0
    var qualities: [StreamQuality] = []
    var autoplay: Bool = true
    @Binding var fullscreen: Bool
    var onNext: (() -> Void)? = nil
    var onProgress: ((Double) -> Void)? = nil
    var onRetry: (() -> Void)? = nil
    var loadingStream: Bool = false
    var tracks: [PipedSubtitle] = []

    @ObservedObject private var captions = CaptionStore.shared

    @State private var controlsVisible = true
    @State private var hideWork: DispatchWorkItem?
    @State private var dragFraction: Double? = nil
    @State private var ripple: (side: Int, id: Int)? = nil
    @State private var wantsPlayback = false

    private var displayProgress: Double { dragFraction ?? host.progress }
    private var totalDuration: Double { host.duration > 0 ? host.duration : durationHint }

    var body: some View {
        ZStack {
            Color.black
            if url != nil {
                PlayerLayerView(host: host, fill: fullscreen)
            } else {
                RemoteImage(url: poster, radius: 0)
                    .opacity(0.95)
            }

            if url == nil {
                playBadge
            }

            // tap targets: centre = controls, sides = 10s
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).onTapGesture(count: 2) { jump(-10) }
                Color.clear.contentShape(Rectangle()).onTapGesture { toggleControls() }
                Color.clear.contentShape(Rectangle()).onTapGesture(count: 2) { jump(10) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .zIndex(0)

            if let r = ripple {
                HStack {
                    if r.side < 0 { skipPill(r.side) }
                    Spacer()
                    if r.side > 0 { skipPill(r.side) }
                }
                .padding(.horizontal, 26)
                .allowsHitTesting(false)
                .id(r.id)
            }

            if captions.enabled, let line = captions.text(at: displayProgress * totalDuration) {
                VStack {
                    Spacer(minLength: 0)
                    Text(line)
                        .font(NX.ar(14, .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.62))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(.horizontal, 20)
                        .padding(.bottom, controlsVisible ? 96 : 24)
                }
                .allowsHitTesting(false)
            }

            if host.buffering {
                ProgressView().tint(.white).scaleEffect(1.2)
            }

            if let message = host.failed {
                errorState(message)
            }

            if controlsVisible, host.failed == nil {
                chrome
                    .zIndex(3)
                    .allowsHitTesting(true)
            }
        }
        .aspectRatio(fullscreen ? nil : 16 / 9, contentMode: .fit)
        .frame(maxWidth: fullscreen ? .infinity : nil, maxHeight: fullscreen ? .infinity : nil)
        .background(Color.black)
        .ignoresSafeArea(fullscreen ? .all : [])
        .onAppear {
            // when a video ends the player asks for the next one, the same way
            // the lock-screen next button does
            host.onEnded = onNext
            host.onProgress = onProgress
            if let u = url { host.load(u, autoplay: autoplay) }
            scheduleHide()
            if NXDebug.forceRipple { ripple = (side: 1, id: 1) }
        }
        .onChange(of: url) { newValue in
            guard let u = newValue else { return }
            let shouldPlay = autoplay || wantsPlayback
            host.load(u, autoplay: shouldPlay)
            if shouldPlay {
                host.play()          // a resolved stream always starts playing
                wantsPlayback = false
            }
        }
    }

    // MARK: pieces

    /// While nothing is resolved this is a loading state; a tap on it asks for
    /// the stream again, and the play is queued so one tap is always enough.
    private var playBadge: some View {
        Button {
            wantsPlayback = true
            onRetry?()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.35))
                    .frame(width: 60, height: 60)
                if loadingStream {
                    ProgressView().tint(.white).scaleEffect(1.1)
                } else {
                    NXIcon(name: "play", size: 26, color: .white)
                }
            }
            .frame(width: 60, height: 60)
        }
        .buttonStyle(Pressable(scale: 0.94))
    }

    /// Double-tap feedback: a burst of arrows on the side being seeked, so the
    /// gesture reads as "skip" rather than the picture jumping.
    private func skipPill(_ side: Int) -> some View {
        // three horizontal arrows on the side being seeked, the seconds under
        // them: right for forward, left for backward
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { i in
                    NXIcon(name: "back", size: 21, color: .white.opacity(0.95 - Double(i) * 0.20))
                        .rotationEffect(.degrees(side > 0 ? 180 : 0))
                }
            }
            Text("10")
                .font(NX.latin(13, .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.45))
        )
    }

    private var chrome: some View {
        VStack {
            HStack(alignment: .center, spacing: 8) {
                if fullscreen {
                    Button { setFullscreen(false) } label: {
                        NXIcon(name: "back", size: 20, color: .white)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 40, height: 40)
                            .nxGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.top, fullscreen ? 12 : max(8, topInset - 8))

            Spacer(minLength: 0)
            bottomBar
        }
        .background(
            LinearGradient(
                stops: [.init(color: .black.opacity(0.55), location: 0),
                        .init(color: .clear, location: 0.22),
                        .init(color: .clear, location: 0.55),
                        .init(color: .black.opacity(0.78), location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
        )
    }

    /// A tap on the glass is a tap on the control: the hit area is the whole
    /// 40pt circle, and a gesture (not a Button) so nothing in the player's
    /// gesture layers can swallow it.
    private func controlButton(_ icon: String, size: CGFloat = 22,
                               rotation: Double = 0,
                               label: String = "",
                               action: @escaping () -> Void) -> some View {
        NXIcon(name: icon, size: size, color: .white)
            .rotationEffect(.degrees(rotation))
            .frame(width: 40, height: 40)
            .nxGlassShape(Circle(), interactive: true)
            .frame(width: 44, height: 44)      // a 44pt touch target
            .contentShape(Circle())
            .onTapGesture { action() }
            .accessibilityLabel(Text(label.isEmpty ? icon : label))
            .accessibilityAddTraits(.isButton)
    }

    /// status bar height on the device, so the top row never sits under it
    private var topInset: CGFloat {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
            .windows.first?.safeAreaInsets.top ?? 0
    }

    private func setFullscreen(_ on: Bool) {
        fullscreen = on
        OrientationGate.allowLandscape = on
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: on ? .landscapeRight : .portrait))
        }
    }

    private var pipButton: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(Color.white, lineWidth: 1.6)
                .frame(width: 22, height: 16)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color.white)
                .frame(width: 10, height: 7)
                .offset(x: 5, y: 4)
        }
        .frame(width: 40, height: 40)
        .nxGlassShape(Circle())
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .onTapGesture { PlayerUIView.current?.togglePiP() }
        .accessibilityLabel(Text(TR("صورة داخل صورة")))
        .accessibilityAddTraits(.isButton)
    }

    private var captionMenu: some View {
        Menu {
            if tracks.isEmpty {
                Text(TR("الفيديو ده مفيهوش ترجمة"))
            } else {
                Button(captions.enabled ? TR("إيقاف الترجمة") : TR("تشغيل الترجمة")) {
                    captions.enabled.toggle()
                }
                Section {
                    ForEach(Array(tracks.enumerated()), id: \.offset) { _, t in
                        Button(t.name ?? t.code ?? "") {
                            Task { await captions.load(base: t.url ?? "", language: nil, name: t.name ?? "") }
                        }
                    }
                } header: { Text(TR("اللغة")) }
                Section {
                    Button(TR("عربي")) { translateCaptions(to: "ar") }
                    Button("English") { translateCaptions(to: "en") }
                } header: { Text(TR("ترجمة")) }
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(captions.enabled ? NX.accent : Color.white, lineWidth: 1.6)
                    .frame(width: 26, height: 18)
                Text("CC")
                    .font(NX.latin(9, .bold))
                    .foregroundStyle(captions.enabled ? NX.accent : .white)
            }
            .frame(width: 40, height: 40)
            .nxGlassShape(Circle())
            .contentShape(Circle())
        }
        .accessibilityLabel(Text(TR("ترجمة")))
    }

    private func translateCaptions(to code: String) {
        guard let base = tracks.first(where: { $0.code != code })?.url ?? tracks.first?.url else { return }
        let name = code == "ar" ? TR("عربي") : "English"
        Task { await captions.load(base: base, language: code, name: name) }
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            scrubber
            // one row that always fits: the time gives way before a control does
            HStack(spacing: 8) {
                controlButton(host.isPlaying ? "pause" : "play",
                              label: host.isPlaying ? TR("إيقاف مؤقت") : TR("تشغيل")) {
                    host.toggle(); scheduleHide()
                }

                Text("\(timeText(displayProgress * totalDuration)) / \(timeText(totalDuration))")
                    .font(NX.latin(11.5, .medium)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.92))
                    .environment(\.layoutDirection, .leftToRight)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 0)

                captionMenu
                if !qualities.isEmpty { qualityMenu }
                speedMenu
                pipButton
                controlButton("full", size: 20, rotation: fullscreen ? 180 : 0,
                              label: TR("ملء الشاشة")) {
                    setFullscreen(!fullscreen)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private var scrubber: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.24)).frame(height: 3)
                Capsule().fill(Color.white.opacity(0.42))
                    .frame(width: w * min(1, displayProgress + 0.02), height: 3)
                Capsule().fill(NX.accent)
                    .frame(width: w * displayProgress, height: 3)
                Circle().fill(NX.accent)
                    .frame(width: dragFraction == nil ? 9 : 14, height: dragFraction == nil ? 9 : 14)
                    .offset(x: max(0, w * displayProgress - (dragFraction == nil ? 4.5 : 7)))
                    .shadow(color: NX.accent.opacity(0.75), radius: 5)
            }
            .frame(height: geo.size.height, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        dragFraction = min(1, max(0, v.location.x / w))
                        cancelHide()
                    }
                    .onEnded { _ in
                        if let f = dragFraction { host.seek(fraction: f) }
                        dragFraction = nil
                        scheduleHide()
                    }
            )
        }
        .frame(height: 18)
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }

    private var qualityMenu: some View {
        Menu {
            Button { host.setQuality(nil) } label: {
                Label(TR("تلقائي"), systemImage: host.qualityCap == nil ? "checkmark" : "")
            }
            ForEach(qualities, id: \.self) { q in
                Button { host.setQuality(q) } label: {
                    Text(q.label)
                }
            }
        } label: {
            Text(host.qualityLabel ?? TR("تلقائي"))
                .font(NX.ar(13, .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 11).frame(height: 30)
                .nxGlassCapsule()
        }
    }

    private var speedMenu: some View {
        Menu {
            ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { v in
                Button {
                    host.setSpeed(v)
                } label: {
                    Text(v == 1 ? TR("عادي") : String(format: "%gx", v))
                }
            }
        } label: {
            Text(host.speed == 1 ? "1x" : String(format: "%gx", host.speed))
                .font(NX.latin(13, .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 11).frame(height: 30)
                .nxGlassCapsule()
        }
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 10) {
            NXIcon(name: "info", size: 24, color: NX.accent)
            Text(TR("مش قادر أشغّل الفيديو"))
                .font(NX.ar(14, .semibold)).foregroundStyle(.white)
            Text(message)
                .font(NX.ar(11.5)).foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            if let retry = onRetry {
                Button(action: retry) {
                    Text(TR("جرّب تاني"))
                        .font(NX.ar(12, .semibold))
                        .foregroundStyle(NX.ink)
                        .padding(.horizontal, 14).frame(height: 30)
                        .background(Capsule().fill(NX.accent))
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.62)))
    }

    // MARK: behaviour

    private func jump(_ seconds: Double) {
        host.skip(seconds)
        let id = Int(Date().timeIntervalSince1970 * 1000)
        ripple = (seconds > 0 ? 1 : -1, id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if ripple?.id == id { ripple = nil }
        }
        scheduleHide()
    }

    private func toggleControls() {
        controlsVisible.toggle()
        if controlsVisible { scheduleHide() } else { cancelHide() }
    }

    private func scheduleHide() {
        cancelHide()
        let work = DispatchWorkItem {
            guard host.isPlaying else { return }
            controlsVisible = false
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
    }

    private func cancelHide() {
        hideWork?.cancel()
        hideWork = nil
    }

    private func timeText(_ t: Double) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        let s = Int(t), h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}
