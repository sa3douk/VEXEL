import SwiftUI
import UIKit

enum NXTab: Int, CaseIterable, Identifiable {
    case home, explore, channels, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return TR("الرئيسية")
        case .explore: return TR("استكشاف")
        case .channels: return TR("الاشتراكات")
        case .settings: return TR("الإعدادات")
        }
    }
    var icon: String {
        switch self {
        case .home: return "home"
        case .explore: return "search"
        case .channels: return "subs"
        case .settings: return "sort"
        }
    }
}

enum Route: Hashable {
    case watch(String)
    case channel(String)
    case playlist(UUID)
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var theme = NXTheme.shared
    @State private var tab: NXTab = .home
    @State private var showSettings = false
    @State private var miniDismissed = false
    @State private var showDownloads = false
    @State private var homeReset = 0

    /// reference layout: a mini player floats above the dock while a video is open
    private var miniItem: PipedVideoItem? {
        // the mini player belongs to the browsing screens; a pushed watch
        // screen already has the video in its own player
        guard !miniDismissed, tab != .settings,
              homePath.isEmpty, subsPath.isEmpty, searchPath.isEmpty, libraryPath.isEmpty else { return nil }
        if Demo.isOn { return Demo.videos.first }
        guard let last = store.history.first else { return nil }
        var it = PipedVideoItem()
        it.url = "/watch?v=\(last.id)"
        it.title = last.title
        it.uploaderName = last.channelName
        it.duration = last.duration
        return it
    }

