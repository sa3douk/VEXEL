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
                    .font(NX.ar(19, .bold))
                    .foregroundStyle(NX.text)
                Spacer(minLength: 0)
                Color.clear.frame(width: 40, height: 40)
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    searchField
                    sortRow
                    if channels.isEmpty {
                        EmptyBox(icon: "user", title: TR("مفيش قنوات لسه"),
                                 subtitle: TR("افتح أي قناة واشترك فيها، وهتلاقيها هنا."))
                            .padding(.top, 40)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(channels, id: \.id) { c in
                                channelRow(c)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.bottom, NX.bottomPad + 24)
            }
            .scrollIndicators(.hidden)
            .refreshable { await refreshSubs() }
        }
    }

    /// Pull to refresh: asks the server for each subscribed channel again.
    private func refreshSubs() async {
        guard !Demo.isOn, !store.subs.isEmpty else { return }
        for sub in store.subs {
            if let c = try? await API.channel(sub.id), let name = c.name {
                store.updateSub(id: sub.id, name: name, avatar: c.avatarUrl, subscribers: c.subscriberCount)
            }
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
        // the search field filters what is on screen
        let q = channelQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = q.isEmpty ? list : list.filter { $0.name.localizedCaseInsensitiveContains(q) }
        guard sortMode == 1 else { return filtered }
        return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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
                    if sortMode == 0 { Label(TR("الاشتراك"), systemImage: "checkmark") } else { Text(TR("الاشتراك")) }
                }
                Button { sortMode = 1 } label: {
                    if sortMode == 1 { Label(TR("الاسم"), systemImage: "checkmark") } else { Text(TR("الاسم")) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(sortMode == 0 ? TR("الاشتراك") : TR("الاسم"))
                        .font(NX.ar(12.5, .semibold)).foregroundStyle(NX.text)
                    NXIcon(name: "back", size: 12, color: NX.text2)
                        .rotationEffect(.degrees(-90))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NX.hpad)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private func channelRow(_ c: SubRow) -> some View {
        // demo channels are shown because they are the sample subscriptions
        let subscribed = Demo.isOn || store.isSubscribed(c.id)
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
        .padding(.horizontal, NX.hpad)
        .padding(.vertical, 9)
    }
}
