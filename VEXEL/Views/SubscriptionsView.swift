import SwiftUI

struct SubscriptionsView: View {
    var onSettings: (() -> Void)? = nil
    @EnvironmentObject private var store: AppStore
    @State private var channelQuery = ""
    @State private var sortMode = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                Text(TR("قنوات"))
                    .font(NX.ar(15, .semibold))
                    .foregroundStyle(NX.text)
                Spacer(minLength: 0)
                Button { onSettings?() } label: {
                    ChannelAvatar(spec: "letter:\(Loc.shared.isRTL ? "س" : "S"):F3F5F8:A8C6F0", size: 30)
                }
                .buttonStyle(Pressable(scale: 0.94))
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    searchField
                    sortRow
                    LazyVStack(spacing: 0) {
                        ForEach(channels, id: \.id) { c in
                            channelRow(c)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(.bottom, NX.bottomPad)
            }
            .scrollIndicators(.hidden)
        }
    }

    struct SubRow: Identifiable {
        let id: String
        let name: String
        let avatar: String
        let subs: Int
    }

    /// Real subscriptions in the app, sample channels only in demo mode.
    private var channels: [SubRow] {
        let list: [SubRow]
        if Demo.isOn {
            list = Demo.channels.map { SubRow(id: $0.id, name: $0.display, avatar: $0.avatarSpec, subs: $0.subs) }
        } else {
            list = store.subs.map {
                SubRow(id: $0.id, name: $0.name, avatar: $0.avatar ?? "letter:\(String($0.name.prefix(1))):A8C6F0:6E93C8", subs: $0.subscribers ?? 0)
            }
        }
        guard sortMode == 1 else { return list }
        return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            NXIcon(name: "search", size: 17, color: NX.text3)
            TextField("", text: $channelQuery,
                      prompt: Text(TR("ابحث عن قناة")).foregroundColor(NX.text3))
                .font(NX.ar(16))
                .foregroundStyle(NX.text)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var sortRow: some View {
        HStack(spacing: 6) {
            Text(TR("ترتيب حسب:"))
                .font(NX.ar(12.5)).foregroundStyle(NX.text3)
            Menu {
                Button { sortMode = 0 } label: {
                    if sortMode == 0 { Label(TR("الأحدث"), systemImage: "checkmark") } else { Text(TR("الأحدث")) }
                }
                Button { sortMode = 1 } label: {
                    if sortMode == 1 { Label(TR("الاسم"), systemImage: "checkmark") } else { Text(TR("الاسم")) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(sortMode == 0 ? TR("الأحدث") : TR("الاسم"))
                        .font(NX.ar(12.5, .semibold)).foregroundStyle(NX.text)
                    NXIcon(name: "back", size: 12, color: NX.text2)
                        .rotationEffect(.degrees(-90))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private func channelRow(_ c: SubRow) -> some View {
        let subscribed = store.isSubscribed(c.id)
        // the row opens the channel; the subscribe button sits beside the link,
        // never inside it, so a tap on it toggles instead of navigating
        return HStack(spacing: 12) {
            NavigationLink(value: Route.channel(c.id)) {
                HStack(spacing: 12) {
                    ChannelAvatar(spec: c.avatar, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.name)
                            .font(NX.ar(14, .semibold))
                            .foregroundStyle(NX.text)
                            .lineLimit(1)
                        Text(Loc.shared.subscribers(c.subs))
                            .font(NX.ar(12))
                            .foregroundStyle(NX.text3)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressable(scale: 0.99))

            Button {
                store.toggleSub(channelID: c.id, name: c.name, avatar: c.avatar, subscribers: c.subs)
            } label: {
                Text(subscribed ? TR("مشترك") : TR("اشترك"))
                    .font(NX.ar(14, .semibold))
                    .lineLimit(1)
                    .foregroundStyle(subscribed ? NX.text2 : NX.ink)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background {
                        if subscribed {
                            Capsule().fill(Color.white.opacity(0.10))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                        } else {
                            Capsule().fill(NX.accent)
                        }
                    }
            }
            .buttonStyle(Pressable(scale: 0.95))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
    }

    private var sortRow: some View {
        HStack(spacing: 6) {
            Text(TR("ترتيب حسب:"))
                .font(NX.ar(12.5)).foregroundStyle(NX.text3)
            Menu {
                Button { sortMode = 0 } label: {
                    if sortMode == 0 { Label(TR("الأحدث"), systemImage: "checkmark") } else { Text(TR("الأحدث")) }
                }
                Button { sortMode = 1 } label: {
                    if sortMode == 1 { Label(TR("الاسم"), systemImage: "checkmark") } else { Text(TR("الاسم")) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(sortMode == 0 ? TR("الأحدث") : TR("الاسم"))
                        .font(NX.ar(12.5, .semibold)).foregroundStyle(NX.text)
                    NXIcon(name: "back", size: 12, color: NX.text2)
                        .rotationEffect(.degrees(-90))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private func channelRow(_ c: SubRow) -> some View {
        let subscribed = store.isSubscribed(c.id)
        return NavigationLink(value: Route.channel(c.id)) {
            HStack(spacing: 12) {
                ChannelAvatar(spec: c.avatar, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.name)
                        .font(NX.ar(13.5, .semibold))
                        .foregroundStyle(NX.text)
                        .lineLimit(1)
                    Text(Loc.shared.subscribers(c.subs))
                    .font(NX.ar(11.5))
                    .foregroundStyle(NX.text3)
                    .lineLimit(1)
                }
                Spacer(minLength: 6)
                Button {
                    store.toggleSub(channelID: c.id, name: c.name, avatar: c.avatar, subscribers: c.subs)
                } label: {
                    Text(subscribed ? TR("مشترك") : TR("اشترك"))
                        .font(NX.ar(12, .semibold))
                        .foregroundStyle(subscribed ? NX.text2 : NX.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background {
                            if subscribed {
                                Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            } else {
                                Capsule().fill(NX.accent)
                            }
                        }
                }
                .buttonStyle(Pressable(scale: 0.95))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
        }
        .buttonStyle(Pressable(scale: 0.99))
    }

}
