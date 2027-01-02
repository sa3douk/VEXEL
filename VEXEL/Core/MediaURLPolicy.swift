import Foundation

/// Where a media URL is allowed to point.
///
/// A stream URL arrives inside a response from YouTube or from a fallback
/// provider, so it is attacker-influenced data. Before anything is downloaded or
/// handed to the player it must be https, must name a host this provider is known
/// to use, must not resolve to a local or private destination, and must not carry
/// a port, a user or a fragment that could change the meaning of the request.
enum MediaHost: String, CaseIterable {
    case youtube
    case piped
    case invidious

    /// Suffixes observed in the responses each provider actually returns.
    var allowedHosts: [String] {
        switch self {
        case .youtube:
            return ["googlevideo.com", "youtube.com", "ytimg.com", "ggpht.com", "googleusercontent.com"]
        case .piped:
            return ["kavin.rocks", "ducks.party", "private.coffee"]
        case .invidious:
            return ["materialio.us", "yewtu.be"]
        }
    }
}

enum MediaURLError: Error, Equatable {
    case malformed
    case notHTTPS
    case hostNotAllowed(String)
    case privateDestination(String)
    case unexpectedPort(Int)
    case credentialsInURL
    case hasFragment
}

enum MediaURLPolicy {
    static let allowedPort = 443

    /// A host matches only on a label boundary: `evil-googlevideo.com` is not
    /// `googlevideo.com`, and `googlevideo.com.example.net` is not either.
    static func hostMatches(_ host: String, allowlist: [String]) -> Bool {
        let h = host.lowercased()
        for allowed in allowlist {
            if h == allowed { return true }
            if h.hasSuffix("." + allowed) { return true }
        }
        return false
    }

    /// Loopback, link-local, private ranges and the unspecified address.
    static func isPrivateDestination(_ host: String) -> Bool {
        let h = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if h == "localhost" || h.hasSuffix(".localhost") || h == "local" { return true }
        if h == "::1" || h == "0.0.0.0" || h == "::" { return true }
        if h.hasPrefix("fe80:") || h.hasPrefix("fc") || h.hasPrefix("fd") { return true }

        let parts = h.split(separator: ".")
        if parts.count == 4, parts.allSatisfy({ UInt8($0) != nil }) {
            let octets = parts.compactMap { UInt8($0) }
            guard octets.count == 4 else { return true }
            if octets[0] == 127 || octets[0] == 10 || octets[0] == 0 { return true }
            if octets[0] == 172, (16...31).contains(octets[1]) { return true }
            if octets[0] == 192, octets[1] == 168 { return true }
            if octets[0] == 169, octets[1] == 254 { return true }
            if octets[0] >= 224 { return true }        // multicast and reserved
        }
        return false
    }

    /// The single gate every media URL passes through.
    static func validate(_ raw: String, provider: MediaHost) -> Result<URL, MediaURLError> {
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              let host = url.host, !host.isEmpty else {
            return .failure(.malformed)
        }
        guard scheme == "https" else { return .failure(.notHTTPS) }
        if url.user != nil || url.password != nil { return .failure(.credentialsInURL) }
        // a media URL never needs a fragment, and a fragment is a place to hide
        // a path that reads like traversal to anything that later re-parses it
        if url.fragment != nil { return .failure(.hasFragment) }
        if let port = url.port, port != allowedPort { return .failure(.unexpectedPort(port)) }
        guard hostMatches(host, allowlist: provider.allowedHosts) else {
            return .failure(.hostNotAllowed(host))
        }
        guard !isPrivateDestination(host) else { return .failure(.privateDestination(host)) }
        return .success(url)
    }

    /// A redirect is validated exactly like a first request, against the same
    /// provider, so a hop cannot leave the allowlist.
    static func validateRedirect(_ url: URL, provider: MediaHost) -> Bool {
        if case .success = validate(url.absoluteString, provider: provider) { return true }
        return false
    }
}
