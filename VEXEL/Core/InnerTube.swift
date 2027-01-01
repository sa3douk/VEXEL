import Foundation

// MARK: - Request context
//
// Everything here talks to YouTube's own API (youtubei/v1), the same way the
// official apps do: no server of ours, no key of ours. Three clients are used,
// each for what it is best at:
//   .ios  -> the player: returns the adaptive HLS manifest AVPlayer wants
//   .vr   -> the home feed: returns topic shelves without a sign-in
//   .web  -> search, watch page metadata, channels, comments
/// Anything YouTube marks as age-restricted or adult is dropped before it can
/// reach the interface, and remembered so it never comes back through a feed.
enum AdultFilter {
    private static let key = "nx.adult.blocked.v1"
    private static let q = DispatchQueue(label: "vexel.adult")
    private static var blocked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])

    static func isBlocked(_ id: String?) -> Bool {
        guard let id, !id.isEmpty else { return false }
        return q.sync { blocked.contains(id) }
    }

    static func block(_ id: String?) {
        guard let id, !id.isEmpty else { return }
        q.sync {
            guard !blocked.contains(id) else { return }
            blocked.insert(id)
            UserDefaults.standard.set(Array(blocked), forKey: key)
        }
    }

    /// True when the row itself carries YouTube's 18+ / age-restricted mark.
    static func flagged(_ node: JT) -> Bool {
        for badge in node["badges"].array {
            let label = badge["metadataBadgeRenderer"]["label"].string
                ?? badge["metadataBadgeRenderer"]["accessibilityData"]["label"].string
                ?? ""
            if label.contains("18+") { return true }
            if label.lowercased().contains("age-restricted") { return true }
        }
        for overlay in node["contentImage"]["thumbnailViewModel"]["overlays"].array {
            for badge in overlay["thumbnailBottomOverlayViewModel"]["badges"].array {
                if let t = badge["thumbnailBadgeViewModel"]["text"].string, t.contains("18+") { return true }
            }
        }
        if node["contentRating"]["ytRating"].string == "ytAgeRestricted" { return true }
        if node["isFamilySafe"].bool == false { return true }
        return false
    }
}

enum YTClient {
    case web, ios, vr

    var name: String {
        switch self {
        case .web: return "WEB"
        case .ios: return "IOS"
        case .vr: return "ANDROID_VR"
        }
    }
    var version: String {
        switch self {
        case .web: return "2.20251120.01.00"
        case .ios: return "20.10.4"
        case .vr: return "1.65.10"
        }
    }
    var headerID: String {
        switch self {
        case .web: return "1"
        case .ios: return "5"
        case .vr: return "28"
        }
    }
    var userAgent: String {
        switch self {
        case .web:
            return "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        case .ios:
            return "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
        case .vr:
            return "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
        }
    }
    var extra: [String: Any] {
        switch self {
        case .web:
            return [:]
        case .ios:
            return ["deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"]
        case .vr:
            return ["deviceMake": "Oculus", "deviceModel": "Quest 3", "osName": "Android",
                    "osVersion": "12L", "androidSdkVersion": 32]
        }
    }
}

enum YTCtx {
    static var hl = "ar"
    static var gl = "EG"
}

