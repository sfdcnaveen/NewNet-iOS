# NewNet for iOS

A native, privacy-first, **zero-permission** network diagnostics app for iPhone and iPad, built with Swift and SwiftUI for iOS 17+.

![iOS 17.0+](https://img.shields.io/badge/iOS-17.0%2B-000000?logo=apple&logoColor=white)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![Zero Permissions](https://img.shields.io/badge/Permissions-Zero-34C759)
![No Telemetry](https://img.shields.io/badge/Telemetry-None-34C759)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## Highlights

- **Zero invasive permissions** — no Location, no Local Network prompt, no VPN/PacketTunnel profile, and no background execution modes.
- **HTTPS-only transport** — strict App Transport Security enabled (no `NSAllowsArbitraryLoads`).
- **Zero telemetry** — no ads, no analytics, no crash SDKs, and no developer-operated backend server.
- **Pure Apple frameworks** — built with SwiftUI, Charts, Network, WidgetKit, AppIntents, Security, Observation, Darwin, Foundation, and UIKit.
- **Universal iOS & iPadOS support** — two-column layout on regular-width screens and a sidebar-adaptable tab view on iOS 18+.
- **Interactive widget** — Home Screen and Lock Screen **Speed Test** widget powered by `AppIntents` and a shared App Group.

---

## Screenshots

| Tab | Light Mode | Dark Mode |
| :---: | :---: | :---: |
| **Network** | <img src="docs/screenshots/network-light.jpg" alt="NewNet Network tab in Light Mode" width="260" /> | <img src="docs/screenshots/network-dark.jpg" alt="NewNet Network tab in Dark Mode" width="260" /> |
| **DNS** | <img src="docs/screenshots/dns-light.jpg" alt="NewNet DNS tab in Light Mode" width="260" /> | <img src="docs/screenshots/dns-dark.jpg" alt="NewNet DNS tab in Dark Mode" width="260" /> |
| **Tools (Probe)** | <img src="docs/screenshots/tools-probe-light.jpg" alt="NewNet Tools tab (Probe) in Light Mode" width="260" /> | <img src="docs/screenshots/tools-probe-dark.jpg" alt="NewNet Tools tab (Probe) in Dark Mode" width="260" /> |
| **Settings** | <img src="docs/screenshots/settings-light.jpg" alt="NewNet Settings tab in Light Mode" width="260" /> | <img src="docs/screenshots/settings-dark.jpg" alt="NewNet Settings tab in Dark Mode" width="260" /> |

<sub>Screenshots show the default <strong>Red</strong> accent theme on iPhone. The <strong>Tools</strong> tab screenshot shows the <strong>Probe</strong> segment; <strong>TLS &amp; Web</strong> and <strong>Lookup</strong> are available from the top segmented control.</sub>

---

## Features

### Network Tab
- **Speed Test** — 4-stream Cloudflare HTTPS engine (`25 MB` download chunks, adaptive `512 KB`–`4 MB` random upload payload, `8.5 s` per phase, `1.5 s` ramp-up, `250 ms` sampling) with a Hetzner download fallback (`100 MB`).
  - Measures idle ping and jitter (`1` warmup + `6` probes via `server-timing` RTT) plus concurrent loaded-latency (bufferbloat) probes every `900 ms`, graded `A+` through `F` with an info popover.
  - Displays a semicircular arc gauge, Swift Charts throughput sparkline, Download/Upload/Ping/Jitter tiles (including loaded ping and edge colo code), and Cancel/Reset controls.
  - **Share Story Sheet** — exports a `9:16` editorial summary card (`1080×1920` `@3x` PNG via `ImageRenderer`).
- **Live Traffic** — foreground-only `getifaddrs` byte-delta sampler tracking Wi-Fi (`en0`) and Cellular (`pdp_ip*`) interfaces with an on/off toggle, live Download/Upload rates, and a 40-sample Swift Charts line trend.
- **Connection Card** — detects transport (`Wi-Fi`, `Cellular`, `Ethernet`, `Offline`, `Other`) via `NWPathMonitor`, flags scoped VPN interfaces via `CFNetworkCopySystemProxySettings`, shows Low Data/Metered/Standard status, lists local IPv4/CIDR and IPv6 addresses, and fetches public IP, colo, country code, and TLS/HTTP protocol from Cloudflare `/cdn-cgi/trace`. Supports tap-to-copy for Public IP, Local IPv4, and Local IPv6, plus pull-to-refresh and manual refresh.
- **Adaptive Layout** — uses a paired two-column layout on regular width (iPad) and `.tabViewStyle(.sidebarAdaptable)` on iOS 18+.

### DNS Tab
- **DoH Benchmark** — RFC 8484 wire-format `GET` (`application/dns-message`) benchmark running `1` warmup + `3` probes (median RTT) across 5 resolvers, with a per-resolver copy menu (IP, Hostname, or DoH URL) and Clear button:

  | Resolver | Hostname | IP | DoH Endpoint |
  | --- | --- | --- | --- |
  | **Cloudflare** | `cloudflare-dns.com` | `1.1.1.1` | `https://cloudflare-dns.com/dns-query` |
  | **Google** | `dns.google` | `8.8.8.8` | `https://dns.google/dns-query` |
  | **Quad9** | `dns.quad9.net` | `9.9.9.9` | `https://dns.quad9.net/dns-query` |
  | **OpenDNS** | `doh.opendns.com` | `208.67.222.222` | `https://doh.opendns.com/dns-query` |
  | **AdGuard** | `dns.adguard-dns.com` | `94.140.14.14` | `https://dns.adguard-dns.com/dns-query` |

- **Record Lookup** — JSON DoH queries via Cloudflare (`https://cloudflare-dns.com/dns-query`) or Google (`https://dns.google/resolve`) for `A`, `AAAA`, `CNAME`, `MX`, `TXT`, `NS`, and `SOA` records. Shows DNSSEC `AD` status, latency, TTL, and `RCODE` when no answers are returned.
- **Hijack & Filtering Check** — compares system DNS (`getaddrinfo`) against Cloudflare DoH `A` lookup and reports `Clean`, `Different IPs`, `Filtered / Intercepted`, or `Unavailable`.

### Tools Tab
Organized into three segmented views: **Probe**, **TLS & Web**, and **Lookup**.

- **TCP / HTTPS Probe** (`Probe`) — sends `6` samples (`350 ms` spacing, `5 s` timeout) using either `TCP 443` connect latency (`NWConnection`) or `HTTPS TTFB` (`HEAD`). Displays Average, Min/Max, Jitter, and Loss % tiles alongside the per-sample breakdown.
- **TLS Inspector** (`TLS & Web`) — read-only metadata inspection using `NWConnection` + `SecTrustEvaluateWithError` (`7 s` timeout; cancels on `.ready` without sending an application payload). Shows subject, Trusted/Untrusted status, TLS version (`TLS 1.3`/`1.2`/`1.1`/`1.0`), handshake time, hex cipher suite, chain depth, and certificate chain summaries.
- **HTTPS Probe** (`TLS & Web`) — HTTPS-only (`http://` inputs are upgraded to `https://`). Sends `HEAD` with a `Range: bytes=0-0` `GET` fallback on `405`/`501`, follows up to `10` redirects, and reports status code, TTFB, HTTP protocol, redirect count, and key response headers (`server`, `content-type`, `content-length`, `cache-control`, `strict-transport-security`, `alt-svc`, `cf-ray`, `x-cache`).
- **RDAP WHOIS** (`Lookup`) — queries `https://rdap.org` for domain or IP registration metadata: type, name/handle, registrar, country, nameservers, and up to `4` events.
- **Subnet Calculator** (`Lookup`) — 100% offline IPv4/CIDR calculator (`/0`–`/32`, defaults to `/24` when omitted) displaying Network, Broadcast, Mask, Prefix, Usable Hosts, Total Addresses, First/Last Usable, Class, and Private/Public classification.

### Settings Tab
- **Appearance** — Theme (`System`, `Dark`, `Light`) and Accent Color (`Red`, `Emerald`, `Amber`, `Indigo`, `System`).
- **Privacy** — summary of the zero-permission, HTTPS-only architecture with a link to [PRIVACY_POLICY.md](PRIVACY_POLICY.md).
- **About** — app name, on-device App Group storage, external endpoints, and core frameworks.

### Widgets (`NewNetWidgets`)
- **Speed Test** (`SpeedTestWidget`) — registered in `NewNetWidgetsBundle.swift` with support for `.systemSmall`, `.systemMedium`, `.accessoryCircular`, `.accessoryRectangular`, and `.accessoryInline`.
- **Interactive Refresh** — `RunSpeedTestIntent` (`AppIntent`, `openAppWhenRun = false`) runs a quick speed test directly inside the widget extension against `https://speed.cloudflare.com` (`1` warmup + `3` pings, 2-stream `3 s` download with `15 MB` chunks, `1.5 MB` upload), persists the snapshot to the shared App Group (`group.com.newnet.ios`), and reloads the widget timeline.
- Tapping the widget opens `newnet://network`.

### Deep Links (`newnet://`)
The app registers the `newnet://` URL scheme (`com.newnet.ios.deeplink`):

| URL | Action |
| --- | --- |
| `newnet://network` | Open the **Network** tab |
| `newnet://speedtest` | Open the **Network** tab and start a speed test |
| `newnet://keepawake` | Open the **Network** tab and toggle the 30-minute foreground idle timer (`KeepAwakeManager`) |
| `newnet://dns` | Open the **DNS** tab |
| `newnet://tools` | Open the **Tools** tab |
| `newnet://settings` | Open the **Settings** tab |

> **Implementation Scope Note:** Several underlying models and services exist in the codebase without dedicated UI screens yet (for example, up to `20` speed test results are saved in `SharedStore` without a history list view, reboot-safe cycle counters are updated internally without a data-cycle UI, `ConnectionInfoProvider` includes captive portal probing that is not invoked by the UI, and `KeepAwakeManager` is only accessible via `newnet://keepawake`).

---

## Privacy & Endpoints

See [PRIVACY_POLICY.md](PRIVACY_POLICY.md) for the full policy document.

- **No invasive `Info.plist` keys** — `NSAllowsArbitraryLoads`, `NSLocationWhenInUseUsageDescription`, `NSLocalNetworkUsageDescription`, and `UIBackgroundModes` are all absent.
- **Export compliance** — `ITSAppUsesNonExemptEncryption = false`.
- **Minimal entitlements** — both targets declare only `com.apple.security.application-groups` (`group.com.newnet.ios`, falling back to `UserDefaults.standard` when unavailable).
- **Privacy manifests** — both [NewNet/Resources/PrivacyInfo.xcprivacy](NewNet/Resources/PrivacyInfo.xcprivacy) and [NewNetWidgets/PrivacyInfo.xcprivacy](NewNetWidgets/PrivacyInfo.xcprivacy) set `NSPrivacyTracking = false`, report no collected data types, and declare `NSPrivacyAccessedAPICategoryUserDefaults` with reason `CA92.1`.

### External Endpoints Used by Active UI Flows

| Feature | Endpoint(s) |
| --- | --- |
| **Speed Test (app & widget)** | `https://speed.cloudflare.com/__down`, `https://speed.cloudflare.com/__up` |
| **Speed Test (download fallback)** | `https://ash-speed.hetzner.com/100MB.bin` |
| **Connection Info** | `https://speed.cloudflare.com/cdn-cgi/trace` |
| **DoH Benchmark & Lookup** | `https://cloudflare-dns.com/dns-query`, `https://dns.google/dns-query`, `https://dns.google/resolve`, `https://dns.quad9.net/dns-query`, `https://doh.opendns.com/dns-query`, `https://dns.adguard-dns.com/dns-query` |
| **RDAP WHOIS** | `https://rdap.org/domain/...`, `https://rdap.org/ip/...` |
| **TCP / TLS / HTTPS Tools** | User-entered hostnames or URLs only |

---

## Appearance & Customization

- **Theme** — `System` (follows iOS Light/Dark Mode automatically), `Dark`, or `Light`.
- **Accent Color** — `Red` (default), `Emerald`, `Amber`, `Indigo`, or `System` (currently maps to system red in [NewNet/Views/Theme.swift](NewNet/Views/Theme.swift)).
- **App Icons** — includes Light, Dark, and Tinted icon assets in `NewNet/Assets.xcassets/AppIcon.appiconset/`.

---

## Tech Stack & Architecture

### Targets

| Target | Type | Device Family | Details |
| --- | --- | --- | --- |
| `NewNet` | iOS App | iPhone & iPad (`1,2`) | Mac Catalyst disabled; embeds `NewNetWidgets` |
| `NewNetWidgets` | WidgetKit Extension | iPhone & iPad | `APPLICATION_EXTENSION_API_ONLY = YES`; shares `Models.swift`, `Formatters.swift`, and `SharedStore.swift` |

### Frameworks
`AppIntents`, `Charts`, `Darwin`, `Foundation`, `Network`, `Observation`, `Security`, `SwiftUI`, `UIKit`, `WidgetKit`.

### Repository Structure

```text
NewNet-iOS/
├── docs/
│   └── screenshots/              # Light & Dark mode iPhone screenshots (4 tabs × 2 themes)
├── NewNet/
│   ├── App/
│   │   ├── ContentView.swift     # Root tab navigation (4 tabs, sidebar-adaptable on iOS 18+)
│   │   └── NewNetApp.swift       # App lifecycle, environment setup, newnet:// deep links
│   ├── Assets.xcassets/          # AccentColor, AppIcon (Light/Dark/Tinted), AppIconArtwork
│   ├── Core/
│   │   ├── Formatters.swift      # Formatting helpers (shared with widget)
│   │   ├── Models.swift          # Domain models, resolver list, themes (shared with widget)
│   │   └── SubnetCalculator.swift
│   ├── Resources/
│   │   ├── Info.plist
│   │   ├── NewNet.entitlements
│   │   └── PrivacyInfo.xcprivacy
│   ├── Services/
│   │   ├── ConnectionInfoProvider.swift
│   │   ├── DiagnosticClients.swift   # TCP/HTTPS Probe, TLS Inspector, HTTPS Probe, RDAP
│   │   ├── DnsClient.swift           # RFC 8484 DoH benchmark, JSON lookup, hijack check
│   │   ├── KeepAwakeManager.swift
│   │   ├── LiveSpeedSampler.swift
│   │   └── SpeedTestService.swift
│   ├── Storage/
│   │   └── SharedStore.swift     # App Group persistence (shared with widget)
│   └── Views/
│       ├── Theme.swift           # Layout tokens, color mapping, shared styling
│       ├── DNS/
│       │   └── DnsView.swift
│       ├── Network/
│       │   ├── ConnectionCardView.swift
│       │   ├── NetworkView.swift
│       │   └── ShareStorySheet.swift
│       ├── Settings/
│       │   └── SettingsView.swift
│       └── Tools/
│           └── ToolsView.swift
├── NewNetWidgets/
│   ├── Info.plist
│   ├── NewNetWidgets.entitlements
│   ├── NewNetWidgetsBundle.swift
│   ├── PrivacyInfo.xcprivacy
│   ├── SpeedTestWidget.swift
│   └── WidgetIntents.swift       # RunSpeedTestIntent
├── NewNet.xcodeproj/             # Checked-in Xcode project and shared scheme
├── DESIGN_SPEC.md
├── LICENSE
├── PRIVACY_POLICY.md
├── project.yml                   # XcodeGen specification
└── README.md
```

---

## Requirements & Build Setup

### Requirements
- macOS with **Xcode 15.0+** (per [project.yml](project.yml))
- **iOS 17.0+** Simulator or physical iPhone / iPad
- **Swift 5.9** (`SWIFT_STRICT_CONCURRENCY = targeted`)

### Option A: Open the Checked-In Xcode Project (Recommended)
`NewNet.xcodeproj` is checked into the repository, so XcodeGen is not required to build and run.

```bash
git clone https://github.com/sfdcnaveen/NewNet-iOS.git
cd NewNet-iOS
open NewNet.xcodeproj
```

1. Select the **NewNet** target → **Signing & Capabilities** → select your **Team** (and update the bundle identifier if building under your own Apple Developer account).
2. Repeat for the **NewNetWidgets** target.
3. Ensure both targets share the same **App Group** identifier (default: `group.com.newnet.ios` in [NewNet/Resources/NewNet.entitlements](NewNet/Resources/NewNet.entitlements), [NewNetWidgets/NewNetWidgets.entitlements](NewNetWidgets/NewNetWidgets.entitlements), and [NewNet/Storage/SharedStore.swift](NewNet/Storage/SharedStore.swift)).
4. Select a Simulator or device and press **Run** (`⌘R`).

> **Note:** Both `NewNet.xcodeproj` and [project.yml](project.yml) use bundle identifiers `com.newnet.ios` / `com.newnet.ios.widgets` with an empty `DEVELOPMENT_TEAM`. Select your own Apple Developer **Team** in Xcode Signing & Capabilities (and change the bundle IDs if needed) when building on a physical device.

### Option B: Regenerate with XcodeGen
[project.yml](project.yml) matches the checked-in project's bundle identifiers (`com.newnet.ios` and `com.newnet.ios.widgets`) and empty `DEVELOPMENT_TEAM`. You can regenerate `NewNet.xcodeproj` with XcodeGen if desired:

```bash
brew install xcodegen
cd NewNet-iOS
xcodegen generate
open NewNet.xcodeproj
```

Then configure your **Team** and **App Group** in Xcode as described in Option A.

### Tests & CI
This repository does not currently include unit/UI test targets or GitHub Actions CI workflows.

---

## Contributing

Contributions, bug reports, and feature suggestions are welcome.

1. Open an issue to describe the bug or discuss larger changes before starting work.
2. Fork the repository and create a branch for your change.
3. Make focused edits following the existing SwiftUI and service conventions.
4. Build and verify in Xcode on iOS Simulator or device (and include screenshots for UI changes) before opening a pull request.

---

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
