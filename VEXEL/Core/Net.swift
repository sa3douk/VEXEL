import Foundation
import Network

// MARK: - Instance pool (fallbacks only: the main engine is InnerTube)
enum Pool {
    static let builtInPiped = [
        "https://api.piped.private.coffee",
        "https://pipedapi.ducks.party",
        "https://pipedapi.kavin.rocks"
    ]
    static let builtInInvidious = [
        "https://invidious.materialio.us",
        "https://yewtu.be"
    ]

    /// A user-supplied instance is tried first.
    static var piped: [String] {
        let custom = UserDefaults.standard.string(forKey: "nx.customInstance") ?? ""
        var list = builtInPiped
        if !custom.isEmpty, custom.hasPrefix("http") {
            list.insert(custom.trimmingCharacters(in: .whitespaces), at: 0)
        }
        return list
    }
}

// MARK: - HTTP
enum HTTP {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 14
        c.timeoutIntervalForResource = 28
        c.requestCachePolicy = .useProtocolCachePolicy
        c.httpAdditionalHeaders = ["Accept-Language": "ar,en;q=0.8"]
        return URLSession(configuration: c)
    }()

    /// Raw bytes for one request. Throws `NXError` with a message worth showing.
    static func data(url: URL, method: String = "GET", body: Data? = nil,
                     headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.httpBody = body
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw NXError.network(TR("رد غير معروف من السيرفر"))
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 403 || http.statusCode == 429 { throw NXError.blocked }
            throw NXError.network(Loc.shared.serverError(http.statusCode))
        }
        return data
    }

    static func json<T: Decodable>(_ url: URL, method: String = "GET", body: Data? = nil,
                                   headers: [String: String] = [:]) async throws -> T {
        var all = headers
        if body != nil { all["Content-Type"] = "application/json" }
        let data = try await data(url: url, method: method, body: body, headers: all)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw NXError.network(TR("البيانات وصلت بشكل غير متوقع"))
        }
    }
}

// MARK: - Piped client (fallback)
/// Whether third-party mirrors may be contacted. Set from settings; read by the
/// fallback paths so that with it off no fallback request is ever made.
enum Fallback {
    nonisolated(unsafe) static var allowed = true
}

actor PipedClient {
    static let shared = PipedClient()
    private var preferred = 0
    private var deadUntil: [String: Date] = [:]

    private func alive(_ base: String) -> Bool {
        if let until = deadUntil[base], until > Date() { return false }
        return true
    }

    func get<T: Decodable>(_ path: String) async throws -> T {
        guard Fallback.allowed else { throw NXError.blocked }
        let list = Pool.piped
        guard !list.isEmpty else { throw NXError.noInstance }
        var lastError: Error = NXError.noInstance
        for offset in 0..<list.count {
            let idx = (preferred + offset) % list.count
            let base = list[idx]
            guard alive(base) else { continue }
            guard let url = URL(string: base + path) else { continue }
            do {
                let value: T = try await HTTP.json(url)
                preferred = idx
                return value
            } catch {
                lastError = error
                deadUntil[base] = Date().addingTimeInterval(90)   // rest it, try the next one
                continue
            }
        }
        throw lastError
    }

    func trending(region: String) async throws -> [PipedVideoItem] {
        try await get("/trending?region=\(region)")
    }

    func search(_ q: String, filter: String = "videos") async throws -> PipedSearchResponse {
        try await get("/search?q=\(URLSafe.query(q))&filter=\(URLSafe.pathID(filter))")
    }

    func stream(_ id: String) async throws -> PipedStreamInfo {
        let safe = URLSafe.pathID(id)
        guard !safe.isEmpty else { throw NXError.network(TR("معرّف غير صالح")) }
        return try await get("/streams/\(safe)")
    }

    func channel(_ id: String) async throws -> PipedChannel {
        let safe = URLSafe.pathID(id)
        guard !safe.isEmpty else { throw NXError.network(TR("معرّف غير صالح")) }
        return try await get("/channel/\(safe)")
    }

    func comments(_ id: String) async throws -> PipedComments {
        let safe = URLSafe.pathID(id)
        guard !safe.isEmpty else { throw NXError.network(TR("معرّف غير صالح")) }
        return try await get("/comments/\(safe)")
    }

    func playlist(_ id: String) async throws -> PipedPlaylist {
        let safe = URLSafe.pathID(id)
        guard !safe.isEmpty else { throw NXError.network(TR("معرّف غير صالح")) }
        return try await get("/playlists/\(safe)")
    }
}

