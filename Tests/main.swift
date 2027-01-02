import Foundation

// Foundation-only tests. Compiled with the two files under test and run in CI
// before the app is built, so a failure here stops the build.

var failures = 0
func check(_ ok: Bool, _ name: String, _ detail: String = "") {
    if ok {
        print("ok   \(name)")
    } else {
        print("FAIL \(name)\(detail.isEmpty ? "" : " — \(detail)")")
        failures += 1
    }
}

// MARK: settings migration

let decoder = JSONDecoder()
let encoder = JSONEncoder()

// a snapshot written before backgroundAudio existed
let old = #"{"region":"SA","autoplay":false,"cleanFeed":true}"#.data(using: .utf8)!
if let s = try? decoder.decode(NXSettings.self, from: old) {
    check(s.backgroundAudio == false, "old snapshot decodes with backgroundAudio off")
    check(s.region == "SA", "old snapshot keeps region")
    check(s.autoplay == false, "old snapshot keeps autoplay")
    check(s.cleanFeed == true, "old snapshot keeps cleanFeed")
} else {
    check(false, "old snapshot decodes at all")
}

// a snapshot with a key this build no longer knows about
let future = #"{"region":"EG","autoplay":true,"cleanFeed":true,"backgroundAudio":true,"somethingNew":7}"#.data(using: .utf8)!
if let s = try? decoder.decode(NXSettings.self, from: future) {
    check(s.backgroundAudio == true, "unknown keys are ignored, known keys kept")
} else {
    check(false, "snapshot with an unknown key decodes")
}

// an empty object is every default
let empty = "{}".data(using: .utf8)!
if let s = try? decoder.decode(NXSettings.self, from: empty) {
    check(s == NXSettings(), "empty object decodes to defaults")
} else {
    check(false, "empty object decodes")
}

// round trip
let original = NXSettings(region: "AE", autoplay: false, cleanFeed: false, backgroundAudio: true)
if let data = try? encoder.encode(original), let back = try? decoder.decode(NXSettings.self, from: data) {
    check(back == original, "settings survive a round trip")
} else {
    check(false, "settings round trip")
}

// MARK: file naming

check(FileNaming.safe("dQw4w9WgXcQ") == "dQw4w9WgXcQ", "a normal video id is unchanged")
check(!FileNaming.safe("../../etc/passwd").contains("/"), "traversal cannot keep a slash")
check(!FileNaming.safe("..%2F..%2Fsecret").contains("%"), "percent-encoding is stripped")
check(!FileNaming.safe("a\\b").contains("\\"), "backslash is stripped")
check(!FileNaming.safe("..").isEmpty, "a dots-only id does not become empty")
check(FileNaming.safe("...") != "..", "dots do not survive as a parent directory")
check(FileNaming.safe("").count == 36, "an empty id falls back to a UUID")
check(FileNaming.safe("فيديو").count > 0, "unicode letters are kept, not dropped to nothing")
check(FileNaming.safe(String(repeating: "a", count: 500)).count == FileNaming.maxLength, "a long id is capped")
check(!FileNaming.safe("a\u{0}b").contains("\u{0}"), "a null byte cannot pass through")
check(FileNaming.safe("a/b") == FileNaming.safe("ab"), "collapsing ids are visible to the caller")
let unique = FileNaming.safeUnique("a/b", taken: { $0 == FileNaming.safe("a/b") })
check(unique != FileNaming.safe("a/b"), "safeUnique avoids an existing name")

// MARK: URL encoding

check(URLSafe.query("physics") == "physics", "a plain query is unchanged")
check(!URLSafe.query("a&filter=channels").contains("&"), "a query cannot add a parameter")
check(!URLSafe.query("a=b").contains("="), "a query cannot add a value")
check(URLSafe.query("فيزياء").hasPrefix("%"), "non-ascii is percent-encoded")
check(URLSafe.pathID("../../etc/passwd") == "etcpasswd", "a path id keeps no separators")
check(URLSafe.pathID("dQw4w9WgXcQ") == "dQw4w9WgXcQ", "a normal id passes through")
check(URLSafe.pathID("a/b") == "ab", "a slash cannot split the path")

// MARK: media URL policy

func allow(_ u: String, _ p: MediaHost) -> Bool {
    if case .success = MediaURLPolicy.validate(u, provider: p) { return true }
    return false
}

check(allow("https://rr3---sn-abc.googlevideo.com/videoplayback?itag=18", .youtube), "a real googlevideo URL passes")
check(allow("https://i.ytimg.com/vi/x/hq.jpg", .youtube), "a thumbnail host passes")
check(!allow("http://rr3.googlevideo.com/x", .youtube), "plain http is refused")
check(!allow("https://evil-googlevideo.com/x", .youtube), "a suffix impostor is refused")
check(!allow("https://googlevideo.com.example.net/x", .youtube), "an embedded name is refused")
check(!allow("https://googlevideo.com@evil.example/x", .youtube), "userinfo cannot fake the host")
check(!allow("https://127.0.0.1/x", .youtube), "loopback is refused")
check(!allow("https://[::1]/x", .youtube), "ipv6 loopback is refused")
check(!allow("https://10.0.0.5/x", .youtube), "a private range is refused")
check(!allow("https://192.168.1.4/x", .youtube), "a home network address is refused")
check(!allow("https://169.254.1.1/x", .youtube), "link-local is refused")
check(!allow("https://localhost/x", .youtube), "localhost is refused")
check(!allow("https://rr1.googlevideo.com/v#../../x", .youtube), "a fragment is refused")
check(!allow("https://rr3.googlevideo.com:8443/x", .youtube), "an unexpected port is refused")
check(allow("https://rr3.googlevideo.com:443/x", .youtube), "the https port is allowed")
check(!allow("not a url", .youtube), "a malformed string is refused")
check(!allow("ftp://rr3.googlevideo.com/x", .youtube), "a non-https scheme is refused")
check(!allow("https://pipedapi.kavin.rocks/streams/x", .youtube), "a provider cannot borrow another's hosts")
check(allow("https://pipedapi.kavin.rocks/streams/x", .piped), "the piped host passes for piped")
check(allow("https://inv. materialio.us/x".replacingOccurrences(of: " ", with: ""), .invidious), "the invidious host passes")
check(MediaURLPolicy.validateRedirect(URL(string: "https://evil.example/x")!, provider: .youtube) == false,
      "a redirect off the allowlist is refused")
check(MediaURLPolicy.validateRedirect(URL(string: "https://rr1.googlevideo.com/x")!, provider: .youtube),
      "a redirect inside the allowlist is allowed")
check(!MediaURLPolicy.isPrivateDestination("example.com"), "a public name is not private")
check(MediaURLPolicy.isPrivateDestination("192.168.0.1"), "a private address is detected")

print("")
if failures > 0 {
    print("\(failures) test(s) failed")
    exit(1)
}
print("all unit tests passed")