// MARK: - Tiny JSON reader
//
// YouTube answers with deeply nested renderer objects whose shape changes
// often. A small reader keeps the parsing code honest: every accessor returns
// nil/empty instead of trapping, and `find` reaches a renderer wherever it sits.
struct JT {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw }

    static let none = JT(nil)

    subscript(key: String) -> JT {
        guard let d = raw as? [String: Any] else { return .none }
        return JT(d[key])
    }

    subscript(index: Int) -> JT {
        guard let a = raw as? [Any], index >= 0, index < a.count else { return .none }
        return JT(a[index])
    }

    var isEmpty: Bool { raw == nil || raw is NSNull }
    var exists: Bool { !isEmpty }

    var string: String? {
        if let s = raw as? String { return s.isEmpty ? nil : s }
        if let n = raw as? NSNumber { return n.stringValue }
        return nil
    }

    var int: Int? {
        if let n = raw as? NSNumber { return n.intValue }
        if let s = raw as? String { return CountParser.int(s) }
        return nil
    }

    var double: Double? {
        if let n = raw as? NSNumber { return n.doubleValue }
        if let s = raw as? String { return Double(s) }
        return nil
    }

    var bool: Bool? {
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        return nil
    }

    var array: [JT] { (raw as? [Any])?.map { JT($0) } ?? [] }
    var object: [String: Any] { raw as? [String: Any] ?? [:] }

    /// YouTube's two text shapes: {"simpleText": "..."} or {"runs": [{"text": "..."}]}
    var text: String? {
        if let s = string { return s }
        if let s = self["simpleText"].string { return s }
        let runs = self["runs"].array
        if !runs.isEmpty {
            let joined = runs.compactMap { $0.string ?? $0["text"].string }.joined()
            return joined.isEmpty ? nil : joined
        }
        if let s = self["content"].string { return s }
        return nil
    }

    var thumbURL: String? {
        let list = self["thumbnails"].array
        if list.isEmpty { return nil }
        // last = biggest
        return (list.last?["url"].string ?? list.first?["url"].string)?.fixedURL
    }

    /// First object under this key anywhere in the tree.
    func find(_ key: String) -> JT? {
        if let v = object[key], !(v is NSNull) { return JT(v) }
        for (_, value) in object {
            if let found = JT(value).find(key) { return found }
        }
        for item in array {
            if let found = item.find(key) { return found }
        }
        return nil
    }

    func findAll(_ key: String) -> [JT] {
        var out: [JT] = []
        if let v = object[key], !(v is NSNull) { out.append(JT(v)) }
        for (_, value) in object { out.append(contentsOf: JT(value).findAll(key)) }
        for item in array { out.append(contentsOf: item.findAll(key)) }
        return out
    }

    func firstText(where predicate: (String) -> Bool) -> String? {
        if let t = text, predicate(t) { return t }
        for (_, value) in object {
            if let t = JT(value).firstText(where: predicate) { return t }
        }
        for item in array {
            if let t = item.firstText(where: predicate) { return t }
        }
        return nil
    }
}

extension String {
    /// YouTube sometimes sends protocol-relative URLs.
    var fixedURL: String {
        if hasPrefix("//") { return "https:" + self }
        return self
    }
}

// MARK: - Numbers and durations out of localised text
enum CountParser {
    private static let arabicDigits = "٠١٢٣٤٥٦٧٨٩"
    private static let persianDigits = "۰۱۲۳۴۵۶۷۸۹"

    static func ascii(_ s: String) -> String {
        var out = ""
        for ch in s {
            if let i = arabicDigits.firstIndex(of: ch) {
                out.append(String(arabicDigits.distance(from: arabicDigits.startIndex, to: i)))
            } else if let i = persianDigits.firstIndex(of: ch) {
                out.append(String(persianDigits.distance(from: persianDigits.startIndex, to: i)))
            } else if ch == "٫" {
                out.append(".")
            } else {
                out.append(ch)
            }
        }
        return out
    }

    static func int(_ s: String) -> Int? {
        let clean = ascii(s)
        guard let digits = clean.range(of: "[0-9]+", options: .regularExpression) else { return nil }
        return Int(clean[digits])
    }

    /// "1.4 مليار" / "4.57 مليون" / "16 ألف" / "1.2M" / "1,852,222,880 مشاهدة"
    static func count(_ s: String) -> Int? {
        let clean = ascii(s)
        // "1,852,222,880 مشاهدة" / "١٬٨٥٢٬٢٢٢٬٨٨٠": grouped thousands, not decimals
        if let grouped = clean.range(of: "[0-9]{1,3}([,٬][0-9]{3})+", options: .regularExpression) {
            let digits = clean[grouped].filter { $0.isNumber }
            if let n = Int(digits) { return n }
        }
        guard let numRange = clean.range(of: "[0-9]+([.][0-9]+)?", options: .regularExpression) else { return nil }
        let number = Double(clean[numRange]) ?? 0
        let rest = String(clean[numRange.upperBound...]).lowercased()
        if rest.contains("مليار") || rest.contains("billion") || rest.contains("b") { return Int(number * 1_000_000_000) }
        if rest.contains("مليون") || rest.contains("million") || rest.contains("m") { return Int(number * 1_000_000) }
        if rest.contains("ألف") || rest.contains("الف") || rest.contains("thousand") || rest.contains("k") { return Int(number * 1_000) }
        return Int(number)
    }