// MARK: - Invidious (last resort)
struct InvFormat: Codable {
    var url: String?
    var itag: String?
    var qualityLabel: String?
    var container: String?
    var type: String?
}
struct InvVideo: Codable {
    var title: String?
    var formatStreams: [InvFormat]?
    var adaptiveFormats: [InvFormat]?
    var hlsUrl: String?
    var liveNow: Bool?
}

struct InvThumb: Codable { var url: String?; var quality: String?; var width: Int? }

struct InvVideoItem: Codable {
    var title: String?
    var videoId: String?
    var author: String?
    var authorId: String?
    var lengthSeconds: Int?
    var viewCount: Int?
    var published: Int?
    var publishedText: String?
    var videoThumbnails: [InvThumb]?

    func toItem() -> PipedVideoItem {
        var it = PipedVideoItem()
        it.type = "stream"
        it.url = videoId.map { "/watch?v=\($0)" }
        it.title = title
        it.uploaderName = author
        it.uploaderUrl = authorId.map { "/channel/\($0)" }
        it.duration = lengthSeconds
        it.views = viewCount
        it.uploaded = published
        it.uploadedDate = publishedText
        return it
    }
}

struct InvChannelVideos: Codable {
    var videos: [InvVideoItem]?
    var author: String?
    var authorId: String?
    var subCount: Int?
    var description: String?
    var authorThumbnails: [InvThumb]?
    var authorBanners: [InvThumb]?
}

struct InvPlaylist: Codable {
    var title: String?
    var videos: [InvVideoItem]?
}

enum InvidiousClient {
    /// Tries every known instance in order and returns the first usable answer.
    static func first<T: Decodable>(_ path: String, as: T.Type) async -> T? {
        for base in Pool.builtInInvidious {
            guard let url = URL(string: base + path) else { continue }
            if let v: T = try? await HTTP.json(url) { return v }
        }
        return nil
    }

    static func trending(region: String) async -> [PipedVideoItem] {
        let list = await first("/api/v1/trending?region=\(region)", as: [InvVideoItem].self)
        return (list ?? []).map { $0.toItem() }
    }

    static func channelVideos(id: String) async -> [PipedVideoItem] {
        let res = await first("/api/v1/channels/\(id)/videos", as: InvChannelVideos.self)
        return (res?.videos ?? []).map { $0.toItem() }
    }

    static func channelInfo(id: String) async -> InvChannelVideos? {
        await first("/api/v1/channels/\(id)", as: InvChannelVideos.self)
    }

    static func playlistVideos(id: String) async -> [PipedVideoItem] {
        let res = await first("/api/v1/playlists/\(id)", as: InvPlaylist.self)
        return (res?.videos ?? []).map { $0.toItem() }
    }

    static func streamURL(videoID: String) async -> URL? {
        for base in Pool.builtInInvidious {
            guard let url = URL(string: "\(base)/api/v1/videos/\(videoID)?local=true") else { continue }
            if let v: InvVideo = try? await HTTP.json(url),
               let first = v.formatStreams?.first,
               let s = first.url, let u = URL(string: s) {
                return u
            }
        }
        return nil
    }
}

// MARK: - API facade
//
// One entry point for the screens. YouTube's own API first; the public
// instances are kept only as a safety net for the rare video YouTube refuses.
struct SearchPage {
    var items: [PipedVideoItem]
    var next: String?
    var source: String
    var token: String?      // InnerTube continuation, when the page came from the engine
}

enum API {
    struct HomePage {
        var items: [PipedVideoItem]
        var next: String?
    }

    static func home(region: String) async throws -> HomePage {
        if let page = try? await InnerTube.home(), !page.items.isEmpty {
            return HomePage(items: page.items, next: page.next)
        }
        if let items = try? await PipedClient.shared.trending(region: region), !items.isEmpty {
            return HomePage(items: items, next: nil)
        }
        let inv = await InvidiousClient.trending(region: region)
        if inv.isEmpty { throw NXError.network(TR("السيرفرات مش راجعة بفيديوهات دلوقتي. جرّب تحديث.")) }
        return HomePage(items: inv, next: nil)
    }

    static func homeMore(_ token: String) async -> HomePage? {
        guard let page = try? await InnerTube.homeMore(token), !page.items.isEmpty else { return nil }
        return HomePage(items: page.items, next: page.next)
    }

