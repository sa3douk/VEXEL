import Foundation

/// Names for files written to disk from network data.
///
/// A video id comes from the network, so it is never trusted as a path
/// component: anything that is not a letter, a digit, `_` or `-` is dropped, the
/// result is capped, and an empty result falls back to a UUID. That removes the
/// separators, dots and percent-encodings a traversal would need.
enum FileNaming {
    static let maxLength = 64

    static func safe(_ id: String) -> String {
        let allowed = id.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        let trimmed = String(allowed.prefix(maxLength))
        return trimmed.isEmpty ? UUID().uuidString : trimmed
    }

    /// A name that is safe and still unique when two different ids collapse to
    /// the same characters (for example "a/b" and "ab").
    static func safeUnique(_ id: String, taken: (String) -> Bool) -> String {
        let base = safe(id)
        if !taken(base) { return base }
        var n = 2
        while taken("\(base)-\(n)") { n += 1 }
        return "\(base)-\(n)"
    }
}

/// Percent-encoding for values that go into a URL.
///
/// `urlQueryAllowed` keeps `&`, `=` and `?`, so a search for `a&filter=channels`
/// used to add parameters to the request. Only RFC 3986 unreserved characters
/// survive here.
enum URLSafe {
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func query(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    /// An id that is safe as a single path segment: no separators, no dots.
    static func pathID(_ value: String) -> String {
        value.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}
