import Foundation

/// The user's preferences, stored inside the library snapshot.
///
/// Every field is decoded leniently: a snapshot written by an older build has no
/// key for a setting added later, and a strict decode would throw, which used to
/// mean the whole library (subscriptions, history, saved, playlists) was dropped
/// on the next launch. Missing keys take their default.
struct NXSettings: Codable, Equatable {
    var region: String = "EG"
    var autoplay: Bool = true
    var cleanFeed: Bool = true
    /// keep playing when the app goes to the background; off unless asked for
    var backgroundAudio: Bool = false
    /// ask third-party mirrors when YouTube itself fails; on unless turned off
    var useFallbackProviders: Bool = true

    init() {}

    init(region: String = "EG", autoplay: Bool = true,
         cleanFeed: Bool = true, backgroundAudio: Bool = false,
         useFallbackProviders: Bool = true) {
        self.region = region
        self.autoplay = autoplay
        self.cleanFeed = cleanFeed
        self.backgroundAudio = backgroundAudio
        self.useFallbackProviders = useFallbackProviders
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        region = try c.decodeIfPresent(String.self, forKey: .region) ?? "EG"
        autoplay = try c.decodeIfPresent(Bool.self, forKey: .autoplay) ?? true
        cleanFeed = try c.decodeIfPresent(Bool.self, forKey: .cleanFeed) ?? true
        backgroundAudio = try c.decodeIfPresent(Bool.self, forKey: .backgroundAudio) ?? false
        useFallbackProviders = try c.decodeIfPresent(Bool.self, forKey: .useFallbackProviders) ?? true
    }
}
