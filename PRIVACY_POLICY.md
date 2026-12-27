# NewNet for iOS — Privacy Policy

Last updated: December 27, 2026

NewNet for iOS is a lightweight, privacy-first, zero-permission network diagnostics app.

**In short: Data Not Collected.** NewNet has zero ads, zero analytics, zero crash-reporting SDKs, zero tracking, no user accounts, and no developer-operated backend servers.

## Permissions & Entitlements

NewNet requests **no invasive permissions**:
- No Location access (`NSLocationWhenInUseUsageDescription` is absent).
- No Local Network prompt (`NSLocalNetworkUsageDescription` is absent).
- No VPN / Packet Tunnel / Network Extension entitlements.
- No Background Modes (`UIBackgroundModes` is absent) or silent tracking.
- No Camera, Microphone, Contacts, Photos, or Tracking (`ATTrackingManager`) access.

The only entitlement used is the App Group (`group.com.newnet.ios`), shared between the app and its optional `SpeedTestWidget` Home Screen and Lock Screen widget extension so both can read and update the latest on-device snapshot.

## Network Requests

App Transport Security is fully enabled (`NSAllowsArbitraryLoads` is not set), and all HTTP requests use strict HTTPS with ephemeral, cache-disabled `URLSession` configurations. Outbound requests happen **only** when you use a network feature:

- **Speed Test & Connection Info:**
  - `https://speed.cloudflare.com` (`/__down` and `/__up` for throughput and latency probes, including quick tests run directly from `SpeedTestWidget`; `/cdn-cgi/trace` for public IP, PoP/colo, country code, and TLS/HTTP protocol).
  - `https://ash-speed.hetzner.com/100MB.bin` (download fallback if needed during a speed test).
- **DNS Benchmark, Record Lookup & Hijack Check:**
  - `https://cloudflare-dns.com/dns-query` (Cloudflare)
  - `https://dns.google/dns-query` and `https://dns.google/resolve` (Google)
  - `https://dns.quad9.net/dns-query` (Quad9)
  - `https://doh.opendns.com/dns-query` (OpenDNS)
  - `https://dns.adguard-dns.com/dns-query` (AdGuard)
  - Hijack Check also queries your device's system DNS (`getaddrinfo`) locally and compares the result against Cloudflare DoH (`https://cloudflare-dns.com/dns-query`).
- **Diagnostic Tools:**
  - `https://rdap.org` (`/domain/...` and `/ip/...` for RDAP WHOIS lookups).
  - The specific host or URL you enter in **TCP / HTTPS Probe** (TCP port 443 handshake or HTTPS `HEAD`), **TLS Inspector** (read-only TLS handshake metadata; no application payload is sent and the connection closes immediately after handshake), or **HTTPS Probe** (`http://` inputs are upgraded to `https://`).
- **On-Device Features:** The Subnet Calculator runs completely offline, and Live Traffic reads local network interface counters (`getifaddrs`) in the foreground only.

Tapping **Privacy Policy** in Settings opens this document on GitHub in your browser.

## Sharing

Speed test result images in the 9:16 Share Story sheet are rendered locally on-device using SwiftUI's `ImageRenderer`. Nothing leaves your device unless you explicitly tap **Share** and choose a destination in the system iOS share sheet.

## Local Storage

NewNet stores the following exclusively on your device in `UserDefaults` under App Group `group.com.newnet.ios` (falling back to `UserDefaults.standard` if the App Group container is unavailable):
- Latest connection snapshot and widget snapshot for `SpeedTestWidget`
- Speed test history, IP change history, and network event log (each capped at the latest 20 entries; no history list UI is currently exposed)
- Foreground data-cycle byte counters (maintained internally; no data-cycle UI is currently exposed)
- Appearance, accent color, and keep-awake preferences

None of this data is transmitted to the developer or third parties. Delete the app to remove all locally stored data.

## App Store Privacy Manifest (`PrivacyInfo.xcprivacy`)

Both the app (`NewNet/Resources/PrivacyInfo.xcprivacy`) and widget extension (`NewNetWidgets/PrivacyInfo.xcprivacy`) declare:
- `NSPrivacyTracking`: `false`
- `NSPrivacyTrackingDomains`: empty array
- `NSPrivacyCollectedDataTypes`: empty array
- `NSPrivacyAccessedAPITypes`: `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1` — app and widget-group local storage only)