    static func search(_ q: String, filter: SearchFilter = SearchFilter(), region: String) async throws -> SearchPage {
        if let page = try? await InnerTube.search(q, filter: filter), !page.items.isEmpty {
            return SearchPage(items: page.items, next: page.next, source: "YouTube", token: page.next)
        }
        guard Fallback.allowed else { return SearchPage(items: [], next: nil, source: "YouTube", token: nil) }
        let pipedFilter = filter.type == .channel ? "channels" : "videos"
        if let res = try? await PipedClient.shared.search(q, filter: pipedFilter), let items = res.items, !items.isEmpty {
            return SearchPage(items: items, next: res.nextpage, source: "Piped", token: nil)
        }
        let enc = URLSafe.query(q)
        let type = filter.type == .channel ? "channel" : "video"
        if let res = await InvidiousClient.first("/api/v1/search?q=\(enc)&type=\(type)", as: [InvVideoItem].self), !res.isEmpty {
            return SearchPage(items: res.map { $0.toItem() }, next: nil, source: "Invidious", token: nil)
        }
        throw NXError.network(TR("مفيش حاجة بالاسم ده"))
    }

    static func searchMore(_ token: String) async throws -> SearchPage {
        let page = try await InnerTube.searchMore(token)
        return SearchPage(items: page.items, next: page.next, source: "YouTube", token: page.next)
    }

    static func suggestions(_ q: String) async -> [String] {
        await InnerTube.suggestions(q)
    }

    static func watch(_ id: String) async throws -> PipedStreamInfo {
        if let watch = try? await InnerTube.watch(id), watch.info.title != nil {
            return watch.info
        }
        if let info = try? await PipedClient.shared.stream(id) { return info }
        throw NXError.noStream
    }

    static func comments(_ id: String) async -> [PipedComment] {
        let engine = await InnerTube.comments(videoID: id)
        if !engine.items.isEmpty { return engine.items }
        if let piped = try? await PipedClient.shared.comments(id), let list = piped.comments, !list.isEmpty {
            return list
        }
        return []
    }

    static func channel(_ id: String) async throws -> PipedChannel {
        if let c = try? await InnerTube.channel(id), c.name != nil {
            return c
        }
        if let c = try? await PipedClient.shared.channel(id), c.name != nil, !(c.relatedStreams ?? []).isEmpty {
            return c
        }
        if let inv = await InvidiousClient.channelInfo(id: id) {
            var c = PipedChannel()
            c.id = id
            c.name = inv.author
            c.subscriberCount = inv.subCount
            c.description = inv.description
            c.avatarUrl = inv.authorThumbnails?.last?.url
            c.bannerUrl = inv.authorBanners?.last?.url
            c.relatedStreams = await InvidiousClient.channelVideos(id: id)
            return c
        }
        throw NXError.network(TR("السيرفر مش راجع ببيانات القناة دلوقتي"))
    }

    static func channelVideos(_ id: String) async -> [PipedVideoItem] {
        if let c = try? await InnerTube.channel(id), let list = c.relatedStreams, !list.isEmpty { return list }
        return await InvidiousClient.channelVideos(id: id)
    }

    static func playlist(_ id: String) async -> PipedPlaylist? {
        if let p = try? await PipedClient.shared.playlist(id) { return p }
        if let inv = await InvidiousClient.first("/api/v1/playlists/\(id)", as: InvPlaylist.self) {
            var p = PipedPlaylist()
            p.name = inv.title
            p.relatedStreams = (inv.videos ?? []).map { $0.toItem() }
            return p
        }
        return nil
    }
}

// MARK: - Playback
struct ResolvedStream {
    let url: URL
    let source: String
    let isHLS: Bool
    /// Highest first, for the quality menu.
    var qualities: [StreamQuality] = []
}

struct StreamQuality: Hashable {
    let label: String        // "1080p"
    let height: Int
    let bitrate: Int?        // cap handed to AVPlayer
}

enum StreamResolver {
    /// One resolved url per video, so reopening a video never resolves twice.
    private static var cache: [String: ResolvedStream] = [:]
    private static let cacheQueue = DispatchQueue(label: "vexel.stream.cache")

    static func cached(_ videoID: String) -> ResolvedStream? {
        cacheQueue.sync { cache[videoID] }
    }

    private static func remember(_ videoID: String, _ stream: ResolvedStream) {
        cacheQueue.sync { cache[videoID] = stream }
    }

