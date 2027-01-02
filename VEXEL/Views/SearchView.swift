import SwiftUI

struct SearchView: View {
    var onBack: (() -> Void)? = nil
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var net = NetworkMonitor.shared
    @State private var query = ""
    @State private var filter = "all"
    @State private var results: [PipedVideoItem] = []
    @State private var suggestions: [String] = []
    @State private var loading = false
    @State private var error: String?
    @State private var didSearch = false
    @State private var exploreFilter = 0
    @State private var recent: [String] = UserDefaults.standard.stringArray(forKey: "nx.recentSearches") ?? []
    @FocusState private var focused: Bool
    @State private var suggestWork: DispatchWorkItem?
    @State private var sortMode: SortMode = .relevance
    @State private var nextToken: String?
    @State private var loadingMore = false
    @State private var unsorted: [PipedVideoItem] = []

    enum SortMode { case relevance, views, newest }

    private let tabs: [(String, String)] = [
        (TR("الكل"), "all"), (TR("الفيديوهات"), "videos"), (TR("القنوات"), "channels"), (TR("قوائم التشغيل"), "playlists"), (TR("المباشر"), "livestreams")
    ]
    private let recentChips = [TR("فيزياء حديثة"), TR("مراجعة تفاضل"), TR("تفسير سورة الكهف"), TR("لابتوب برمجة")]