    /// "26:12" / "1:02:33"
    static func duration(_ s: String) -> Int? {
        let parts = ascii(s).split(separator: ":").map { Int($0) ?? 0 }
        guard !parts.isEmpty else { return nil }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts[0]
    }
}

// MARK: - Search filters (YouTube's own protobuf `params`)
enum SearchType: Int {
    case all = 0, video = 1, channel = 2, playlist = 3
}

enum SearchSort: Int {
    case relevance = 0, rating = 1, date = 2, views = 3
}

struct SearchFilter {
    var type: SearchType = .all
    var sort: SearchSort = .relevance

    var isDefault: Bool { type == .all && sort == .relevance }

    /// Hand-built protobuf: message{ 1: sort, 2: bytes{ 2: type } }
    var params: String? {
        guard !isDefault else { return nil }
        var inner: [UInt8] = []
        if type != .all { inner += Protobuf.varintField(2, UInt64(type.rawValue)) }
        var outer: [UInt8] = []
        if sort != .relevance { outer += Protobuf.varintField(1, UInt64(sort.rawValue)) }
        if !inner.isEmpty {
            outer += Protobuf.varint(UInt64((2 << 3) | 2))          // field 2, length-delimited
            outer += Protobuf.varint(UInt64(inner.count))
            outer += inner
        }
        return Data(outer).base64EncodedString()
    }
}

enum Protobuf {
    static func varint(_ value: UInt64) -> [UInt8] {
        var v = value
        var out: [UInt8] = []
        while true {
            let byte = UInt8(v & 0x7f)
            v >>= 7
            if v == 0 { out.append(byte); return out }
            out.append(byte | 0x80)
        }
    }

    static func varintField(_ field: Int, _ value: UInt64) -> [UInt8] {
        varint(UInt64(field << 3)) + varint(value)
    }
}

// MARK: - The engine
enum InnerTube {
    private static let origin = "https://www.youtube.com"
    // A serial queue instead of NSLock: the cache is read and written from
    // async functions, where NSLock.lock() is not allowed at all.
    private static let cacheQueue = DispatchQueue(label: "vexel.innertube.cache")
    private static var cachedVisitor: String?
    private static var cachedCommentsToken: [String: String] = [:]

    private static func cachedGuest() -> String? { cacheQueue.sync { cachedVisitor } }
    private static func storeGuest(_ value: String) { cacheQueue.sync { cachedVisitor = value } }
    private static func cachedToken(_ id: String) -> String? { cacheQueue.sync { cachedCommentsToken[id] } }
    private static func storeToken(_ id: String, _ token: String) { cacheQueue.sync { cachedCommentsToken[id] = token } }

    // MARK: transport

    static func post(_ endpoint: String,
                     client: YTClient,
                     body: [String: Any],
                     visitor: String? = nil) async throws -> JT {
        guard let url = URL(string: "\(origin)/youtubei/v1/\(endpoint)?prettyPrint=false") else {
            throw NXError.network(TR("عنوان غير صالح"))
        }
        var clientContext: [String: Any] = [
            "clientName": client.name,
            "clientVersion": client.version,
            "hl": YTCtx.hl,
            "gl": YTCtx.gl
        ]
        for (k, v) in client.extra { clientContext[k] = v }
        if let v = visitor, !v.isEmpty { clientContext["visitorData"] = v }

        let payload: [String: Any] = ["context": ["client": clientContext]].merging(body) { _, new in new }
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
            throw NXError.network(TR("مش قادر أجهّز الطلب"))
        }
        var headers: [String: String] = [
            "Content-Type": "application/json",
            "User-Agent": client.userAgent,
            "X-YouTube-Client-Name": client.headerID,
            "X-YouTube-Client-Version": client.version,
            "Origin": origin
        ]
        if let v = visitor, !v.isEmpty { headers["X-Goog-Visitor-Id"] = v }

