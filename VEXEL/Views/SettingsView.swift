import SwiftUI
import UIKit

struct SettingsView: View {
    var onBack: (() -> Void)? = nil
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var theme = NXTheme.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @State private var showDownloads = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 8) {
                    downloadsCard
                    libraryCard
                    languageCard
                    accentCard
                    backgroundAudioCard.id("audio")
                    fallbackCard
                    githubCard
                }
                .padding(.horizontal, NX.hpad)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            // a card that does not fit fades into the background instead of
            // being sliced through its own text at the edge
            .overlay(alignment: .bottom) { dockFade }
            // the page ends above the dock: nothing scrolls underneath it
            .padding(.bottom, NX.dockInset)
            .onAppear {
                if NXDebug.scrollSettingsToAudio {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        withAnimation(nil) { proxy.scrollTo("audio", anchor: .bottom) }
                    }
                }
            }
            }
        }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 4) {
            if let back = onBack {
                Button(action: back) {
                    NXIcon(name: "back", size: 20, color: NX.text)
                        .rotationEffect(.degrees(Loc.shared.isRTL ? 180 : 0))
                        .frame(width: 34, height: 34)
                }
                .nxGlassButton()
            }
            Spacer(minLength: 0)
            Text(TR("الإعدادات"))
                .font(NX.ar(16, .semibold))
                .foregroundStyle(NX.text)
            Spacer(minLength: 0)
            Color.clear.frame(width: 34, height: 34)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    // MARK: language

    private var languageCard: some View {
        card(title: TR("اللغة")) {
            Menu {
                ForEach(AppLang.allCases) { lang in
                    Button {
                        loc.set(mode: lang.rawValue)
                    } label: {
                        if lang == loc.lang {
                            Label(lang.label, systemImage: "checkmark")
                        } else {
                            Text(lang.label)
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(loc.lang.label)
                        .font(NX.ar(13, .semibold))
                        .foregroundStyle(NX.text)
                        .lineLimit(1)
                    NXIcon(name: "back", size: 11, color: NX.text2)
                        .rotationEffect(.degrees(-90))
                }
                .padding(.horizontal, 14)
                .frame(height: 34)
                .nxGlassCapsule(interactive: true)
            }
        }
    }


    // MARK: downloads

    private var downloadsCard: some View {
        Button { showDownloads = true } label: {
            HStack(spacing: 10) {
                NXIcon(name: "download", size: 16, color: NX.text)
                VStack(alignment: .leading, spacing: 2) {
                    Text(TR("التحميلات"))
                        .font(NX.ar(13.5, .semibold))
                        .foregroundStyle(NX.text)
                    Text(downloads.items.isEmpty
                         ? TR("مفيش تحميلات لسه")
                         : "\(downloads.items.count)")
                        .font(NX.ar(11))
                        .foregroundStyle(NX.text3)
                }
                Spacer(minLength: 0)
                NXIcon(name: "back", size: 12, color: NX.text2)
                    .rotationEffect(.degrees(Loc.shared.isRTL ? 0 : 180))
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .nxGlassRounded(18, interactive: true)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showDownloads) {
            DownloadsView()
        }
    }

    // MARK: library (what Save and playlists actually lead to)

    private var libraryCard: some View {
        card(title: TR("المكتبة")) {
            VStack(spacing: 8) {
                if store.saved.isEmpty && store.playlists.isEmpty {
                    Text(TR("مفيش حاجة محفوظة لسه. اضغط حفظ على أي فيديو وهتلاقيه هنا."))
                        .font(NX.ar(12.5))
                        .foregroundStyle(NX.text3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }

                ForEach(store.saved.prefix(12)) { v in
                    NavigationLink(value: Route.watch(v.id)) {
                        libraryRow(title: v.title, detail: v.channelName, glyph: "save")
                    }
                    .buttonStyle(.plain)
                }

                ForEach(store.playlists) { p in
                    NavigationLink(value: Route.playlist(p.id)) {
                        libraryRow(title: p.name, detail: "\(p.videos.count)", glyph: "next")
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    store.createPlaylist(named: TR("قائمة جديدة"))
                } label: {
                    HStack(spacing: 10) {
                        NXIcon(name: "plus", size: 15, color: NX.accent)
                        Text(TR("قائمة تشغيل جديدة"))
                            .font(NX.ar(13, .semibold))
                            .foregroundStyle(NX.accent)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.05)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func libraryRow(title: String, detail: String, glyph: String) -> some View {
        HStack(spacing: 10) {
            NXIcon(name: glyph, size: 15, color: NX.text2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(NX.ar(13, .semibold))
                    .foregroundStyle(NX.text)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail)
                        .font(NX.ar(11))
                        .foregroundStyle(NX.text3)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            NXIcon(name: "back", size: 12, color: NX.text2)
                .rotationEffect(.degrees(Loc.shared.isRTL ? 0 : 180))
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.05)))
    }

    // MARK: accent

    private var backgroundAudioCard: some View {
        card(title: TR("الصوت")) {
            Toggle(isOn: Binding(get: { store.settings.backgroundAudio },
                                 set: { store.setBackgroundAudio($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TR("شغّل الصوت في الخلفية"))
                        .font(NX.ar(13.5, .medium))
                        .foregroundStyle(NX.text)
                    Text(TR("يفضل شغال لما تخرج من التطبيق"))
                        .font(NX.ar(11.5))
                        .foregroundStyle(NX.text3)
                }
            }
            .tint(NX.accent)
        }
    }

    /// The soft edge above the dock. Content fades out rather than being cut.
    private var dockFade: some View {
        LinearGradient(stops: [.init(color: NX.bg.opacity(0), location: 0),
                               .init(color: NX.bg.opacity(0.92), location: 0.55),
                               .init(color: NX.bg, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 40)
            .allowsHitTesting(false)
    }

    private var fallbackCard: some View {
        card(title: TR("مصادر بديلة")) {
            Toggle(isOn: Binding(get: { store.settings.useFallbackProviders },
                                 set: { store.setFallbackProviders($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(TR("اسأل مواقع تانية لو يوتيوب فشل"))
                        .font(NX.ar(13.5, .medium))
                        .foregroundStyle(NX.text)
                    Text(TR("بتوصلها كلمة البحث ورقم الفيديو. اقفلها لو مش عايزها."))
                        .font(NX.ar(11.5))
                        .foregroundStyle(NX.text3)
                }
            }
            .tint(NX.accent)
        }
    }

    private var accentCard: some View {
        card(title: TR("لون التطبيق")) {
            HStack(spacing: 10) {
                ForEach(NXTheme.palette) { choice in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        theme.select(choice)
                    } label: {
                        Circle()
                            .fill(choice.color)
                            .frame(width: 32, height: 32)
                            .contentShape(Circle())
                            .padding(4)
                            .overlay(
                                Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: 2)
                                    .padding(-4)
                                    .opacity(theme.accentHex == choice.hex ? 1 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.id)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: github

    private var githubCard: some View {
        VStack(spacing: 8) {
            Link(destination: URL(string: "https://github.com/sa3douk/VEXEL")!) {
                HStack(spacing: 10) {
                    GitHubMark(size: 17, color: NX.text)
                    Text("Github Repo")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(NX.text)
                        .environment(\.layoutDirection, .leftToRight)
                    Spacer(minLength: 0)
                    NXIcon(name: "back", size: 12, color: NX.text2)
                        .rotationEffect(.degrees(Loc.shared.isRTL ? 0 : 180))
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .nxGlassRounded(18, interactive: true)
            }
            .buttonStyle(.plain)

            Link(destination: URL(string: "https://github.com/sa3douk")!) {
                HStack(spacing: 10) {
                    GitHubMark(size: 17, color: NX.text)
                    Text("Github Profile")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(NX.text)
                        .environment(\.layoutDirection, .leftToRight)
                    Spacer(minLength: 0)
                    NXIcon(name: "back", size: 12, color: NX.text2)
                        .rotationEffect(.degrees(Loc.shared.isRTL ? 0 : 180))
                }
                .padding(.horizontal, 16)
                .frame(height: 52)
                .nxGlassRounded(18, interactive: true)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: pieces

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
    }

    private func card<Content: View>(title: String,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(NX.ar(14, .semibold)).foregroundStyle(NX.text)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardSurface)
    }
}
