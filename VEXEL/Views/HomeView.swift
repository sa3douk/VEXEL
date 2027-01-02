import SwiftUI

struct HomeView: View {
    /// Keeps the default feed away from shorts, bait and reaction clips: only
    /// real-length videos, and nothing whose title or channel is on the list.
    static func clean(_ items: [PipedVideoItem]) -> [PipedVideoItem] {
        let blocked = ["shorts", "tiktok", "prank", "dance", "wedding", "makeup",
                       "fashion", "try on", "haul", "vlog", "reaction", "edit"]
        return items.filter { item in
            if let d = item.duration, d > 0, d < 90 { return false }
            let hay = ((item.title ?? "") + " " + (item.uploaderName ?? "")).lowercased()
            return !blocked.contains { hay.contains($0) }
        }
    }

    var onSearch: (() -> Void)? = nil
    var onSettings: (() -> Void)? = nil
    var reset: Int = 0
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var net = NetworkMonitor.shared
    @State private var items: [PipedVideoItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var activeChip = 0
    @State private var next: String?
    @State private var loadingMore = false

    private var chips: [String] {
        [TR("الكل"), TR("موسيقى"), TR("ألعاب"), TR("تعلّم"), TR("تفسير"), TR("فيزياء"), TR("طبخ"), TR("تقنية"), TR("بودكاست")]
    }

    var body: some View {
        VStack(spacing: 0) {
            NXTopBar(style: .home, onSearch: onSearch, onSettings: onSettings)
            ScrollView {
                // a new identity scrolls the feed back to the top when the user
                // taps Home while already on Home
                LazyVStack(spacing: 0) {
                    chipRow
                    if !store.history.isEmpty && activeChip == 0 && !loading {
                        historyStrip
                    }
                    content
                }
                .padding(.bottom, NX.bottomPad + 24)
            }
            .id(reset)
            .scrollIndicators(.hidden)
            .refreshable { await load(force: true) }
        }
        .task { if items.isEmpty { await load() } }
        .onChange(of: net.online) { up in
            if up, error != nil { Task { await load(force: true) } }
        }
    }

    // MARK: chips

    private var chipRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(chips.enumerated()), id: \.offset) { i, c in
                        Chip(text: c, selected: activeChip == i) {
                            guard activeChip != i else { return }
                            activeChip = i
                            items = []
                            next = nil
                            loading = true
                            Task { await load() }
                        }
                        .id(i)
                    }
                }
                .padding(.horizontal, NX.hpad)
            }
            .onAppear { resetChipScroll(proxy) }
            .onChange(of: loc.layout) { _ in resetChipScroll(proxy) }
        }
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private func resetChipScroll(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) }
    }

    // MARK: body

    @ViewBuilder private var content: some View {
        if loading {
            VStack(spacing: NX.feedGap) {
                ForEach(0..<4, id: \.self) { _ in SkeletonCard() }
            }
            .padding(.horizontal, NX.hpad)
            .padding(.bottom, 20)
        } else if let e = error {
            EmptyBox(icon: "data", title: TR("مش قادر أجيب الفيديوهات"), subtitle: e) {
                Task { await load(force: true) }
            }
            .padding(.top, 24)
        } else if items.isEmpty {
            EmptyBox(icon: "search", title: TR("مفيش فيديوهات هنا"), subtitle: TR("جرّب قسم تاني أو اسحب لتحت للتحديث.")) {
                Task { await load(force: true) }
            }
            .padding(.top, 24)
        } else {
            LazyVStack(spacing: NX.feedGap) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    NavigationLink(value: Route.watch(item.videoID ?? "")) {
                        VideoCard(item: item, index: idx)
                    }
                    .buttonStyle(Pressable())
                }
                endOfFeed
            }
            .padding(.horizontal, NX.hpad)
            .padding(.bottom, 20)
        }
    }

    /// The end of the list: pulls the next page, then says there is nothing left.
    @ViewBuilder private var endOfFeed: some View {
        if let token = next {
            ProgressView()
                .tint(NX.text3)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .onAppear {
                    guard !loadingMore else { return }
                    loadingMore = true
                    Task {
                        if let page = await API.homeMore(token) {
                            var more = page.items
                            if store.settings.cleanFeed { more = HomeView.clean(more) }
                            let known = Set(items.compactMap { $0.videoID })
                            items.append(contentsOf: more.filter { id in
                                guard let v = id.videoID else { return false }
                                return !known.contains(v)
                            })
                            next = page.next
                        } else {
                            next = nil
                        }
                        loadingMore = false
                    }
                }
        } else if !items.isEmpty {
            Text(TR("وصلت لآخر القائمة"))
                .font(NX.ar(12))
                .foregroundStyle(NX.text3)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
        }
    }

    private var historyStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                NXIcon(name: "clock", size: 15, color: NX.text2)
                Text(TR("كمّل اللي بدأته"))
                    .font(NX.ar(14, .bold)).foregroundStyle(NX.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, NX.hpad)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.history.prefix(6)) { v in
                        NavigationLink(value: Route.watch(v.id)) {
                            VStack(alignment: .leading, spacing: 7) {
                                RemoteImage(url: videoThumb(v.id), radius: 12)
                                    .frame(width: 172, height: 97)
                                    .clipped()
                                    .overlay(alignment: .bottom) {
                                        // how far he got last time, so "continue" is literal
                                        if let p = v.progress, p > 0.02 {
                                            GeometryReader { g in
                                                ZStack(alignment: .leading) {
                                                    Capsule().fill(Color.white.opacity(0.22))
                                                    Capsule().fill(NX.accent)
                                                        .frame(width: max(2, g.size.width * min(1, p)))
                                                }
                                            }
                                            .frame(height: 3)
                                            .padding(.horizontal, 6)
                                            .padding(.bottom, 5)
                                        }
                                    }
                                    .overlay(alignment: .bottomTrailing) {
                                        if let d = v.duration, d > 0 {
                                            Text(durationText(d))
                                                .font(NX.latin(10.5, .semibold)).monospacedDigit()
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5).padding(.vertical, 2)
                                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.76)))
                                                .padding(6)
                                        }
                                    }
                                Text(v.title)
                                    .font(NX.ar(12.5, .medium))
                                    .foregroundStyle(NX.text)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(width: 172, alignment: .leading)
                                Text(v.channelName)
                                    .font(NX.ar(11)).foregroundStyle(NX.text3)
                                    .lineLimit(1)
                                    .frame(width: 172, alignment: .leading)
                            }
                        }
                        .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, NX.hpad)
            }
            .mask(
                HStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 10)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 10)
                }
            )
        }
        .padding(.bottom, 18)
    }

    // MARK: data

    private func load(force: Bool = false) async {
        if Demo.isOn {
            items = activeChip == 0 ? Demo.videos : Array(Demo.videos.prefix(6))
            loading = false
            error = nil
            return
        }
        loading = true
        error = nil
        do {
            if activeChip == 0 {
                let page = try await API.home(region: store.settings.region)
                next = page.next
                var feed = page.items
                if store.settings.cleanFeed { feed = HomeView.clean(feed) }
                items = feed
            } else {
                let page = try await API.search(chips[activeChip], region: store.settings.region)
                next = page.next
                items = page.items.filter { !$0.isChannel }
            }
            if items.isEmpty { error = TR("السيرفرات مش راجعة بفيديوهات دلوقتي. جرّب تحديث.") }
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? TR("مشكلة في الاتصال")
            items = []
        }
        loading = false
    }
}