    var body: some View {
        VStack(spacing: 0) {
            NXTopBar(style: .titled(TR("استكشاف")), onBack: onBack)
            searchBar
            ScrollView {
                VStack(spacing: 0) {
                    if focused || (!query.isEmpty && !didSearch) {
                        suggestionList
                    }
                    iconChipRow
                    content
                }
                .padding(.bottom, NX.bottomPad + 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .onChange(of: net.online) { up in
            if up, error != nil, didSearch { Task { await search() } }
        }
        .onChange(of: query) { value in
            suggestWork?.cancel()
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 2 else { suggestions = []; return }
            let work = DispatchWorkItem {
                Task {
                    let list = await API.suggestions(trimmed)
                    if query.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed {
                        suggestions = list
                    }
                }
            }
            suggestWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
        .onAppear {
            guard Demo.isOn, !didSearch else { return }
            query = TR("فيزياء حديثة")
            results = Array(Demo.videos.prefix(6))
            didSearch = true
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                NXIcon(name: "search", size: 17, color: NX.text3)
                TextField("", text: $query,
                          prompt: Text(TR("ابحث في VEXEL")).foregroundColor(NX.text3))
                    .focused($focused)
                    .submitLabel(.search)
                    .font(NX.ar(16))
                    .foregroundStyle(NX.text)
                    .onSubmit { Task { await search() } }
                if !query.isEmpty {
                    Button {
                        query = ""
                        results = []
                        unsorted = []
                        suggestions = []
                        nextToken = nil
                        didSearch = false
                        error = nil
                        focused = true
                    } label: {
                        NXIcon(name: "plus", size: 15, color: NX.text3)
                            .rotationEffect(.degrees(45))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(TR("امسح البحث")))
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))

            Menu {
                Button(TR("الأكثر مشاهدة")) { sortMode = .views; applySort() }
                Button(TR("الأحدث")) { sortMode = .newest; applySort() }
                Button(TR("الأنسب")) { sortMode = .relevance; applySort() }
            } label: {
                NXIcon(name: "sort", size: 20, color: NX.text)
                    .frame(width: 46, height: 46)
                    .nxGlassRounded(16, interactive: true)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    /// reference: content-type chips with icons
    private var iconChipRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(exploreChips.enumerated()), id: \.offset) { i, c in
                        Button {
                            exploreFilter = i
                            query = c
                            Task { await search() }
                        } label: {
                            Text(c)
                                .font(NX.ar(15, exploreFilter == i ? .semibold : .medium))
                                .foregroundStyle(exploreFilter == i ? NX.chipInk : NX.text)
                                .lineLimit(1)
                                .fixedSize()
                                .frame(height: 36)
                                .padding(.horizontal, 16)
                                .background {
                                    if exploreFilter == i {
                                        Capsule().fill(NX.accent)
                                    } else {
                                        Capsule().fill(Color.white.opacity(0.10))
                                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                                    }
                                }
                        }
                        .buttonStyle(Pressable(scale: 0.96))
                        .id(i)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onAppear { DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) } }
            .onChange(of: loc.layout) { _ in DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) } }
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    /// Topic shortcuts: each one runs its own search instead of only looking selected.
    private var exploreChips: [String] {
        [TR("ترند"), TR("موسيقى"), TR("ألعاب"), TR("تعلّم")]
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 0) {
            let rows = suggestions.isEmpty ? recent : suggestions
            ForEach(rows.prefix(8), id: \.self) { s in
                Button { query = s; focused = false; Task { await search() } } label: {
                    HStack(spacing: 10) {
                        NXIcon(name: "clock", size: 15, color: NX.text3)
                        Text(s).font(NX.ar(14)).foregroundStyle(NX.text.opacity(0.9))
                        Spacer()
                    }
                    .padding(.vertical, 11)
                }
                .buttonStyle(Pressable(scale: 0.99))
            }
        }
        .padding(.horizontal, NX.hpad)
    }

    private var tabRow: some View {
        ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(tabs.enumerated()), id: \.offset) { i, t in
                    Button {
                        filter = t.1
                        if didSearch { Task { await search() } }
                    } label: {
                        VStack(spacing: 8) {
                            Text(t.0)
                                .font(NX.ar(13.5, filter == t.1 ? .bold : .medium))
                                .foregroundStyle(filter == t.1 ? NX.text : NX.text3)
                            Capsule()
                                .fill(filter == t.1 ? NX.accent : .clear)
                                .frame(height: 3)
                                .shadow(color: NX.accent.opacity(filter == t.1 ? 0.7 : 0), radius: 6)
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                    }
                    .buttonStyle(Pressable(scale: 0.97))
                    .id(i)
                }
            }
            .padding(.horizontal, 6)
        }
        .overlay(alignment: .bottom) { Hairline() }
        .onAppear { DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) } }
        .onChange(of: loc.layout) { _ in
            DispatchQueue.main.async { proxy.scrollTo(0, anchor: .leading) }
        }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private var content: some View {
        if loading {
            LoadingBox()
        } else if let e = error {
            EmptyBox(icon: "search", title: TR("مفيش نتايج"), subtitle: e) { Task { await search() } }
        } else if !didSearch {
            VStack(spacing: 12) {
                NXIcon(name: "search", size: 34, color: NX.accent.opacity(0.8))
                Text(TR("دوّر على أي حاجة")).font(NX.ar(15.5, .semibold)).foregroundStyle(NX.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 64)
            .padding(.horizontal, 30)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(results.enumerated()), id: \.element.id) { idx, item in
                    if item.isChannel {
                        NavigationLink(value: Route.channel(item.channelID ?? "")) {
                            HStack(spacing: 12) {
                                Avatar(url: item.thumbURL, size: 56)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.displayTitle).font(NX.ar(14.5, .semibold)).foregroundStyle(NX.text)
                                    Text(Loc.shared.subscribers(item.subscribers ?? 0))
                                        .font(NX.ar(12)).foregroundStyle(NX.text3)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, NX.hpad)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(Pressable())
                    } else {
                        NavigationLink(value: Route.watch(item.videoID ?? "")) {
                            VideoRow(item: item)
                                .padding(.horizontal, NX.hpad)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(Pressable())
                    }
                if let token = nextToken {
                    ProgressView()
                        .tint(NX.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .onAppear {
                            guard !loadingMore else { return }
                            loadingMore = true
                            Task {
                                if let more = try? await API.searchMore(token), !more.items.isEmpty {
                                    unsorted.append(contentsOf: more.items)
                                    applySort()
                                    nextToken = more.next
                                } else {
                                    nextToken = nil
                                }
                                loadingMore = false
                            }
                        }
                } else if !results.isEmpty {
                    Text(TR("وصلت لآخر القائمة"))
                        .font(NX.ar(12))
                        .foregroundStyle(NX.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                }

                }
            }
        }
    }

    private var searchType: SearchType {
        switch filter {
        case "channels": return .channel
        case "playlists": return .playlist
        case "videos", "livestreams": return .video
        default: return .all
        }
    }

    /// The sort menu orders what is already on screen, so it costs no request.
    private func applySort() {
        switch sortMode {
        case .relevance:
            results = unsorted
        case .views:
            results = unsorted.sorted { ($0.views ?? 0) > ($1.views ?? 0) }
        case .newest:
            results = unsorted.sorted { ($0.uploaded ?? 0) > ($1.uploaded ?? 0) }
        }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        loading = true; error = nil; didSearch = true; focused = false
        if Demo.isOn {
            results = Array(Demo.videos.prefix(6))
            loading = false
            return
        }
        if !recent.contains(q) {
            recent.insert(q, at: 0)
            recent = Array(recent.prefix(12))
            UserDefaults.standard.set(recent, forKey: "nx.recentSearches")
        }
        do {
            let page = try await API.search(q, filter: SearchFilter(type: searchType), region: store.settings.region)
            unsorted = page.items
            results = page.items
            nextToken = page.token
            applySort()
            if results.isEmpty { error = TR("مفيش حاجة بالاسم ده") }
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? TR("مشكلة في الاتصال")
            results = []
        }
        loading = false
    }
}
