import Foundation
import SwiftUI


final class AppStore: ObservableObject {
    @Published var subs: [ChannelLite] = []
    @Published var history: [VideoLite] = []
    @Published var saved: [VideoLite] = []
    @Published var playlists: [LocalPlaylist] = []
    @Published var liked: [String] = []
    @Published var settings = NXSettings()

    private let key = "nx.store.v1"

    private struct Snapshot: Codable {
        var subs: [ChannelLite]
        var history: [VideoLite]
        var saved: [VideoLite]
        var playlists: [LocalPlaylist]
        var settings: NXSettings
        var liked: [String]?      // added later: older saves simply have none
    }

    var demoAvatar: String { Demo.isOn ? "asset:av01" : "" }

    init() {
        load()
        Fallback.allowed = settings.useFallbackProviders
        if Demo.isOn { seedDemo() }
    }

    private func seedDemo() {
        // reference screens show the "Subscribe" call to action, so demo starts unsubscribed
        if subs.isEmpty && !Demo.isOn { subs = Demo.subscriptions }
        if playlists.isEmpty { playlists = Demo.playlists }
        if history.isEmpty {
            history = Demo.videos.prefix(3).map { v in
                VideoLite(id: v.videoID ?? "", title: v.displayTitle, channelName: v.uploaderName ?? "",
                          channelID: v.channelID, duration: v.duration, viewedAt: Date(), progress: nil)
            }
        }
        if saved.isEmpty {
            saved = Demo.videos.dropFirst(4).prefix(2).map { v in
                VideoLite(id: v.videoID ?? "", title: v.displayTitle, channelName: v.uploaderName ?? "",
                          channelID: v.channelID, duration: v.duration, viewedAt: nil, progress: nil)
            }
        }
    }

    // MARK: persistence
    func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        subs = snap.subs
        history = snap.history
        saved = snap.saved
        playlists = snap.playlists
        liked = snap.liked ?? []
        settings = snap.settings
    }

    func persist() {
        let snap = Snapshot(subs: subs, history: history, saved: saved, playlists: playlists,
                            settings: settings, liked: liked)
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: subscriptions
    func isSubscribed(_ channelID: String?) -> Bool {
        guard let id = channelID else { return false }
        return subs.contains { $0.id == id }
    }

    func updateSub(id: String, name: String?, avatar: String?, subscribers: Int?) {
        guard let i = subs.firstIndex(where: { $0.id == id }) else { return }
        if let name { subs[i].name = name }
        if let avatar, !avatar.isEmpty { subs[i].avatar = avatar }
        if let subscribers { subs[i].subscribers = subscribers }
        persist()
    }

    func toggleSub(channelID: String?, name: String?, avatar: String?, subscribers: Int? = nil) {
        guard let id = channelID else { return }
        if let i = subs.firstIndex(where: { $0.id == id }) {
            subs.remove(at: i)
        } else {
            subs.append(ChannelLite(id: id, name: name ?? TR("قناة"), avatar: avatar, subscribers: subscribers))
        }
        persist()
    }

    // MARK: history / library
    func noteWatch(id: String, title: String, channel: String, channelID: String?, duration: Int?) {
        let item = VideoLite(id: id, title: title, channelName: channel, channelID: channelID, duration: duration, viewedAt: Date(), progress: nil)
        history.removeAll { $0.id == id }
        history.insert(item, at: 0)
        if history.count > 120 { history = Array(history.prefix(120)) }
        persist()
    }

    func isSaved(_ id: String) -> Bool { saved.contains { $0.id == id } }

    func isLiked(_ id: String) -> Bool { liked.contains(id) }

    func toggleLiked(_ id: String) {
        guard !id.isEmpty else { return }
        if let i = liked.firstIndex(of: id) { liked.remove(at: i) } else { liked.append(id) }
        persist()
    }

    func toggleSave(id: String, title: String, channel: String, channelID: String?, duration: Int?) {
        if isSaved(id) {
            saved.removeAll { $0.id == id }
        } else {
            saved.insert(VideoLite(id: id, title: title, channelName: channel, channelID: channelID, duration: duration, viewedAt: nil, progress: nil), at: 0)
        }
        persist()
    }

    func setFallbackProviders(_ on: Bool) {
        guard settings.useFallbackProviders != on else { return }
        settings.useFallbackProviders = on
        Fallback.allowed = on
        persist()
    }

    func setBackgroundAudio(_ on: Bool) {
        guard settings.backgroundAudio != on else { return }
        settings.backgroundAudio = on
        persist()
    }

    func clearHistory() { history = []; persist() }

    /// Where the user stopped watching, so the video resumes there next time.
    func noteProgress(id: String, progress: Double) {
        guard !id.isEmpty, progress > 0.01, progress < 0.98 else { return }
        guard let i = history.firstIndex(where: { $0.id == id }) else { return }
        guard abs((history[i].progress ?? 0) - progress) > 0.01 else { return }
        history[i].progress = progress
        persist()
    }

    func savedProgress(_ id: String) -> Double? {
        guard let p = history.first(where: { $0.id == id })?.progress, p > 0.02, p < 0.97 else { return nil }
        return p
    }

    // MARK: playlists
    func createPlaylist(named name: String) {
        playlists.append(LocalPlaylist(name: name))
        persist()
    }

    func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        persist()
    }

    func removeVideo(_ videoID: String, from playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[i].videos.removeAll { $0.id == videoID }
        persist()
    }

    func moveVideo(in playlistID: UUID, from: Int, to: Int) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        let count = playlists[i].videos.count
        guard from >= 0, from < count, to >= 0, to < count, from != to else { return }
        let v = playlists[i].videos.remove(at: from)
        playlists[i].videos.insert(v, at: to)
        persist()
    }

    func add(_ video: VideoLite, to playlistID: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        if !playlists[i].videos.contains(where: { $0.id == video.id }) {
            playlists[i].videos.append(video)
            persist()
        }
    }
}
