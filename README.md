# NewNet for iOS

A native, privacy-first, **zero-permission** network diagnostics app built with **Swift & SwiftUI** for **iOS 17+**.

- **Zero invasive permissions:** No Location, no Local Network prompt, no VPN/PacketTunnel, no private APIs, no shell calls.
- **HTTPS-only:** Strict App Transport Security enabled (no `NSAllowsArbitraryLoads`).
- **Zero telemetry:** No ads, no analytics, no crash SDKs, no backend server.
- **Pure Apple frameworks:** SwiftUI, Swift Charts, WidgetKit, AppIntents, Network, Security, Darwin, UIKit.

## Features

- **Network tab**
  - **4-stream Cloudflare HTTPS Speed Test** with idle ping/jitter, concurrent loaded-latency (bufferbloat) grade, Hetzner download fallback, live Swift Charts throughput sparkline, share sheet, and bounded last-20 history.
  - **Live Foreground Traffic** sampler (`getifaddrs` byte deltas on `en0` / `pdp_ip*`) with reboot-safe Wi-Fi & Cellular cycle counters.
  - **Connection Card** using `NWPathMonitor`, `getifaddrs` local IPv4/CIDR/IPv6, Cloudflare `/cdn-cgi/trace`, `cp.cloudflare.com/generate_204` captive portal check, copyable IPs, IP history, and network event log.
  - **Keep Awake** foreground idle-timer presets (`15m`, `30m`, `1h`, `2h`, `Always`) with live countdown.
- **DNS tab**
  - **DoH Benchmark** (RFC 8484 wire format) across Cloudflare, Google, Quad9, OpenDNS, and AdGuard.
  - **JSON Record Lookup** (`A`, `AAAA`, `CNAME`, `MX`, `TXT`, `NS`, `SOA`) with DNSSEC `AD` badge.
  - **Hijack & Filtering Check** comparing system `getaddrinfo` vs Cloudflare DoH.
- **Tools tab**
  - **TCP 443 & HTTPS TTFB Probe** with min/avg/max/jitter/loss tiles.
  - **TLS Inspector** (`NWConnection` + `SecTrust`) showing protocol version, cipher suite, trust status, and certificate chain.
  - **HTTPS Probe** (status, TTFB, protocol, redirects, key headers) + **Saved Endpoints**.
  - **RDAP WHOIS** (`https://rdap.org`) and **100% offline IPv4/CIDR Subnet Calculator**.
- **Settings tab**
  - Appearance (`System`, `Dark`, `Light`) & Accent themes (`Ocean`, `Emerald`, `Amber`, `Indigo`, `System`).
  - Data cycle start day, monthly cap, and manual carrier offset.
  - History clearing, privacy summary, and Privacy Policy link.
- **Widgets (`NewNetWidgets`)**
  - Connection widget (Small, Medium, Lock Screen circular/rectangular/inline) with AppIntent refresh.
  - Speed Test widget (Small, Medium) with `newnet://speedtest` deep link.
  - Data Cycle & Keep Awake widget (Small, Medium).

## Option A: Generate Xcode Project with XcodeGen (Recommended)

On your Mac:

```bash
brew install xcodegen
cd NewNet-iOS
xcodegen generate
open NewNet.xcodeproj
```

Then in Xcode:
1. Select the **NewNet** target → **Signing & Capabilities** → choose your **Team**.
2. Do the same for the **NewNetWidgets** target.
3. Verify both targets share the App Group `group.com.newnet.ios` (or change it in both `.entitlements` files and `SharedStore.appGroupID`).
4. Build & run on your iPhone or Simulator.

## Option B: Drop Into an Empty Xcode Project

1. Open Xcode → **File → New → Project → iOS → App** (Interface: SwiftUI, Language: Swift, Name: `NewNet`, Bundle ID: `com.newnet.ios`).
2. Delete the default `ContentView.swift` and `NewNetApp.swift`.
3. Drag the folders from `NewNet/` (`App`, `Core`, `Storage`, `Services`, `Views`, `Resources`, `Assets.xcassets`) into the `NewNet` target.
4. Set `NewNet/Resources/Info.plist` and `NewNet/Resources/NewNet.entitlements` in **Build Settings**.
5. Optional widgets: **File → New → Target → Widget Extension** named `NewNetWidgets`, replace its Swift files and plist/entitlements/privacy manifest with `NewNetWidgets/`, and add `Models.swift`, `Formatters.swift`, and `SharedStore.swift` to the `NewNetWidgets` target membership.

## App Store Review Checklist

- [ ] Both `NewNet` and `NewNetWidgets` targets include `PrivacyInfo.xcprivacy` (`CA92.1` UserDefaults, `NSPrivacyTracking = false`, no collected data types).
- [ ] In App Store Connect → **App Privacy**, select **Data Not Collected**.
- [ ] Verify `Info.plist` does **not** contain `NSAllowsArbitraryLoads`, `NSLocationWhenInUseUsageDescription`, or `NSLocalNetworkUsageDescription`.
- [ ] Provide the hosted URL to `PRIVACY_POLICY.md`.
- [ ] Note on iOS **Keep Awake**: iOS only allows apps to disable the idle timer while in the foreground (`UIApplication.shared.isIdleTimerDisabled`).
- [ ] Note on **Data Cycle**: iOS does not expose system-wide background byte counters to third-party apps; NewNet samples interface bytes while active in the foreground and provides a Manual Offset slider.

## Platform Caveats

This project was authored on Linux where Xcode/`swiftc` for iOS SDKs are not installed. All Swift files, plists, entitlements, privacy manifests, and JSON asset catalogs were statically verified. Run a final build in Xcode on macOS to verify signing and iOS Simulator/device execution.
