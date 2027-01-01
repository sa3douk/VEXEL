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
            ScrollView {
                VStack(spacing: 16) {
                    downloadsCard
                    languageCard
                    accentCard
                    cleanFeedCard
                    aboutCard
                    githubCard
                }
                .padding(.horizontal, NX.hpad)
                .padding(.top, 12)
                .padding(.bottom, NX.bottomPad)
            }
            .scrollIndicators(.hidden)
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
        card(icon: "lang", title: TR("اللغة"), subtitle: TR("الواجهة والاتجاه بيتغيّروا فورًا")) {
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

    // MARK: clean feed

    private var cleanFeedCard: some View {
        card(icon: "shield", title: TR("محتوى نضيف"),
             subtitle: TR("الرئيسية تستبعد الشورتس والفيديوهات القصيرة")) {
            Toggle(isOn: Binding(
                get: { store.settings.cleanFeed },
                set: { store.settings.cleanFeed = $0; store.persist() }
            )) {
                Text(TR("مفعّل"))
                    .font(NX.ar(13.5, .semibold))
                    .foregroundStyle(NX.text)
            }
            .tint(NX.accent)
            .padding(.horizontal, 16)
            .frame(height: 52)
            .nxGlassRounded(18, interactive: true)
        }
    }

    // MARK: accent

    private var accentCard: some View {
        card(icon: "palette", title: TR("لون التطبيق"), subtitle: TR("بيتغيّر في كل حاجة على طول")) {
            HStack(spacing: 10) {
                ForEach(NXTheme.palette) { choice in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeOut(duration: 0.2)) { theme.select(choice) }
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

    // MARK: about

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VexelMark(height: 20)
                Text(TR("عن التطبيق"))
                    .font(NX.ar(14.5, .bold))
                    .foregroundStyle(NX.text)
                Spacer(minLength: 0)
            }
            Text(TR("VEXEL مشغّل يوتيوب خفيف وسريع، من غير إعلانات ومن غير تسجيل دخول. بتتفرج على اللي بتحبه، وكل حاجة بتفضل على جهازك — مفيش حساب ولا بيانات بتروح لأي حد."))
                .font(NX.ar(13))
                .lineSpacing(6)
                .foregroundStyle(NX.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardSurface)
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

    private func card<Content: View>(icon: String, title: String, subtitle: String,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                NXIcon(name: icon, size: 16, color: NX.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(NX.ar(14, .semibold)).foregroundStyle(NX.text)
                    Text(subtitle).font(NX.ar(11.5)).foregroundStyle(NX.text3)
                }
                Spacer(minLength: 0)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardSurface)
    }
}
