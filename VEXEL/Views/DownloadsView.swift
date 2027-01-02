import SwiftUI

/// Everything on the device: progress for what is still coming down, and the
/// finished files that play without a network.
struct DownloadsView: View {
    @ObservedObject private var manager = DownloadManager.shared
    @ObservedObject private var loc = Loc.shared
    @Environment(\.dismiss) private var dismiss

    @State private var playing: DownloadItem?

    var body: some View {
        VStack(spacing: 0) {
            header
            if manager.items.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(manager.items) { item in
                            row(item)
                        }
                    }
                    .padding(.horizontal, NX.hpad)
                    .padding(.top, 12)
                    .padding(.bottom, NX.bottomPad + 24)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(AmbientBackground())
        .environment(\.layoutDirection, loc.layout)
        .onAppear { manager.seedDemoIfNeeded() }
        .fullScreenCover(item: $playing) { item in
            OfflinePlayerView(item: item) { playing = nil }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button { dismiss() } label: {
                NXIcon(name: "back", size: 20, color: NX.text)
                    .rotationEffect(.degrees(loc.isRTL ? 180 : 0))
                    .frame(width: 40, height: 40)
            }
            .nxGlassButton()
            Spacer(minLength: 0)
            VStack(spacing: 1) {
                Text(TR("التحميلات"))
                    .font(NX.ar(15.5, .semibold))
                    .foregroundStyle(NX.text)
                if manager.totalBytes > 0 {
                    Text(sizeLabel(manager.totalBytes))
                        .font(NX.ar(10.5))
                        .foregroundStyle(NX.text3)
                }
            }
            Spacer(minLength: 0)
            if !manager.items.isEmpty {
                Menu {
                    Button(role: .destructive) { manager.deleteAll() } label: {
                        Label(TR("مسح كل التحميلات"), systemImage: "trash")
                    }
                } label: {
                    NXIcon(name: "more", size: 18, color: NX.text)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Color.white.opacity(0.07)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                }
                .buttonStyle(Pressable(scale: 0.94))
            } else {
                Color.clear.frame(width: 34, height: 34)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var empty: some View {
        VStack(spacing: 12) {
            NXIcon(name: "download", size: 34, color: NX.text3)
            Text(TR("مفيش تحميلات لسه"))
                .font(NX.ar(15, .semibold))
                .foregroundStyle(NX.text)
            Text(TR("نزّل أي فيديو من شاشة المشاهدة وهتلاقيه هنا، بيشتغل من غير نت."))
                .font(NX.ar(12.5))
                .foregroundStyle(NX.text3)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if item.isDone { playing = item }
                } label: {
                    ZStack {
                        RemoteImage(url: URL(string: item.thumb ?? ""), radius: 10)
                            .frame(width: 96, height: 56)
                        if item.isDone {
                            NXIcon(name: "play", size: 18, color: .white)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(Color.black.opacity(0.55)))
                        }
                    }
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(NX.ar(13, .semibold))
                        .foregroundStyle(NX.text)
                        .lineLimit(2)
                        .contentShape(Rectangle())
                        .onTapGesture { if item.isDone { playing = item } }
                    HStack(spacing: 6) {
                        if let q = item.quality {
                            Text(q).font(NX.ar(11, .semibold)).foregroundStyle(NX.accent)
                        }
                        Text(stateText(item))
                            .font(NX.ar(11))
                            .foregroundStyle(NX.text3)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)

                controls(item)
            }

            if item.state == .downloading || item.state == .paused || item.state == .merging {
                VStack(spacing: 5) {
                    GeometryReader { geo in
                        ZStack(alignment: loc.isRTL ? .trailing : .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(NX.accent)
                                .frame(width: max(6, geo.size.width * item.progress))
                        }
                    }
                    .frame(height: 5)
                    HStack {
                        Text(Fmt.percent(item.progress))
                        if item.state == .downloading, let speed = manager.speeds[item.id], speed > 0 {
                            Text("·")
                            Text(speedLabel(speed))
                            // the dot only when there is an estimate to follow it
                            if item.total > item.bytes, let s = manager.speeds[item.id], s > 1 {
                                Text("·")
                                Text(etaLabel(item))
                            }
                        }
                        Spacer(minLength: 0)
                        if item.total > 0 { Text(sizeLabel(item.total)) }
                    }
                    .font(NX.ar(10.5))
                    .foregroundStyle(NX.text3)
                }
            }

            if let error = item.error, item.state == .failed {
                Text(error)
                    .font(NX.ar(11.5))
                    .foregroundStyle(Color.red.opacity(0.85))
                    .lineLimit(2)
            }
        }
        .padding(12)
        .background(cardSurface)
    }

    private func controls(_ item: DownloadItem) -> some View {
        HStack(spacing: 6) {
            switch item.state {
            case .downloading:
                iconButton("pause") { manager.pause(item.id) }
            case .paused:
                iconButton("play") { manager.resume(item.id) }
            case .failed:
                iconButton("download", TR("جرّب التنزيل تاني")) { retry(item) }
            case .merging:
                ProgressView().scaleEffect(0.7).frame(width: 32, height: 32)
            case .queued:
                ProgressView().scaleEffect(0.7).frame(width: 32, height: 32)
            case .completed:
                EmptyView()
            }
            iconButton("trash", TR("امسح التنزيل")) { manager.delete(item.id) }
        }
    }

    private func iconButton(_ icon: String, _ label: String = "", _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            NXIcon(name: icon, size: 16, color: NX.text)
                .frame(width: 40, height: 40)
                .contentShape(Circle())
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(Pressable(scale: 0.94))
        .accessibilityLabel(Text(label.isEmpty ? icon : label))
    }

    /// A failed download can be started again from here: the stream list is
    /// fetched once more and the same quality is used when it still exists.
    private func retry(_ item: DownloadItem) {
        Task {
            guard let info = try? await API.watch(item.id) else { return }
            let options = DownloadManager.options(for: info)
            let pick = options.first { $0.label == item.quality } ?? options.first
            if let pick { manager.start(videoID: item.id, info: info, option: pick) }
        }
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.white.opacity(0.045))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }

