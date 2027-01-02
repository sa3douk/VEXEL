import SwiftUI
import UIKit

struct WatchView: View {
    let videoID: String
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var downloads = DownloadManager.shared
    @ObservedObject private var net = NetworkMonitor.shared

    // not a StateObject on purpose: a reference the player observes on its
    // own, so the screen around it is not rebuilt four times a second
    @State private var host = PlayerHost()
    @State private var info: PipedStreamInfo?
    @State private var stream: ResolvedStream?
    @State private var loading = true
    @State private var playError: String?
    @State private var expanded = false
    @State private var fullscreen = false
    @State private var showQuality = false
    @State private var qualityTarget: PipedStreamInfo?
    @State private var currentID: String? = nil
    @State private var lastSavedProgress: Double = 0

    private var activeID: String { currentID ?? videoID }

    /// Screenshot runs open the quality sheet straight away.
    static var launchedForQuality: Bool {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-nxScreen"), i + 1 < a.count else { return false }
        return a[i + 1] == "quality"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                player

                if let i = info {
                    titleBlock(i)
                    meta(i)
                    actions(i)
                    channelRow(i)
                    relatedBlock(i)
                } else if loading {
                    watchSkeleton
                } else if let e = playError {
                    EmptyBox(icon: "info", title: TR("مش قادر أشغّل الفيديو"), subtitle: e) {
                        Task { await load() }
                    }
                    .padding(.top, 24)
                }
            }
            .padding(.bottom, NX.bottomPad + 56)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: Binding(
            get: { showQuality && qualityTarget != nil },
            set: { if !$0 { showQuality = false; qualityTarget = nil } }
        )) {
            if let target = qualityTarget {
                QualitySheet(videoID: activeID, info: target) { option in
                    downloads.start(videoID: activeID, info: target, option: option)
                    showQuality = false
                } onCancel: {
                    showQuality = false
                }
            }
        }
        .onAppear { host.backgroundAudio = store.settings.backgroundAudio }
        .onChange(of: store.settings.backgroundAudio) { host.setBackgroundAudio($0) }
        .onAppear {
            if Self.launchedForQuality, let i = info {
                qualityTarget = i
                showQuality = true
            }
        }
        .onChange(of: info?.title) { _ in
            if Self.launchedForQuality, let i = info, !showQuality {
                qualityTarget = i
                showQuality = true
            }
        }
        .fullScreenCover(isPresented: $fullscreen) {
            ZStack {
                Color.black.ignoresSafeArea()
                NXPlayer(host: host, url: stream?.url, poster: info?.thumbURL,
                         source: stream?.source, durationHint: Double(info?.duration ?? 0),
                         qualities: stream?.qualities ?? [], autoplay: false,
                         fullscreen: $fullscreen, onNext: playNext, onProgress: saveProgress,
                         onRetry: { Task { await load() } },
                         tracks: info?.subtitles ?? [])
            }
            .preferredColorScheme(.dark)
        }
        .task { await load() }
        .onChange(of: net.online) { up in
            if up, playError != nil { Task { await load() } }
        }
        .onDisappear {
            store.noteProgress(id: activeID, progress: host.progress)
            host.stop()
        }
    }

    // MARK: player

    private var player: some View {
        ZStack(alignment: .top) {
            NXPlayer(host: host,
                     url: Demo.isOn ? nil : stream?.url,
                     poster: info?.thumbURL,
                     source: stream?.source,
                     durationHint: Double(info?.duration ?? 0),
                     qualities: stream?.qualities ?? [],
                     autoplay: store.settings.autoplay,
                     fullscreen: $fullscreen,
                     onNext: playNext,
                     onProgress: saveProgress,
                     onRetry: { Task { await load() } },
                     loadingStream: loading || stream == nil,
                     tracks: info?.subtitles ?? [])
            HStack {
                Button { dismiss() } label: {
                    NXIcon(name: "back", size: 21, color: .white)
                        .rotationEffect(.degrees(Loc.shared.isRTL ? 180 : 0))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.black.opacity(0.42)))
                }
                .buttonStyle(Pressable(scale: 0.92))
                Spacer(minLength: 0)
                Text(TR("بدون إعلانات"))
                    .font(NX.ar(11, .semibold))
                    .foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 26)
                .nxGlassCapsule()
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
    }

    // MARK: text

    private func titleBlock(_ i: PipedStreamInfo) -> some View {
        Text(i.title ?? "")
            .font(NX.ar(16.5, .semibold))
            .lineSpacing(4)
            .foregroundStyle(NX.text)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.top, 14)
    }

    private func meta(_ i: PipedStreamInfo) -> some View {
        HStack(spacing: 6) {
            if let v = i.views, v > 0 {
                Text(Loc.shared.views(v)).font(NX.ar(12.5)).foregroundStyle(NX.text3)
                MetaDot()
            }
            Text(i.uploadDate ?? i.uploaded.map { relativeDate($0) } ?? "")
                .font(NX.ar(12.5)).foregroundStyle(NX.text3)
            if let q = host.qualityLabel ?? stream?.qualities.first?.label {
                MetaDot()
                Text(q).font(NX.ar(12, .medium)).foregroundStyle(NX.text3)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, NX.hpad)
        .padding(.top, 6)
    }

    private func actions(_ i: PipedStreamInfo) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                Button {
                    store.toggleLiked(activeID)
                } label: {
                    HStack(spacing: 6) {
                        NXIcon(name: "like", size: 16, color: store.isLiked(activeID) ? NX.accent : NX.text)
                        Text(compactNumber((i.likes ?? 0) + (store.isLiked(activeID) ? 1 : 0)))
                            .font(NX.ar(12, .semibold))
                            .foregroundStyle(store.isLiked(activeID) ? NX.accent : NX.text)
                    }
                    .padding(.horizontal, 11).frame(height: 34).fixedSize()
                }
                .buttonStyle(Pressable(scale: 0.96))
            }
            .nxGlassCapsule(interactive: true)

            ShareLink(item: watchURL) {
                ActionLabel(icon: "share", title: TR("مشاركة"))
            }
            .buttonStyle(Pressable(scale: 0.96))

            downloadControl(i)

            Menu {
                Button(store.isSaved(activeID) ? TR("شيله من المحفوظات") : TR("حفظ")) {
                    store.toggleSave(id: activeID, title: i.title ?? "", channel: i.uploader ?? "",
                                     channelID: i.channelID, duration: i.duration)
                }
                if !store.playlists.isEmpty {
                    Section {
                        ForEach(store.playlists) { pl in
                            Button(pl.name) {
                                store.add(VideoLite(id: activeID, title: i.title ?? "",
                                                    channelName: i.uploader ?? "",
                                                    channelID: i.channelID, duration: i.duration,
                                                    viewedAt: nil, progress: nil), to: pl.id)
                            }
                        }
                    } header: { Text(TR("أضف لقائمة")) }
                }
                Button(TR("قائمة تشغيل جديدة")) {
                    store.createPlaylist(named: TR("قائمة جديدة"))
                }
            } label: {
                ActionLabel(icon: "save", title: store.isSaved(activeID) ? TR("محفوظ") : TR("حفظ"),
                            on: store.isSaved(activeID))
            }
            .buttonStyle(Pressable(scale: 0.96))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        }
        .padding(.top, 12)
    }

    private func channelRow(_ i: PipedStreamInfo) -> some View {
        HStack(spacing: 10) {
            NavigationLink(value: Route.channel(i.channelID ?? "")) {
                ChannelAvatar(spec: i.uploaderAvatar, size: 36)
            }
            .buttonStyle(Pressable())

            NavigationLink(value: Route.channel(i.channelID ?? "")) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(shortChannel(i.uploader))
                        .font(NX.ar(13.5, .semibold)).foregroundStyle(NX.text).lineLimit(1)
                    Text(Loc.shared.subscribers(i.uploaderSubscriberCount ?? 0))
                        .font(NX.ar(11.5)).foregroundStyle(NX.text3).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(Pressable())

            Spacer(minLength: 6)

            Button {
                store.toggleSub(channelID: i.channelID, name: i.uploader, avatar: i.uploaderAvatar,
                                subscribers: i.uploaderSubscriberCount)
            } label: {
                Text(store.isSubscribed(i.channelID) ? TR("مشترك") : TR("اشترك"))
                    .font(NX.ar(14.5, .semibold))
                    .lineLimit(1)
                    .foregroundStyle(store.isSubscribed(i.channelID) ? NX.text2 : NX.ink)
                    .padding(.horizontal, 16).frame(height: 36)
                    .nxGlassCapsule(tint: store.isSubscribed(i.channelID) ? nil : NX.accent.opacity(0.75), interactive: true)
            }
            .buttonStyle(Pressable(scale: 0.96))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private func relatedBlock(_ i: PipedStreamInfo) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let rel = i.relatedStreams ?? []
            if !rel.isEmpty {
                SectionHeader(title: TR("التالي")).padding(.top, 22)
                ForEach(rel.prefix(14)) { r in
                    // plays in place instead of pushing a second watch screen,
                    // so the back button always returns to where he came from
                    Button {
                        guard let id = r.videoID, id != activeID else { return }
                        currentID = id
                        host.stop()          // the previous video stops before the next one starts
                        Task { await load() }
                    } label: {
                        VideoRow(item: r)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Pressable())
                }
            }
        }
    }

    private var watchSkeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            SkeletonBar(width: 0.9, height: 16)
            SkeletonBar(width: 0.45, height: 11)
            HStack(spacing: 10) {
                Circle().fill(Color.white.opacity(0.06)).frame(width: 36, height: 36)
                SkeletonBar(width: 0.4, height: 12)
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    // MARK: data

    private func load() async {
        loading = true
        playError = nil
        CaptionStore.shared.reset()
        if Demo.isOn {
            info = Demo.streamInfo(videoID) ?? Demo.streamInfo(Demo.videos.first?.videoID ?? "")
            loading = false
            return
        }
        if let local = downloads.localURL(for: activeID) {
            let saved = downloads.item(activeID)
            var offline = PipedStreamInfo()
            offline.title = saved?.title
            offline.uploader = saved?.channel
            offline.thumbnailUrl = saved?.thumb
            offline.duration = saved?.duration
            info = offline
            stream = ResolvedStream(url: local, source: TR("منزّل"), isHLS: false, qualities: [])
            host.load(local, autoplay: store.settings.autoplay)
            loading = false
            return
        }
        do {
            let fetched = try await API.watch(activeID)
            info = fetched
            store.noteWatch(id: activeID, title: fetched.title ?? "", channel: fetched.uploader ?? "",
                            channelID: fetched.channelID, duration: fetched.duration)
            if let resolved = await StreamResolver.resolve(fetched, videoID: activeID) {
                stream = resolved
                // start it here rather than waiting for a view diff: one path,
                // always with the same autoplay decision
                host.load(resolved.url, autoplay: store.settings.autoplay)
                host.setNowPlaying(title: fetched.title ?? "", channel: fetched.uploader ?? "")
                if let p = store.savedProgress(activeID), let d = fetched.duration, d > 0 {
                    host.seek(to: p * Double(d))
                }
                if let best = resolved.qualities.first { host.setQuality(nil); host.qualityLabel = best.label }
            } else {
                playError = TR("السيرفرات العامة مش قادرة تجيب الفيديو ده دلوقتي. جرّب فيديو تاني أو افتحه في يوتيوب.")
            }
        } catch {
            playError = (error as? LocalizedError)?.errorDescription ?? TR("مش قادر أجيب الفيديو ده")
            info = nil
        }
        loading = false

    }


    // MARK: - downloads

    @ViewBuilder
    private func downloadControl(_ i: PipedStreamInfo) -> some View {
        let item = downloads.item(activeID)
        if let item, item.isActive || item.state == .paused {
            // a live bar with the real percentage, not just an icon
            Button {
                if item.state == .paused { downloads.resume(item.id) } else { downloads.pause(item.id) }
            } label: {
                DownloadProgressLabel(progress: item.progress,
                                      text: item.state == .merging ? TR("دمج") : Fmt.percent(item.progress),
                                      paused: item.state == .paused,
                                      failed: false)
            }
            .buttonStyle(Pressable(scale: 0.96))
        } else if let item, item.state == .completed {
            ActionLabel(icon: "check", title: TR("منزّل"), on: true)
        } else if let item, item.state == .failed {
            Button {
                qualityTarget = i
                showQuality = true
            } label: {
                DownloadProgressLabel(progress: 0, text: TR("فشل · جرّب"), paused: false, failed: true)
            }
            .buttonStyle(Pressable(scale: 0.96))
        } else {
            Button {
                qualityTarget = i
                showQuality = true
            } label: {
                ActionLabel(icon: "download", title: TR("تنزيل"), on: false)
            }
            .buttonStyle(Pressable(scale: 0.96))
        }
    }

    private func fileSize(_ bytes: Int64) -> String { Fmt.bytes(bytes) }

    /// Keeps the resume point current while the video plays, not only when the
    /// screen is left, so a kill mid-video does not lose the position.
    private func saveProgress(_ p: Double) {
        guard abs(p - lastSavedProgress) > 0.04 else { return }
        lastSavedProgress = p
        store.noteProgress(id: activeID, progress: p)
    }

    /// The link to share, built without force unwrapping anything from the network.
    private var watchURL: URL {
        let safe = activeID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://www.youtube.com/watch?v=\(safe)") ?? URL(string: "https://www.youtube.com")!
    }

    /// Autoplay: the next related video replaces this one in place, so the
    /// back button still returns to where the user came from.
    private func playNext() {
        guard store.settings.autoplay,
              let next = info?.relatedStreams?.first(where: { $0.videoID != activeID })?.videoID else { return }
        currentID = next
        stream = nil
        host.stop()
        Task { await load() }
    }
}
