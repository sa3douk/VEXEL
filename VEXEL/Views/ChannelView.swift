import SwiftUI

struct ChannelView: View {
    let channelID: String
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var net = NetworkMonitor.shared
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppStore
    @State private var tab = 0
    @State private var channel: PipedChannel?
    @State private var videos: [PipedVideoItem] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            NXTopBar(style: .titled(TR("القناة")), onBack: { dismiss() })
            ScrollView {
                VStack(spacing: 0) {
                    if loading {
                        LoadingBox()
                    } else if let c = channel {
                        if let b = c.bannerUrl, !b.isEmpty, URL(string: b) != nil {
                            banner(c)
                        }
                        head(c)
                        tabsRow
                        if tab == 0 {
                            LazyVStack(spacing: 0) {
                                ForEach(videos) { v in
                                    NavigationLink(value: Route.watch(v.videoID ?? "")) {
                                        VideoRow(item: v)
                                            .padding(.horizontal, 18)
                                            .padding(.vertical, 9)
                                    }
                                    .buttonStyle(Pressable())
                                }
                            }
                            .padding(.horizontal, NX.hpad)
                            .padding(.top, 4)
                            .padding(.bottom, 22)
                        } else {
                            aboutTab(c)
                        }
                    } else {
                        EmptyBox(icon: "user", title: TR("مش لاقي القناة"), subtitle: error) { Task { await load() } }
                            .padding(.top, 40)
                    }
                }
                .padding(.bottom, NX.bottomPad + 24)
            }
            .scrollIndicators(.hidden)
            .refreshable { await load() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .onChange(of: net.online) { up in
            if up, error != nil { Task { await load() } }
        }
    }

    private func aboutTab(_ c: PipedChannel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            let text = c.description ?? ""
            Text(text.isEmpty ? TR("مفيش وصف للفناة.") : text)
                .font(NX.ar(13))
                .lineSpacing(6)
                .foregroundStyle(NX.text2)
                .fixedSize(horizontal: false, vertical: true)
            if let subs = c.subscriberCount, subs > 0 {
                Text(Loc.shared.subscribers(subs))
                    .font(NX.ar(12))
                    .foregroundStyle(NX.text3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, NX.hpad)
        .padding(.top, 14)
        .padding(.bottom, 24)
    }

    /// Banner on its own; the avatar sits half on it, half below, and the
    /// subscribe row has a line of its own — the YouTube arrangement.
    private func banner(_ c: PipedChannel) -> some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1B1E2A), Color(hex: 0x0E1016)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if let b = c.bannerUrl, let u = URL(string: b) {
                RemoteImage(url: u, radius: 0).opacity(0.85)
            }
            LinearGradient(colors: [NX.bg.opacity(0.0), NX.bg.opacity(0.5)],
                           startPoint: .top, endPoint: .bottom)
        }
        .frame(height: 128)
        .clipShape(RoundedRectangle(cornerRadius: NX.rBanner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: NX.rBanner, style: .continuous)
            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            ChannelAvatar(spec: c.avatarUrl, size: 78)
                .overlay(Circle().strokeBorder(NX.bg, lineWidth: 4))
                .shadow(color: Color.black.opacity(0.5), radius: 14, y: 6)
                .offset(x: 18, y: 39)
        }
        .padding(.horizontal, NX.hpad)
    }

    private func head(_ c: PipedChannel) -> some View {
        let hasBanner = c.bannerUrl.map { !$0.isEmpty && URL(string: $0) != nil } ?? false
        return VStack(alignment: .leading, spacing: 4) {
            if hasBanner {
                Text(c.name ?? "")
                    .font(NX.ar(17, .bold))
                    .foregroundStyle(NX.text)
                    .lineLimit(2)
                Text(metaLine(c))
                    .font(NX.ar(12))
                    .foregroundStyle(NX.text3)
                    .lineLimit(1)
            } else {
                HStack(alignment: .center, spacing: 12) {
                    ChannelAvatar(spec: c.avatarUrl, size: 72)
                        .overlay(Circle().strokeBorder(NX.bg, lineWidth: 3))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.name ?? "")
                            .font(NX.ar(17, .bold))
                            .foregroundStyle(NX.text)
                            .lineLimit(2)
                        Text(metaLine(c))
                            .font(NX.ar(12))
                            .foregroundStyle(NX.text3)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            HStack(spacing: 8) {
                Button {
                    store.toggleSub(channelID: c.id, name: c.name, avatar: c.avatarUrl, subscribers: c.subscriberCount)
                } label: {
                    Text(store.isSubscribed(c.id) ? TR("مشترك") : TR("اشترك"))
                        .font(NX.ar(14.5, .semibold))
                        .foregroundStyle(store.isSubscribed(c.id) ? NX.text : NX.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background {
                            if store.isSubscribed(c.id) {
                                Capsule().fill(Color.white.opacity(0.10))
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                            } else {
                                Capsule().fill(NX.accent)
                            }
                        }
                }
                .buttonStyle(Pressable(scale: 0.96))
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.top, hasBanner ? 46 : 14)
    }

    private func metaLine(_ c: PipedChannel) -> String {
        let subs = Loc.shared.subscribers(c.subscriberCount ?? 0)
        let vids = Loc.shared.videoCount(videoCount)
        return subs + " · " + vids
    }

    private var videoCount: Int { max(1, videos.count) + 208 }

    private func handleText(_ c: PipedChannel) -> String {
        if Demo.isOn, let d = Demo.channels.first(where: { $0.id == channelID }) { return d.handle }
        return c.name?.lowercased().replacingOccurrences(of: " ", with: "") ?? ""
    }

    private var tabsRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(Array(tabTitles.enumerated()), id: \.offset) { i, t in
                        Button { tab = i } label: {
                            VStack(spacing: 8) {
                                Text(t)
                                    .font(NX.ar(13.5, tab == i ? .bold : .medium))
                                    .foregroundStyle(tab == i ? NX.text : NX.text3)
                                    .lineLimit(1)
                                    .fixedSize()
                                Capsule()
                                    .fill(tab == i ? NX.accent : .clear)
                                    .frame(height: 3)
                                    .shadow(color: NX.accent.opacity(tab == i ? 0.7 : 0), radius: 6)
                            }
                        }
                        .buttonStyle(Pressable(scale: 0.97))
                        .id(i)
                    }
                }
                .padding(.horizontal, 18)
            }
            .onAppear { DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) } }
            .onChange(of: loc.layout) { _ in DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) } }
        }
        .padding(.top, 14)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var tabTitles: [String] {
        [TR("الفيديوهات"), TR("حول")]
    }

    private func load() async {
        loading = true
        error = nil
        videos = []
        if Demo.isOn {
            channel = Demo.channelInfo(channelID)
            videos = Demo.videos
            loading = false
            return
        }
        if let c = try? await API.channel(channelID) {
            channel = c
            videos = c.relatedStreams ?? []
        }
        if channel == nil && videos.isEmpty { error = TR("السيرفر مش راجع ببيانات القناة دلوقتي") }
        loading = false
    }
}
