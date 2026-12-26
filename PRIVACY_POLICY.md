# NewNet for iOS — Privacy Policy

Last updated: 2026-12-26

NewNet for iOS is a lightweight, privacy-first, zero-permission network diagnostics app.

**In short: Data Not Collected.** NewNet has zero ads, zero analytics, zero crash-reporting SDKs, zero tracking, no user accounts, and no developer-operated backend servers.

## Permissions & Entitlements

NewNet requests **no invasive permissions**:
- No Location access (`NSLocationWhenInUseUsageDescription` is absent).
- No Local Network prompt (`NSLocalNetworkUsageDescription` is absent).
- No VPN / Packet Tunnel / Network Extension entitlements.
- No Background Modes or silent tracking.
- No Camera, Microphone, Contacts, Photos, or Tracking (`ATTrackingManager`) access.

The only entitlement used is the App Group (`group.com.newnet.ios`) so the app can share the latest on-device snapshot with its optional Home Screen and Lock Screen widgets.

## HTTPS-Only Network Requests

All outbound connections use strict HTTPS (App Transport Security is fully enabled; `NSAllowsArbitraryLoads` is not set). Network requests happen **only** when you use a feature:

- **Speed Test & Connection Info:** `https://speed.cloudflare.com` (including `/cdn-cgi/trace`), `https://cp.cloudflare.com/generate_204` (captive portal check), and `https://ash-speed.hetzner.com` (download fallback).
- **DNS Benchmark, Record Lookup & Hijack Check:** `https://cloudflare-dns.com`, `https://dns.google`, `https://dns.quad9.net`, `https://doh.opendns.com`, and `https://dns.adguard-dns.com` (DNS-over-HTTPS only).
- **Diagnostic Tools:** `https://rdap.org` (WHOIS/RDAP lookup) and the specific host/URL you enter in TCP/HTTPS Probe, TLS Inspector, HTTPS Probe, or Saved Endpoints.

## Local Storage

Speed test history (bounded to the last 20 entries), IP history, network events, saved endpoints, appearance preferences, and foreground data-cycle counters are stored exclusively on your device in `UserDefaults` (App Group `group.com.newnet.ios`). You can clear all histories at any time from **Settings → Clear All Histories**, or delete the app to remove everything.

## App Store Privacy Manifest (`PrivacyInfo.xcprivacy`)

Both the app and widget extension declare:
- `NSPrivacyTracking`: `false`
- `NSPrivacyCollectedDataTypes`: empty array
- `NSPrivacyAccessedAPITypes`: `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1` — app/widget-group local preferences only)
