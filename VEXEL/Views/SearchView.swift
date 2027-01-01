import SwiftUI

struct SearchView: View {
    var onBack: (() -> Void)? = nil
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var loc = Loc.shared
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
                .padding(.bottom, NX.bottomPad)
            }
            .scrollIndicators(.hidden)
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
                    .font(NX.ar(14))
                    .foregroundStyle(NX.text)
                    .onSubmit { Task { await search() } }
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))

            Button { } label: {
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
                HStack(spacing: 18) {
                    ForEach(Array(exploreChips.enumerated()), id: \.offset) { i, c in
                        Button { exploreFilter = i } label: {
                            VStack(spacing: 6) {
                                HStack(spacing: 6) {
                                    NXIcon(name: c.1, size: 15, color: exploreFilter == i ? NX.ink : NX.text2)
                                    Text(c.0)
                                        .font(NX.ar(13, exploreFilter == i ? .semibold : .medium))
                                        .foregroundStyle(exploreFilter == i ? NX.ink : NX.text2)
                                }
                                Capsule()
                                    .fill(exploreFilter == i ? NX.accent : .clear)
                                    .frame(height: 3)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background {
                                if exploreFilter == i {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(NX.accent)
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
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var exploreChips: [(String, String)] {
        [(TR("ترند"), "home"), (TR("موسيقى"), "play"), (TR("ألعاب"), "play"), (TR("تعلّم"), "library")]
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
                Text(TR("فيديوهات، قنوات، قوائم تشغيل — من غير إعلانات"))
                    .font(NX.ar(13)).foregroundStyle(NX.text3).multilineTextAlignment(.center)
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
            results = page.items
            if results.isEmpty { error = TR("مفيش حاجة بالاسم ده") }
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? TR("مشكلة في الاتصال")
            results = []
        }
        loading = false
    }
}
