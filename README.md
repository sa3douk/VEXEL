# VEXEL

VEXEL is an ad-free YouTube client for iPhone, written in SwiftUI. It talks to YouTube's own InnerTube API directly, so it plays normal YouTube videos, search, channels and playlists without ads and without an account.

- **Display name:** VEXEL
- **Bundle id:** `com.sa3douk.vexel`
- **Repository name:** VEXEL (historical, kept as-is)
- **Deployment target:** iOS 16.0
- **Language:** Swift 5, SwiftUI, no third-party dependencies

## Build

1. Open `VEXEL.xcodeproj` in **Xcode 26.3** (iOS 26 SDK). Older Xcodes build too, but the iOS 26 Liquid Glass code paths only light up on the 26 SDK.
2. Select the **VEXEL** scheme and an iPhone simulator.
3. Run. No signing is needed for the simulator; for a device, pick your team in *Signing & Capabilities* and change the bundle id.

Demo mode (bundled sample data, no network) is available for screenshots and UI work:

```
VEXEL -nxDemo -nxLang ar -nxScreen home
```

`-nxLang` accepts `ar en fr de es tr ru id ur fa pt it hi ms`.
`-nxScreen` accepts `home subs search settings settingsaudio library watch:<videoId> channel:<channelId> playlist`.

## How it works

`VEXEL/Core/InnerTube.swift` is the engine. It calls `youtubei/v1` with the client identity YouTube's own apps use:

| Call | Client |
| --- | --- |
| Home feed | `ANDROID_VR` (with `visitorData`) |
| Search, channel, comments, related | `WEB` |
| Player (stream URLs) | `IOS` |

`VEXEL/Core/Net.swift` holds the HTTP layer, a public Piped/Invidious fallback (used only if InnerTube fails), and `StreamResolver`, which picks a playable stream and an HLS master playlist for quality switching.

`VEXEL/Core/LiquidGlass.swift` wraps the iOS 26 glass APIs (`glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`) with fallbacks for iOS 16–25. Glass is used on the dock, the mini player, the floating player controls and the watch-screen buttons only — never on headers, cards or content.

Settings has two switches that change what leaves the device or keeps running in the background:

- **Sound → Keep audio playing** (off by default). Off means playback stops and the audio session is released when
  the app leaves the screen; on means it keeps playing, which is what the app did before this became a choice.
- **Fallback sources** (on by default). Off means the app never contacts a third-party Piped or Invidious mirror,
  even when YouTube itself fails. Those mirrors receive the search words and the video id, which the row says in
  both languages.

Every media URL is checked before it is used: https only, a host on the provider's own allowlist, no port other
than 443, no credentials, no fragment, and loopback, link-local and private addresses refused
(`VEXEL/Core/MediaURLPolicy.swift`).

Everything else is ordinary SwiftUI: `HomeView`, `SearchView`, `WatchView`, `PlayerView`, `ChannelView`, `SubscriptionsView`, `SettingsView`, `PlaylistView`, with `Store.swift` for the on-device library (history, playlists, subscriptions, accent colour, language).

## Downloads

The watch screen's download button lists every height the video really offers (144p → 2160p) with a size estimate. `DownloadManager` (`VEXEL/Core/Downloads.swift`) downloads the muxed file when YouTube offers one; when only separate video and audio streams exist it fetches both and muxes them into one mp4 with `AVMutableComposition`. Transfers show progress, speed and remaining time, can be paused and resumed (`URLSession` resume data), and survive leaving the screen. Finished files live in Application Support and play from the device with no network. The settings screen opens the downloads list, where each item can be played or deleted.

## CI

`.github/workflows/ios-ipa.yml` builds an unsigned `.ipa` and captures simulator screenshots for the requested screens. It runs on `workflow_dispatch` (input `screens`, space separated) and on push. The macOS runners use a lot of the account's build minutes, so dispatch one run per real change.
