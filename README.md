 <div align="center">

# VEXEL

**A different way to experience YouTube on iPhone.**

Native · Minimal · Account-free

![iOS](https://img.shields.io/badge/iOS-16%2B-111111?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5-111111?style=flat-square&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-111111?style=flat-square&logo=swift&logoColor=white)
![Status](https://img.shields.io/badge/Status-In%20Development-777777?style=flat-square)

[Features](#features) · [Architecture](#architecture) · [Build](#build-from-source) · [Privacy](#privacy)

</div>

---

## The experience

VEXEL is an independent YouTube client for iPhone, built with **Swift and SwiftUI**.

It brings video discovery, playback, subscriptions, playlists, watch history, and offline downloads into one native experience.

No VEXEL account. No unnecessary dependencies. Your personal library stays on your device.

> VEXEL is an independent project. It is not affiliated with, endorsed by, or sponsored by YouTube or Google.

## Preview

<div align="center">

**العربية**

| Home | Search | Player |
|:---:|:---:|:---:|
| <img src="docs/screenshots/ar/home.png" width="230" alt="Home, Arabic"> | <img src="docs/screenshots/ar/search.png" width="230" alt="Search, Arabic"> | <img src="docs/screenshots/ar/watch.png" width="230" alt="Player, Arabic"> |

| Subscriptions | Downloads | Settings |
|:---:|:---:|:---:|
| <img src="docs/screenshots/ar/subscriptions.png" width="230" alt="Subscriptions, Arabic"> | <img src="docs/screenshots/ar/downloads.png" width="230" alt="Downloads, Arabic"> | <img src="docs/screenshots/ar/settings.png" width="230" alt="Settings, Arabic"> |

**English**

| Home | Search | Player |
|:---:|:---:|:---:|
| <img src="docs/screenshots/en/home.png" width="230" alt="Home, English"> | <img src="docs/screenshots/en/search.png" width="230" alt="Search, English"> | <img src="docs/screenshots/en/watch.png" width="230" alt="Player, English"> |

| Subscriptions | Downloads | Settings |
|:---:|:---:|:---:|
| <img src="docs/screenshots/en/subscriptions.png" width="230" alt="Subscriptions, English"> | <img src="docs/screenshots/en/downloads.png" width="230" alt="Downloads, English"> | <img src="docs/screenshots/en/settings.png" width="230" alt="Settings, English"> |

</div>

*Captured from the current build on the iOS 26 simulator. Arabic first, then English.*

## Features

### Watch

- Native playback with AVPlayer.
- Inline and fullscreen playback.
- Floating mini player.
- Video quality selection.
- HLS stream support.
- Background audio.
- Watch history and playback resume.

### Discover

- Home feed and video recommendations.
- Search with suggestions and history.
- Channel pages and related videos.
- Playlist browsing.
- Comments where supported by the upstream service.

### Your library

- Local subscriptions.
- Combined subscription feed.
- Saved videos.
- Custom playlists.
- Watch history.
- Persistent on-device storage.

### Offline

- Selectable download quality.
- Download progress and speed.
- Pause and resume.
- Separate audio/video stream handling.
- Audio and video merging with AVFoundation.
- Local offline playback.

### Make it yours

- Arabic RTL and English interfaces.
- Additional language options.
- Dark-first design.
- Configurable accent colors.
- Native SwiftUI components.
- iOS 26 Liquid Glass with compatibility fallbacks.

---

## Architecture

VEXEL is organized into a core layer and a SwiftUI presentation layer.

```mermaid
flowchart TD
    A["SwiftUI Interface"] --> B["Core Services"]
    B --> C["InnerTube Engine"]
    B --> D["Network Layer"]
    B --> E["Local Store"]
    B --> F["Download Manager"]
    B --> G["AVPlayer"]
    C --> H["YouTube Services"]
    D --> I["Piped / Invidious"]
    F --> J["Local Media Storage"]
```

<details>
<summary><strong>Project structure</strong></summary>

```text
VEXEL/
├── VEXEL/
│   ├── Core/
│   │   ├── InnerTube.swift
│   │   ├── Net.swift
│   │   ├── Downloads.swift
│   │   ├── Store.swift
│   │   ├── Models.swift
│   │   ├── Theme.swift
│   │   ├── Localization.swift
│   │   ├── Translations.swift
│   │   └── LiquidGlass.swift
│   │
│   └── Views/
│       ├── HomeView.swift
│       ├── SearchView.swift
│       ├── WatchView.swift
│       ├── PlayerView.swift
│       ├── ChannelView.swift
│       ├── SubscriptionsView.swift
│       ├── PlaylistView.swift
│       ├── SettingsView.swift
│       └── Components.swift
│
├── docs/
│   └── screenshots/
├── .github/
│   └── workflows/
├── VEXEL.xcodeproj/
├── project.yml
├── VERIFICATION.md
└── README.md
```

</details>

<details>
<summary><strong>Core engine</strong></summary>

**InnerTube — `Core/InnerTube.swift`**

Communicates with YouTube's internal `youtubei/v1` endpoints to retrieve content and metadata.

Current client identities include:

| Client | Usage |
|---|---|
| ANDROID_VR | Home feed |
| WEB | Search, channels, comments |
| IOS | Player and stream resolution |

These are internal interfaces, not a stable public API.

**Network — `Core/Net.swift`**

Handles HTTP requests, stream resolution, HLS playlists, and fallback services.

**Storage — `Core/Store.swift`**

Maintains subscriptions, history, saved videos, playlists, and preferences locally.

**Playback**

AVPlayer handles media playback and stream selection.

**Design system — `Core/LiquidGlass.swift`**

Provides modern visual effects on supported iOS versions, with material-based fallbacks.

</details>

<details>
<summary><strong>Download pipeline</strong></summary>

```text
QUEUED
  ↓
DOWNLOADING
  ├── PAUSED → DOWNLOADING
  ↓
MERGING
  ├── COMPLETED
  └── FAILED
```

1. Resolve available media qualities.
2. Select a suitable stream.
3. Download a combined stream when available.
4. Otherwise, download audio and video separately.
5. Merge separate tracks with `AVMutableComposition`.
6. Save the completed media locally.

Download location:

`Application Support/VEXEL/Downloads`

</details>

---

## Build from source

### Requirements

| Tool | Version |
|---|---|
| iOS | 16.0+ |
| Xcode | 26.3 |
| Swift | 5 |
| UI | SwiftUI |
| Host | macOS |

### 1. Clone

```bash
git clone https://github.com/sa3douk/VEXEL.git
cd VEXEL
```

### 2. Open

```bash
open VEXEL.xcodeproj
```

### 3. Run

1. Select the `VEXEL` scheme.
2. Choose an iPhone simulator.
3. Configure signing if using a physical device.
4. Press `⌘ + R`.

---

## Development tools

### Demo mode

VEXEL supports a demo launch mode for interface development without network requests.

```text
-nxDemo
-nxLang ar
-nxScreen home
```

Available screens:

`home` · `subs` · `search` · `settings` · `library` · `watch:<videoId>` · `channel:<channelId>` · `playlist`

Supported language codes:

`ar en fr de es tr ru id ur fa pt it hi ms`

### Continuous integration

The repository includes a GitHub Actions workflow:

`.github/workflows/ios-ipa.yml`

It supports manual and push-triggered workflows, unsigned IPA build generation, and simulator screenshot capture.

An unsigned IPA is not automatically installable on a physical iPhone.

### Verification

See [`VERIFICATION.md`](VERIFICATION.md) for the project's verification records.

A syntax check alone does not prove that the complete application builds or that playback and downloads work correctly.

---

## Privacy

VEXEL is designed to keep personal library data on-device and minimize application-level data collection.

| Data | Storage |
|---|---|
| Subscriptions | Local |
| Watch history | Local |
| Saved videos | Local |
| Playlists | Local |
| Preferences | Local |
| VEXEL account | Not required |
| Analytics SDK | Not included |

**Network transparency**

VEXEL still communicates with external services to retrieve content. These services may receive network metadata, including your IP address and request information.

External services may include YouTube InnerTube, public Piped instances, and public Invidious instances.

Local storage does not mean anonymous network activity.

---

## Limitations

VEXEL uses YouTube's internal InnerTube interface, which is not a stable, publicly supported third-party API.

This means:

- Endpoints may change without notice.
- Client identities may stop working.
- Stream availability can vary.
- Public fallback services may become unavailable.
- Some features may break after upstream changes.

Compatibility cannot be guaranteed.

## Disclaimer

VEXEL is an independent software project and is not affiliated with YouTube or Google.

YouTube trademarks and externally provided content belong to their respective owners. Users are responsible for complying with applicable service terms and local laws.

[YouTube Terms of Service](https://www.youtube.com/t/terms)

---

## Contributing

Contributions, bug reports, and technical suggestions are welcome.

- Check existing issues before opening a new one.
- Keep changes consistent with the existing architecture.
- Avoid unnecessary dependencies.
- Preserve localization and RTL support.
- Test changes before submitting a pull request.

## License

No open-source license has been specified yet. All rights remain with their respective owners unless a license is added to the repository.

---

<div align="center">

# VEXEL

**Designed for iPhone. Built with SwiftUI.**

[Repository](https://github.com/sa3douk/VEXEL) · [Developer](https://github.com/Sa3douk)

</div>
