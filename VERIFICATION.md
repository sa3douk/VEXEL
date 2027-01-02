# What was actually run (evidence)

No macOS / Xcode / iOS simulator exists in this build environment, so the port was verified in
layers. Everything below was executed here; the commands are reproducible.

## 0. Where this is verified now

The app builds and screenshots on GitHub's macOS runners (`.github/workflows/ios-ipa.yml`, two jobs). Before
either build, four checks run and fail the job on a violation:

```
swiftc -O -o /tmp/vexel-unit-tests VEXEL/Core/Settings.swift VEXEL/Core/FileNaming.swift \
        VEXEL/Core/MediaURLPolicy.swift Tests/main.swift && /tmp/vexel-unit-tests     # 50 tests
swiftc -O -o /tmp/vexel-hostile   VEXEL/Core/Settings.swift VEXEL/Core/FileNaming.swift \
        VEXEL/Core/MediaURLPolicy.swift Tests/Hostile/main.swift && /tmp/vexel-hostile # 33 hostile cases
python3 .github/scripts/test-check-duplicate-keys.py && python3 .github/scripts/check-duplicate-keys.py VEXEL
python3 .github/scripts/audit-invariants.py
```

## 1. Swift syntax — 27 files
```
swiftc -parse VEXEL/**/*.swift          # swift-5.10.1 toolchain
→ ALL FILES PARSE CLEAN
```

## 2. Type check — data layer (Models + Demo + Net, Foundation only)
```
swiftc -typecheck Models.swift Demo.swift Net.swift      # with a Linux-only URLSession shim
→ no errors
```
This caught a real bug earlier: a double-optional binding in the Invidious fallback (fixed).

## 3. Decoding test against real API payloads
Captured live JSON decoded with the app's own models:
```
trending            OK  15 items
search              OK  20 items
channel search      OK  20 items, isChannel=true, name="PHYSICS +"
channel (piped)     OK  header only, relatedStreams=0   ← why the Invidious fallback exists
channel videos      OK  60 items (Invidious)
comments            OK  count=2464525, loaded=20
playlist            OK  182 videos (Invidious)
streamInfo          OK  muxed=3, every stream has an http url
suggestions         OK  14 items
```

## 4. Playback path — live byte check
```
GET <piped-proxy>/videoplayback?...&itag=18   Range: bytes=0-2000
→ HTTP 206, content-type: video/mp4, accept-ranges: bytes
→ first bytes: 00 00 00 18 66 74 79 70 6d 70 34 32   ("ftypmp42")
```
That is the file AVPlayer receives: a plain MP4 with no ad layer in the request path.

## 5. Design port — what was checked mechanically
- All 39 icons: the prototype's SVG path data was converted to SwiftUI `Path` (arcs → cubics),
  then every icon was flattened and rendered to an image sheet and inspected by eye.
- Tokens: colours, radii, type sizes, spacing and glass recipes are copied from DESIGN-TOKENS.md
  and the prototype's styles.css (values noted in the code next to each constant).
- Fonts: the bundled woff2 files were converted to TTF (fontTools + brotli), the Latin subset was
  renamed to its own family so both can register, and the Arabic subset was checked for glyph
  coverage (it has no Latin glyphs, which is why two families exist).

## 6. Not verified here — and how it gets verified
- `xcodebuild` compile of the SwiftUI layer: needs macOS. The `screenshots` job in
  `.github/workflows/ios-ipa.yml` builds for the simulator, installs the app and captures all
  8 screens with `xcrun simctl` (`-nxDemo -nxScreen …`), uploading them as artifacts.
  That is the honest visual check, and it runs on the first CI run.
- On-device extraction (`InnerTube` tier) and stream extraction for arbitrary video IDs: from this
  datacenter IP YouTube answers "Video unavailable" and the instances return 500 — the known
  cloud-IP block. A phone on a mobile IP is the real test.