    // MARK: - text

    private func stateText(_ item: DownloadItem) -> String {
        switch item.state {
        case .queued: return TR("في الانتظار")
        case .downloading: return TR("جاري التنزيل")
        case .paused: return TR("متوقف مؤقتًا")
        case .merging: return TR("بيتم الدمج…")
        case .completed: return "\(TR("منزّل")) · \(sizeLabel(item.bytes))"
        case .failed: return TR("فشل التنزيل")
        }
    }

    private func sizeLabel(_ bytes: Int64) -> String { Fmt.bytes(bytes) }

    private func speedLabel(_ bytesPerSecond: Double) -> String { Fmt.speed(bytesPerSecond) }

    private func etaLabel(_ item: DownloadItem) -> String {
        guard let speed = manager.speeds[item.id], speed > 1, item.total > item.bytes else { return "" }
        return Fmt.eta(Int(Double(item.total - item.bytes) / speed))
    }
}

/// Plays a finished download straight from the device.
struct OfflinePlayerView: View {
    let item: DownloadItem
    var onClose: () -> Void

    @StateObject private var host = PlayerHost()
    @State private var fullscreen = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button(action: onClose) {
                        NXIcon(name: "back", size: 20, color: .white)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.black.opacity(0.42)))
                    }
                    .buttonStyle(Pressable(scale: 0.92))
                    Spacer(minLength: 0)
                    Text(item.quality ?? "")
                        .font(NX.ar(11, .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer(minLength: 0)
                NXPlayer(host: host,
                         url: DownloadManager.shared.localURL(for: item.id),
                         poster: URL(string: item.thumb ?? ""),
                         source: TR("منزّل"),
                         durationHint: Double(item.duration ?? 0),
                         qualities: [],
                         autoplay: true,
                         fullscreen: $fullscreen)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(NX.ar(14, .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(item.channel)
                        .font(NX.ar(11.5))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, NX.hpad)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear { host.stop() }
    }
}