    /// Opens the mini player's video on whichever tab is in front.
    private func openMini(_ item: PipedVideoItem) {
        guard let id = item.videoID, !id.isEmpty else { return }
        switch tab {
        case .home: homePath.append(Route.watch(id))
        case .explore: searchPath.append(Route.watch(id))
        case .channels: subsPath.append(Route.watch(id))
        case .settings: libraryPath.append(Route.watch(id))
        }
    }
    @State private var parentOverride: NXTab? = nil
    @State private var homePath = NavigationPath()
    @State private var subsPath = NavigationPath()
    @State private var searchPath = NavigationPath()
    @State private var libraryPath = NavigationPath()
    @State private var settingsPath = NavigationPath()

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .home:
                    NavigationStack(path: $homePath) {
                        HomeView(onSearch: { tab = .explore }, onSettings: { showSettings = true }, reset: homeReset)
                            .nxDestinations($parentOverride)
                            .toolbar(.hidden, for: .navigationBar)
                            .rootHeaderInset()
                    }
                case .explore:
                    NavigationStack(path: $searchPath) {
                        SearchView(onBack: { tab = .home })
                            .nxDestinations($parentOverride)
                            .toolbar(.hidden, for: .navigationBar)
                            .rootHeaderInset()
                    }
                case .channels:
                    NavigationStack(path: $subsPath) {
                        SubscriptionsView(onSettings: { showSettings = true })
                            .nxDestinations($parentOverride)
                            .toolbar(.hidden, for: .navigationBar)
                            .rootHeaderInset()
                    }
                case .settings:
                    NavigationStack(path: $libraryPath) {
                        SettingsView()
                            .nxDestinations($parentOverride)
                            .toolbar(.hidden, for: .navigationBar)
                            .rootHeaderInset()
                    }
                }
            }
            .tint(NX.accent)
            // A background that ignores the safe area must not be a layout
            // sibling, or the content gets the top inset twice.
            .background(AmbientBackground())

            VStack(spacing: 10) {
                if let mini = miniItem {
                    MiniPlayer(item: mini,
                               onClose: { miniDismissed = true },
                               onPlay: { openMini(mini) })
                }
                NXDock(selection: $tab, highlight: parentOverride ?? tab) { picked in
                    // tapping the tab you are already on goes back to its root
                    if picked == .home {
                        homePath = NavigationPath()
                        parentOverride = nil
                        homeReset += 1
                    }
                }
            }
            .background(
                // DockBackdrop: content fades out before it reaches the bar instead of
                // sliding visibly underneath it
                LinearGradient(stops: [.init(color: NX.bg.opacity(0), location: 0),
                                       .init(color: NX.bg.opacity(0.94), location: 0.42),
                                       .init(color: NX.bg, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .padding(.top, -34)
                    .allowsHitTesting(false)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
        .sheet(isPresented: $showDownloads) {
            DownloadsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack { SettingsView().nxDestinations($parentOverride) }
                .environmentObject(store)
                .environment(\.layoutDirection, loc.layout)
                .tint(NX.accent)
        }
        .environment(\.layoutDirection, loc.layout)
        .onAppear(perform: applyLaunchArguments)
        // tapping a tab takes the highlight back from a pushed screen, so the
        // selection pill always follows the tab the user picked
        .onChange(of: tab) { _ in parentOverride = nil }
        .onChange(of: homePath.count) { if $0 == 0 { parentOverride = nil } }
        .onChange(of: subsPath.count) { if $0 == 0 { parentOverride = nil } }
        .onChange(of: searchPath.count) { if $0 == 0 { parentOverride = nil } }
        .onChange(of: libraryPath.count) { if $0 == 0 { parentOverride = nil } }
    }

    /// CI screenshots: -nxScreen home|subs|search|library|settings|watch:<id>|channel:<id>
    private func applyLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-nxScreen"), i + 1 < args.count else { return }
        let value = args[i + 1]
        var parts = value.split(separator: ":", maxSplits: 1).map(String.init)
        // screen names are matched without case: "settingsAudio" and
        // "settingsaudio" must both work, a mismatch used to land on home
        parts[0] = parts[0].lowercased()
        switch parts[0] {
        case "subs", "channels": tab = .channels
        case "search", "explore": tab = .explore
        case "library": tab = .settings
        case "settings": tab = .settings
        case "settingsaudio":
            NXDebug.scrollSettingsToAudio = true
            tab = .settings
        case "seek":
            NXDebug.forceRipple = true
            tab = .home
            homePath.append(Route.watch(parts.count > 1 ? parts[1] : "demo01"))
        case "watch", "quality":
            tab = .home
            homePath.append(Route.watch(parts.count > 1 ? parts[1] : "demo01"))
        case "downloads":
            tab = .home
            showDownloads = true
        case "channel":
            tab = .channels
            if parts.count > 1 { subsPath.append(Route.channel(parts[1])) }
        case "playlist":
            tab = .settings
            if let first = store.playlists.first { libraryPath.append(Route.playlist(first.id)) }
        default: tab = .home
        }
    }
}

// MARK: - Floating dock (liquid glass capsule, iOS 26 style)
struct NXDock: View {
    @Binding var selection: NXTab
    var highlight: NXTab
    var onReselect: (NXTab) -> Void = { _ in }

    var body: some View {
        dockRow
    }

    private var dockRow: some View {
        HStack(spacing: 2) {
            ForEach(NXTab.allCases) { t in
                let on = (t == highlight)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if t == selection { onReselect(t) }
                    selection = t
                } label: {
                    VStack(spacing: 3) {
                        NXIcon(name: t.icon, size: 24, color: on ? NX.accent : NX.text.opacity(0.62))
                        Text(t.title)
                            .font(NX.ar(10, on ? .semibold : .medium))
                            .foregroundStyle(on ? NX.accent : NX.text.opacity(0.62))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    // the selection fills its whole tab slot: a full capsule the
                    // height of the slot, glass a touch deeper than the bar
                    .background {
                        if on {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .nxGlassShape(Capsule(style: .continuous),
                                              tint: Color.black.opacity(0.22))
                        }
                    }
                }
                .buttonStyle(Pressable(scale: 0.94))
            }
        }
        .padding(5)
        // Liquid Glass on the bar's own capsule: the effect is bound to the
        // shape, so there is no rectangle and no separate shadow behind it
        .clipShape(Capsule(style: .continuous))
        .nxGlassShape(Capsule(style: .continuous))
        .padding(.horizontal, NX.hpad)
        .padding(.bottom, 6)
    }
}

extension View {
    func nxDestinations(_ parent: Binding<NXTab?>) -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .watch(let id):
                WatchView(videoID: id).onAppear { parent.wrappedValue = .home }
            case .channel(let id):
                ChannelView(channelID: id).onAppear { parent.wrappedValue = .home }
            case .playlist(let id):
                PlaylistView(playlistID: id).onAppear { parent.wrappedValue = .settings }
            }
        }
    }
}
