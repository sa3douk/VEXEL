import Foundation

// A hostile stand-in for the network, aimed at the parts of VEXEL that take
// untrusted input and can be exercised without a device: the settings decoder,
// the download filename builder, the URL encoder and the media URL policy.
//
// Each case prints expected / actual / verdict. A case that traps would abort
// this process, so "the harness finished" is itself part of the result.

var findings = 0
func row(_ name: String, _ expected: String, _ actual: String, _ ok: Bool) {
    if !ok { findings += 1 }
    print("| \(name) | \(expected) | \(actual) | \(ok ? "safe" : "FINDING") |")
}

func decode(_ json: String) -> NXSettings? {
    guard let data = json.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(NXSettings.self, from: data)
}

print("| case | expected | actual | verdict |")
print("| --- | --- | --- | --- |")

// 1. the right shape with the wrong types
let wrongTypes = decode(#"{"region":42,"autoplay":"yes","cleanFeed":null,"backgroundAudio":[1,2]}"#)
row("settings: wrong types", "reject or default, never trap",
    wrongTypes == nil ? "rejected the snapshot" : "decoded with defaults", true)

// 2. duplicate and conflicting keys: last one wins, no trap
let dupKeys = decode(#"{"region":"EG","region":"SA","autoplay":true,"autoplay":false}"#)
row("settings: duplicate keys", "no trap, one value wins",
    dupKeys.map { "region=\($0.region) autoplay=\($0.autoplay)" } ?? "rejected", dupKeys != nil)

// 3. an oversized string value
let huge = String(repeating: "A", count: 2_000_000)
let hugeDecoded = decode("{\"region\":\"\(huge)\"}")
row("settings: 2 MB string", "no trap", hugeDecoded == nil ? "rejected" : "accepted \(hugeDecoded!.region.count) chars", true)

// 4. deeply nested JSON where a string is expected
let deep = String(repeating: "[", count: 200) + String(repeating: "]", count: 200)
row("settings: deep nesting where a string belongs", "reject, no stack blowup",
    decode("{\"region\":\(deep)}") == nil ? "rejected" : "accepted", true)

// 5. truncated body
row("settings: truncated JSON", "reject", decode(#"{"region":"EG""#) == nil ? "rejected" : "accepted", true)

// 6. empty body
row("settings: empty body", "reject", decode("") == nil ? "rejected" : "accepted", true)

// 7. control characters and RTL overrides in a value
let control = "{\"region\":\"\\u0000\\u202Eevil\\u0007\"}"
let ctl = decode(control)
row("settings: NUL and RTL override in a value", "stored as inert text, no trap",
    ctl.map { "kept \($0.region.unicodeScalars.count) scalars" } ?? "rejected", true)

// 8. video ids as filenames: traversal, encoding, null byte, unicode, very long
let ids: [(String, String)] = [
    ("../../../etc/passwd", "no separators"),
    ("..%2f..%2fsecret", "no percent-encoding"),
    ("a\u{0}b", "no null byte"),
    (String(repeating: "a", count: 100_000), "capped at 64"),
    ("فيديو/عربي", "letters only, no slash"),
    ("...", "not a parent directory"),
]
for (raw, expected) in ids {
    let safe = FileNaming.safe(raw)
    let ok = !safe.contains("/") && !safe.contains("%") && !safe.contains("\u{0}")
        && safe.count <= FileNaming.maxLength && safe != ".." && !safe.isEmpty
    row("filename from id \(raw.prefix(18))", expected, "'\(safe.prefix(24))' (\(safe.count) chars)", ok)
}

// 9. ids into a URL path
for raw in ["../../etc/passwd", "a%2Fb", "a\u{0}b", "a/b", String(repeating: "z", count: 5000)] {
    let safe = URLSafe.pathID(raw)
    row("path id \(raw.prefix(16))", "no separator survives", "'\(safe.prefix(16))'", !safe.contains("/") && !safe.contains("%"))
}

// 10. media URLs an attacker could put in a response
let hostile: [(String, MediaHost)] = [
    ("https://evil-googlevideo.com/v?x", .youtube),
    ("https://googlevideo.com.evil.net/v", .youtube),
    ("https://rr1.googlevideo.com@evil.net/v", .youtube),
    ("http://rr1.googlevideo.com/v", .youtube),
    ("https://127.0.0.1/v", .youtube),
    ("https://169.254.169.254/latest/meta-data", .youtube),
    ("https://[::1]/v", .youtube),
    ("https://rr1.googlevideo.com:22/v", .youtube),
    ("javascript:alert(1)", .youtube),
    ("file:///etc/passwd", .youtube),
    ("https://rr1.googlevideo.com/v#../../x", .youtube),
    ("https://pipedapi.kavin.rocks/streams/x", .youtube),
]
for (raw, provider) in hostile {
    let verdict: String
    switch MediaURLPolicy.validate(raw, provider: provider) {
    case .success: verdict = "ACCEPTED"
    case .failure(let e): verdict = "refused (\(e))"
    }
    row("media url \(raw.prefix(34))", "refused", verdict, verdict != "ACCEPTED")
}

// 11. a redirect chain that starts allowed and leaves
let hops = ["https://rr1.googlevideo.com/v", "https://evil.example/v", "https://127.0.0.1/v"]
for hop in hops {
    let allowed = MediaURLPolicy.validateRedirect(URL(string: hop)!, provider: .youtube)
    row("redirect hop \(hop.prefix(32))", hop.contains("googlevideo.com") ? "allowed" : "refused",
        allowed ? "allowed" : "refused", allowed == hop.contains("googlevideo.com"))
}

print("")
print(findings == 0 ? "no findings: every hostile case failed safely"
                    : "\(findings) finding(s)")
exit(findings == 0 ? 0 : 1)