    /// Picks what AVPlayer plays best: YouTube's adaptive HLS first, then a
    /// single muxed file, then the public instances.
    static func resolve(_ info: PipedStreamInfo, videoID: String) async -> ResolvedStream? {
        if let hit = cached(videoID) { return hit }
        if let hls = info.hls, let u = URL(string: hls) {
            let s = ResolvedStream(url: u, source: TR("يوتيوب مباشر"), isHLS: true,
                                   qualities: qualities(from: info))
            remember(videoID, s)
            return s
        }
        if let best = bestMuxed(info), let s = best.url, let u = URL(string: s) {
            let stream = ResolvedStream(url: u, source: TR("يوتيوب مباشر"), isHLS: false,
                                        qualities: qualities(from: info))
            remember(videoID, stream)
            return stream
        }
        if let info2 = try? await PipedClient.shared.stream(videoID) {
            if let best = bestMuxed(info2), let s = best.url, let u = URL(string: s) {
                return ResolvedStream(url: u, source: "Piped", isHLS: false, qualities: qualities(from: info2))
            }
            if let hls = info2.hls, let u = URL(string: hls) {
                return ResolvedStream(url: u, source: "Piped HLS", isHLS: true, qualities: qualities(from: info2))
            }
        }
        if let u = await InvidiousClient.streamURL(videoID: videoID) {
            let s = ResolvedStream(url: u, source: "Invidious", isHLS: u.absoluteString.contains(".m3u8"))
            remember(videoID, s)
            return s
        }
        return nil
    }

    static func bestMuxed(_ info: PipedStreamInfo) -> PipedStream? {
        info.playableMuxed.max { heightOf($0.quality) < heightOf($1.quality) }
    }

    static func qualities(from info: PipedStreamInfo) -> [StreamQuality] {
        var seen = Set<Int>()
        var out: [StreamQuality] = []
        for s in (info.videoStreams ?? []) {
            let h = heightOf(s.quality)
            guard h > 0, !seen.contains(h) else { continue }
            seen.insert(h)
            out.append(StreamQuality(label: s.quality ?? "\(h)p", height: h, bitrate: s.bitrate))
        }
        return out.sorted { $0.height > $1.height }
    }

    static func heightOf(_ q: String?) -> Int {
        guard let q = q else { return 0 }
        return Int(q.prefix { $0.isNumber }) ?? 0
    }
}

// MARK: - Captions

struct CaptionCue: Hashable {
    let start: Double
    let end: Double
    let text: String
}

/// Loads a video's caption track from YouTube and answers "what is said now".
/// Translation is the same track with a target language added.
final class CaptionStore: ObservableObject {
    static let shared = CaptionStore()

    @Published private(set) var cues: [CaptionCue] = []
    @Published private(set) var loading = false
    @Published private(set) var label: String?
    @Published var enabled = false

    private var key = ""

    func text(at seconds: Double) -> String? {
        guard !cues.isEmpty else { return nil }
        var lo = 0, hi = cues.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let cue = cues[mid]
            if seconds < cue.start { hi = mid - 1 }
            else if seconds >= cue.end { lo = mid + 1 }
            else { return cue.text }
        }
        return nil
    }

    func reset() {
        cues = []
        enabled = false
        label = nil
        key = ""
    }

    func load(base: String, language: String?, name: String) async {
        guard var url = URL(string: base) else { return }
        let stamp = base + (language ?? "") + name
        if stamp == key, !cues.isEmpty { return }
        loading = true
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var items = parts?.queryItems ?? []
        items.removeAll { $0.name == "fmt" || $0.name == "tlang" }
        items.append(URLQueryItem(name: "fmt", value: "json3"))
        if let language { items.append(URLQueryItem(name: "tlang", value: language)) }
        parts?.queryItems = items
        if let built = parts?.url { url = built }

        let data = (try? await URLSession.shared.data(from: url))?.0
        var parsed: [CaptionCue] = []
        if let data,
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let events = root["events"] as? [[String: Any]] {
            for e in events {
                let start = (e["tStartMs"] as? Double) ?? Double(e["tStartMs"] as? Int ?? 0)
                let dur = (e["dDurationMs"] as? Double) ?? Double(e["dDurationMs"] as? Int ?? 0)
                guard dur > 0 else { continue }
                let text = (e["segs"] as? [[String: Any]] ?? [])
                    .compactMap { $0["utf8"] as? String }
                    .joined()
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                parsed.append(CaptionCue(start: start / 1000, end: (start + dur) / 1000, text: text))
            }
        }
        let loaded = parsed
        await MainActor.run {
            self.cues = loaded
            self.loading = false
            self.label = name
            self.key = stamp
            if !loaded.isEmpty { self.enabled = true }
        }
    }
}

// MARK: - Connectivity

/// Watches the network so a screen that failed can try again on its own the
/// moment the connection comes back, without the user pulling to refresh.
final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()
    @Published private(set) var online = true

    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            DispatchQueue.main.async {
                guard let self, self.online != up else { return }
                self.online = up
            }
        }
        monitor.start(queue: DispatchQueue(label: "vexel.network"))
    }
}