        let raw = try await HTTP.data(url: url, method: "POST", body: data, headers: headers)
        guard let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else {
            throw NXError.network(TR("رد غير متوقع من يوتيوب"))
        }
        let node = JT(object)
        if let message = node["error"]["message"].string {
            throw NXError.network(message)
        }
        if let status = node["playabilityStatus"]["status"].string, status != "OK", status != "LIVE_STREAM_OFFLINE" {
            if status == "AGE_VERIFY_REQUIRED" { AdultFilter.block(body["videoId"] as? String) }
            let reason = node["playabilityStatus"]["reason"].string
            throw NXError.network(reason ?? TR("الفيديو ده مش متاح"))
        }
        return node
    }

    /// The guest id YouTube hands every visitor; some answers (the home feed) need one.
    static func visitor() async -> String? {
        if let c = cachedGuest(), !c.isEmpty { return c }
        guard let r = try? await post("visitor_id", client: .vr, body: [:]) else { return nil }
        let value = r["responseContext"]["visitorData"].string
        if let v = value, !v.isEmpty {
            storeGuest(v)
            return v
        }
        return nil
    }

    // MARK: home

    static func home() async throws -> (items: [PipedVideoItem], next: String?) {
        let guest = await visitor()
        let r = try await post("browse", client: .vr, body: ["browseId": "FEwhat_to_watch"], visitor: guest)
        var items = collectVideos(r["contents"])
        var token = continuation(r)
        if items.isEmpty {
            // Without a visitor id the feed comes back empty; retry once with the web client.
            let w = try await post("browse", client: .web, body: ["browseId": "FEwhat_to_watch"], visitor: guest)
            items = collectVideos(w["contents"])
            token = continuation(w)
        }
        return (dedupe(items), token)
    }

    /// The next page of the home feed.
    static func homeMore(_ token: String) async throws -> (items: [PipedVideoItem], next: String?) {
        let r = try await post("browse", client: .vr, body: ["continuation": token], visitor: await visitor())
        return (collectVideos(r["onResponseReceivedActions"]), continuation(r))
    }

    // MARK: search

    static func search(_ query: String, filter: SearchFilter = SearchFilter()) async throws -> (items: [PipedVideoItem], next: String?) {
        var body: [String: Any] = ["query": query]
        if let params = filter.params { body["params"] = params }
        let r = try await post("search", client: .web, body: body, visitor: await visitor())
        return (collectVideos(r["contents"]), searchContinuation(r))
    }

    static func searchMore(_ token: String) async throws -> (items: [PipedVideoItem], next: String?) {
        let r = try await post("search", client: .web, body: ["continuation": token], visitor: await visitor())
        var items = collectVideos(r["onResponseReceivedCommands"])
        if items.isEmpty { items = collectVideos(r["contents"]) }
        return (items, searchContinuation(r) ?? continuation(r))
    }

    /// The "more results" token belongs to the section that holds the videos.
    static func searchContinuation(_ r: JT) -> String? {
        let sections = r["contents"]["twoColumnSearchResultsRenderer"]["primaryContents"]["sectionListRenderer"]["contents"].array
        for section in sections {
            let items = section["itemSectionRenderer"]["contents"].array
            let hasVideos = items.contains { $0.object["videoRenderer"] != nil || $0.object["lockupViewModel"] != nil }
            guard hasVideos else { continue }
            for item in items {
                if let t = item["continuationItemRenderer"]["continuationCommand"]["token"].string { return t }
            }
        }
        return nil
    }

    static func suggestions(_ query: String) async -> [String] {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let hl = YTCtx.hl
        guard let url = URL(string: "https://suggestqueries.google.com/complete/search?client=firefox&ds=yt&hl=\(hl)&q=\(q)") else { return [] }
        guard let data = try? await HTTP.data(url: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
              root.count > 1,
              let list = root[1] as? [String] else { return [] }
        return list
    }

    // MARK: watch

    struct Watch {
        var info: PipedStreamInfo
        var commentsToken: String?
    }

    static func watch(_ videoID: String) async throws -> Watch {
        let guest = await visitor()
        async let playerTask = post("player", client: .ios,
                                    body: ["videoId": videoID, "contentCheckOk": true, "racyCheckOk": true])
        async let nextTask = post("next", client: .web, body: ["videoId": videoID], visitor: guest)

        let player = try await playerTask
        let next = (try? await nextTask) ?? .none

        var info = PipedStreamInfo()
        let details = player["videoDetails"]
        info.title = details["title"].string
        info.duration = details["lengthSeconds"].int
        info.views = details["viewCount"].int
        info.uploader = details["author"].string
        info.description = details["shortDescription"].string
        if let channelID = details["channelId"].string { info.uploaderUrl = "/channel/\(channelID)" }
        if let last = details["thumbnail"]["thumbnails"].array.last?["url"].string {
            info.thumbnailUrl = last.fixedURL
        }

        // streams
        let streaming = player["streamingData"]
        info.hls = streaming["hlsManifestUrl"].string
        info.dash = streaming["dashManifestUrl"].string
        info.livestream = details["isLiveContent"].bool
        info.videoStreams = formats(streaming["formats"], videoOnly: false) + formats(streaming["adaptiveFormats"], videoOnly: true)
        info.audioStreams = audioFormats(streaming["adaptiveFormats"])
        info.subtitles = subtitles(player)

        // watch page metadata
        let primary = next.find("videoPrimaryInfoRenderer") ?? .none
        let secondary = next.find("videoSecondaryInfoRenderer") ?? .none
        if info.title == nil { info.title = primary["title"].text }
        if let date = primary["dateText"].text { info.uploadDate = date }
        if let views = primary["viewCount"]["videoViewCountRenderer"]["viewCount"].string {
            info.views = CountParser.count(views) ?? info.views
        }
        info.likes = likeCount(primary["videoActions"])

        let owner = secondary["owner"]["videoOwnerRenderer"]
        if info.uploader == nil { info.uploader = owner["title"].text }
        if let subs = owner["subscriberCountText"].text { info.uploaderSubscriberCount = CountParser.count(subs) }
        if let avatar = owner["thumbnail"].thumbURL { info.uploaderAvatar = avatar }
        if let cid = owner["navigationEndpoint"]["browseEndpoint"]["browseId"].string { info.uploaderUrl = "/channel/\(cid)" }
        if let desc = secondary["attributedDescription"]["content"].string, !desc.isEmpty { info.description = desc }

        let related = collectVideos(next["contents"]).filter { $0.videoID != videoID }
        info.relatedStreams = dedupe(related)

        let token = commentsToken(next)
        if let t = token { storeToken(videoID, t) }
        return Watch(info: info, commentsToken: token)
    }

    static func comments(videoID: String, token explicit: String? = nil) async -> (items: [PipedComment], next: String?) {
        var token = explicit
        if token == nil { token = cachedToken(videoID) }
        if token == nil, let watch = try? await watch(videoID) { token = watch.commentsToken }
        guard let t = token else { return ([], nil) }
        guard let r = try? await post("next", client: .web, body: ["continuation": t]) else { return ([], nil) }

        var payloads: [String: JT] = [:]
        var toolbars: [String: JT] = [:]
        for m in r["frameworkUpdates"]["entityBatchUpdate"]["mutations"].array {
            let key = m["entityKey"].string ?? ""
            let payload = m["payload"]
            if payload["commentEntityPayload"].exists { payloads[key] = payload["commentEntityPayload"] }
            if payload["engagementToolbarStateEntityPayload"].exists { toolbars[key] = payload["engagementToolbarStateEntityPayload"] }
        }

        var out: [PipedComment] = []
        for vm in r.findAll("commentViewModel") {
            let key = vm["commentKey"].string ?? ""
            guard let p = payloads[key] else { continue }
            var c = PipedComment()
            c.commentId = p["properties"]["commentId"].string ?? key
            c.commentText = p["properties"]["content"]["content"].string
            c.commentedTime = p["properties"]["publishedTime"].string
            c.author = p["author"]["displayName"].string
            c.thumbnail = p["author"]["avatarThumbnailUrl"].string
            c.verified = p["author"]["isVerified"].bool
            c.channelOwner = p["author"]["isCreator"].bool
            let toolbar = p["toolbar"]
            let state = toolbars[vm["toolbarStateKey"].string ?? ""]
            if state?["likeState"].string == "TOOLBAR_LIKE_STATE_LIKED" {
                c.likeCount = CountParser.count(toolbar["likeCountLiked"].string ?? "")
            } else {
                c.likeCount = CountParser.count(toolbar["likeCountNotliked"].string ?? "")
            }
            c.replyCount = toolbar["replyCount"].int
            c.pinned = p["properties"]["pinnedText"].exists
            out.append(c)
        }
        return (out, continuation(r))
    }

    // MARK: channel

    static func channel(_ channelID: String) async throws -> PipedChannel {
        let r = try await post("browse", client: .web, body: ["browseId": channelID], visitor: await visitor())
        var c = PipedChannel()
        c.id = channelID
        let meta = r["metadata"]["channelMetadataRenderer"]
        c.name = meta["title"].string
        c.description = meta["description"].string
        if let avatar = meta["avatar"]["thumbnails"].array.last?["url"].string { c.avatarUrl = avatar.fixedURL }
        if let banner = meta["banner"]["thumbnails"].array.last?["url"].string { c.bannerUrl = banner.fixedURL }

        if let header = r.find("pageHeaderViewModel") {
            if c.name == nil { c.name = header["title"]["dynamicTextViewModel"]["text"]["content"].string }
            if let subs = header.firstText(where: { $0.contains("مشترك") || $0.lowercased().contains("subscriber") }) {
                c.subscriberCount = CountParser.count(subs)
            }
            if let banner = header["image"]["banner"]["imageBannerViewModel"]["image"]["sources"].array.last?["url"].string {
                c.bannerUrl = banner.fixedURL
            }
            if let avatar = header["image"]["avatar"]["avatarViewModel"]["image"]["sources"].array.last?["url"].string {
                c.avatarUrl = avatar.fixedURL
            }
        }

        let videos = collectVideos(r["contents"]).filter { $0.videoID != nil }
        c.relatedStreams = dedupe(videos)
        return c
    }

    static func channelMore(_ channelID: String, token: String) async throws -> (items: [PipedVideoItem], next: String?) {
        let r = try await post("browse", client: .web, body: ["browseId": channelID, "continuation": token], visitor: await visitor())
        return (collectVideos(r["onResponseReceivedActions"]), continuation(r))
    }

    /// A single file with sound, for the rare case the adaptive manifest is refused.
    static func muxedURL(_ videoID: String) async -> URL? {
        guard let r = try? await post("player", client: .vr,
                                      body: ["videoId": videoID, "contentCheckOk": true, "racyCheckOk": true]) else { return nil }
        for f in r["streamingData"]["formats"].array {
            if let url = f["url"].string, let u = URL(string: url) { return u }
        }
        if let hls = r["streamingData"]["hlsManifestUrl"].string, let u = URL(string: hls) { return u }
        return nil
    }

    // MARK: renderers -> items

    static func collectVideos(_ node: JT) -> [PipedVideoItem] {
        var out: [PipedVideoItem] = []
        func walk(_ n: JT) {
            let dict = n.object
            if let v = dict["videoRenderer"] { if let item = video(JT(v)) { out.append(item) } }
            if let v = dict["compactVideoRenderer"] { if let item = video(JT(v)) { out.append(item) } }
            if let v = dict["gridVideoRenderer"] { if let item = video(JT(v)) { out.append(item) } }
            if let v = dict["lockupViewModel"] { if let item = lockup(JT(v)) { out.append(item) } }
            if let v = dict["playlistVideoRenderer"] { if let item = video(JT(v)) { out.append(item) } }
            if let v = dict["channelRenderer"] { if let item = channelItem(JT(v)) { out.append(item) } }
            for (_, value) in dict { if value is [String: Any] || value is [Any] { walk(JT(value)) } }
            for item in n.array { walk(item) }
        }
        walk(node)
        return out.filter { item in
            if item.isChannel { return true }
            if item.adult == true { return false }
            return !AdultFilter.isBlocked(item.videoID)
        }
    }

    static func video(_ r: JT) -> PipedVideoItem? {
        guard let id = r["videoId"].string else { return nil }
        var item = PipedVideoItem()
        item.url = "/watch?v=\(id)"
        item.type = "stream"
        item.title = r["title"].text
        item.thumbnail = r["thumbnail"].thumbURL
        if let d = r["lengthText"].text {
            item.duration = CountParser.duration(d)
        }
        let views = r["viewCountText"].text ?? r["shortViewCountText"].text
        if let v = views { item.views = CountParser.count(v) }
        item.uploadedDate = r["publishedTimeText"].text
        let owner = r["ownerText"]["runs"].array.first ?? r["shortBylineText"]["runs"].array.first ?? .none
        item.uploaderName = owner["text"].string ?? r["longBylineText"].text
        if let cid = owner["navigationEndpoint"]["browseEndpoint"]["browseId"].string {
            item.uploaderUrl = "/channel/\(cid)"
        }
        if let avatar = r["channelThumbnailSupportedRenderers"]["channelThumbnailWithLinkRenderer"]["thumbnail"].thumbURL {
            item.uploaderAvatar = avatar
        }
        // the home feed sends the channel picture here instead
        if item.uploaderAvatar == nil, let avatar = r["channelThumbnail"].thumbURL {
            item.uploaderAvatar = avatar
        }
        if AdultFilter.flagged(r) { item.adult = true }
        let badges = r["badges"].array
        if !badges.isEmpty {
            item.isLive = badges.contains { ($0["metadataBadgeRenderer"]["style"].string ?? "").contains("LIVE") }
        }
        return item
    }

    static func lockup(_ r: JT) -> PipedVideoItem? {
        guard let id = r["contentId"].string else { return nil }
        let type = r["contentType"].string ?? ""
        guard type.contains("VIDEO") || type.isEmpty else { return nil }
        var item = PipedVideoItem()
        item.url = "/watch?v=\(id)"
        item.type = "stream"
        let meta = r["metadata"]["lockupMetadataViewModel"]
        item.title = meta["title"]["content"].string
        item.thumbnail = r["contentImage"]["thumbnailViewModel"]["image"].thumbURL

        // duration badge
        for overlay in r["contentImage"]["thumbnailViewModel"]["overlays"].array {
            for badge in overlay["thumbnailBottomOverlayViewModel"]["badges"].array {
                if let t = badge["thumbnailBadgeViewModel"]["text"].string, t.contains(":") {
                    item.duration = CountParser.duration(t)
                }
            }
        }
        // rows: channel · views · age
        let rows = meta["metadata"]["contentMetadataViewModel"]["metadataRows"].array
        for row in rows {
            for part in row["metadataParts"].array {
                let text = part["text"]["content"].string ?? ""
                let a11y = part["accessibilityLabel"].string ?? ""
                if a11y.contains("مشاهدة") || a11y.lowercased().contains("view") {
                    item.views = CountParser.count(a11y)
                } else if item.views == nil, CountParser.count(text) ?? 0 >= 1000 {
                    item.views = CountParser.count(text)
                } else if item.uploaderName == nil, !text.isEmpty, CountParser.int(text) == nil {
                    item.uploaderName = text
                } else if item.uploadedDate == nil, text.contains("قبل") || text.lowercased().contains("ago") {
                    item.uploadedDate = text
                }
            }
        }
        if item.uploaderName == nil {
            item.uploaderName = meta["metadata"]["contentMetadataViewModel"]["metadataRows"].array
                .first?["metadataParts"].array.first?["text"]["content"].string
        }
        item.uploaderAvatar = meta["image"]["decoratedAvatarViewModel"]["avatar"]["avatarViewModel"]["image"]
            .array.first?["url"].string?.fixedURL
        if let cid = meta["image"]["decoratedAvatarViewModel"]["rendererContext"]["commandContext"]["onTap"]["innertubeCommand"]["browseEndpoint"]["browseId"].string {
            item.uploaderUrl = "/channel/\(cid)"
        }
        if AdultFilter.flagged(r) { item.adult = true }
        if let avatar = meta["image"]["decoratedAvatarViewModel"]["avatar"]["avatarViewModel"]["image"]["sources"].array.first?["url"].string {
            item.uploaderAvatar = avatar.fixedURL
        }
        if item.uploaderAvatar == nil {
            item.uploaderAvatar = meta.findAll("avatarViewModel").first?["image"]["sources"].array.first?["url"].string?.fixedURL
        }
        return item
    }

    static func channelItem(_ r: JT) -> PipedVideoItem? {
        guard let id = r["channelId"].string else { return nil }
        var item = PipedVideoItem()
        item.type = "channel"
        item.url = "/channel/\(id)"
        item.name = r["title"].text
        item.thumbnail = r["thumbnail"].thumbURL
        item.description = r["descriptionSnippet"].text
        if let subs = r["videoCountText"].text ?? r["subscriberCountText"].text {
            item.subscribers = CountParser.count(subs)
        }
        item.verified = !r["ownerBadges"].array.isEmpty
        return item
    }

    static func formats(_ node: JT, videoOnly: Bool) -> [PipedStream] {
        node.array.compactMap { f -> PipedStream? in
            guard let url = f["url"].string else { return nil }
            let mime = f["mimeType"].string ?? ""
            guard mime.hasPrefix("video/") else { return nil }
            var s = PipedStream()
            s.url = url
            s.itag = f["itag"].int
            s.quality = f["qualityLabel"].string ?? f["quality"].string
            s.mimeType = mime
            s.videoOnly = videoOnly && !mime.contains("mp4a")
            s.muxed = !(s.videoOnly ?? false)
            s.bitrate = f["bitrate"].int ?? f["averageBitrate"].int
            s.contentLength = f["contentLength"].int
            return s
        }
    }

    static func audioFormats(_ node: JT) -> [PipedStream] {
        node.array.compactMap { f -> PipedStream? in
            let mime = f["mimeType"].string ?? ""
            guard mime.hasPrefix("audio/"), let url = f["url"].string else { return nil }
            var s = PipedStream()
            s.url = url
            s.itag = f["itag"].int
            s.quality = f["audioQuality"].string
            s.mimeType = mime
            s.bitrate = f["bitrate"].int
            return s
        }
    }

    static func subtitles(_ player: JT) -> [PipedSubtitle] {
        player["captions"]["playerCaptionsTracklistRenderer"]["captionTracks"].array.compactMap { t in
            guard let url = t["baseUrl"].string else { return nil }
            var s = PipedSubtitle()
            s.url = url
            s.name = t["name"].text
            s.code = t["languageCode"].string
            s.mimeType = "text/vtt"
            s.autoGenerated = (t["kind"].string ?? "") == "asr"
            return s
        }
    }

    static func likeCount(_ node: JT) -> Int? {
        // The like button's accessibility label carries the exact number.
        var best: Int?
        for text in node.findAll("accessibilityText").compactMap({ $0.string }) {
            if let n = CountParser.count(text), n > 0 { best = max(best ?? 0, n) }
        }
        return best
    }

    static func continuation(_ node: JT) -> String? {
        if let t = node.find("continuationCommand")?["token"].string { return t }
        if let t = node.find("nextContinuationData")?["continuation"].string { return t }
        return nil
    }

    static func commentsToken(_ node: JT) -> String? {
        for section in node.findAll("itemSectionRenderer") {
            if section["sectionIdentifier"].string == "comment-item-section" {
                if let t = section.find("continuationCommand")?["token"].string { return t }
            }
        }
        return nil
    }

    static func dedupe(_ items: [PipedVideoItem]) -> [PipedVideoItem] {
        var seen = Set<String>()
        var out: [PipedVideoItem] = []
        for item in items {
            let key = item.id
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(item)
        }
        return out
    }
}
