# NewNet-iOS Design Specification

**Primary Reference:** Apple Human Interface Guidelines (`apple-hig` reference corpus, source snapshot `2026-09-12`, release `2026-09-27`)  
**Scope:** `NewNet` (iOS 17+ Universal: iPhone & iPad) and `NewNetWidgets` (WidgetKit)  
**Target Standard:** Apple HIG baseline + WCAG 2.1 Level AA contrast + full Dynamic Type (including AX1–AX5)

---

## 1. Design System Comparison

> Note: Only **1. Apple Human Interface Guidelines** was enumerated in the brief. Below is a concise comparison against **Material Design 3** and **Microsoft Fluent 2** to explain which rules are adopted and why scales are **never mixed**.

| Dimension | Apple HIG (**Adopted — Primary**) | Material Design 3 | Microsoft Fluent 2 |
|---|---|---|---|
| **Units** | Points (`pt`) — 144 ppi @2x, 216 ppi @3x | `dp` (layout), `sp` (type) — 160 dpi baseline | Logical `px` |
| **Spacing Rhythm** | Layout guides, safe areas, consistent spacing; **12 pt** around bezeled controls, **24 pt** around bezel-less controls (accessibility guidance) | 8 dp baseline (`space100 = 8 dp`), 2/4/6 dp micro-steps | 4 px base ramp (`2, 4, 8, 12, 16, 20, 24, 32 px`) |
| **Grid & Margins** | Content-driven hierarchy, safe-area & readable-width guides; no rigid global column count on iOS/iPadOS | 4 / 8 / 12+ column grids with scaled margins & gutters | 4 px baseline grid + flexible structural columns & gutters |
| **Typography Scale** | SF Pro / SF Mono variable fonts; **17 pt** default body, **11 pt** minimum (iOS/iPadOS); 11 built-in Dynamic Type styles (xS–xxxL + AX1–AX5) | Roboto; 15 roles (Display, Headline, Title, Body, Label) in `sp` | Segoe UI Variable; 14 px Body 1 baseline, 10–68 px ramp |
| **Responsive Model** | **Size classes** (`horizontalSizeClass` / `verticalSizeClass`: `.compact` vs `.regular`) — never device idiom or orientation | 5 width breakpoints (`<600`, `600–839`, `840–1199`, `1200–1599`, `1600+ dp`) | Fluid reflow & container queries |
| **Touch Targets** | **44×44 pt** default / **28×28 pt** minimum (iOS/iPadOS) | 48×48 dp minimum | 44×44 px touch / 32 px compact desktop |
| **Elevation / Depth** | Semantic base vs elevated backgrounds; **Liquid Glass** strictly for controls/navigation, standard surfaces for content | Tonal surface container levels (0–5) | Neutral background layers + subtle elevation shadows |

### Single Selected Rule Set (Zero Mixing)
- **Unit system:** Apple `pt` only. No `dp`/`sp` tokens or Material tonal/elevation naming.
- **Spacing scale:** **One unified 4 pt base scale** aligned with Apple HIG iOS/iPadOS safe areas and **12 pt / 24 pt** control-clearance guidance. All off-grid values (`2`, `6`, `7`, `10`, `14`, `18`) are eliminated across the app and widgets.
- **Typography:** Apple system fonts (`SF Pro`, `SF Pro Rounded` for key numeric readouts, `SF Mono` for IPs/DNS/headers) using **built-in Dynamic Type text styles only**. Zero hardcoded font sizes.
- **Responsiveness:** SwiftUI `horizontalSizeClass` (`.compact` vs `.regular`) + `dynamicTypeSize.isAccessibilitySize` reflow.

---

## 2. Spacing, Radii & Layout Tokens (`NewNetLayout`)

Defined once in `NewNet/Views/Theme.swift` and used by every app screen and widget (note: widget targets compile a lightweight token subset or shared file if needed — see implementation note).

| Token | Value | Usage |
|---|---:|---|
| `Spacing.xxs` | `4 pt` | Tight inline icon-to-label, label-to-value micro gap |
| `Spacing.xs` | `8 pt` | Grid gutter between `MetricTile`s, related chip/row gaps, inner compact padding |
| `Spacing.sm` | `12 pt` | Internal card section rhythm, vertical scroll padding, bezeled control clearance (HIG) |
| `Spacing.md` | `16 pt` | Standard compact horizontal screen margin, card inner padding, card-to-card vertical gap |
| `Spacing.lg` | `20 pt` | Hero card inner padding, major intra-card separation |
| `Spacing.xl` | `24 pt` | Regular-width horizontal screen margin, non-bezeled control separation (HIG) |
| `Radius.bar` | `4 pt` | Thin inline latency/comparison bars |
| `Radius.inner` | `12 pt` | Nested surfaces (`MetricTile`, copyable rows, DNS records, hijack comparison box) |
| `Radius.card` | `20 pt` | Standard content cards across all tabs |
| `Radius.hero` | `24 pt` | Primary Speed Test hero card (paired with `Spacing.lg` padding) |
| `HitTarget.minimum` | `44 pt` | Minimum interactive hit region (`44×44 pt` on iOS/iPadOS) |
| `Layout.readableMaxWidth` | `680 pt` | Focused single-column readable content cap on `.regular` width |
| `Layout.twoColumnMaxWidth` | `1040 pt` | Multi-card 2-column grid cap on `.regular` width (iPad) |

---

## 3. Typography & Dynamic Type Specification

Source: Apple HIG `typography.md` (iOS/iPadOS defaults: **17 pt** body, **11 pt** minimum).

| Role | SwiftUI Font | Default Size (L) | Notes |
|---|---|---:|---|
| Navigation Title | Native `.navigationTitle` | 34 pt | System Large Title, collapses smoothly on scroll |
| Hero Gauge Number | `.system(.largeTitle, design: .rounded).weight(.bold)` + `@ScaledMetric` scale factor | 42 pt (scaled) | `.monospacedDigit()`, `.contentTransition(.numericText())` disabled under Reduce Motion |
| Hero Card Title | `.title3.weight(.bold)` | 20 pt | Primary card heading |
| Card Section Header | `.headline` | 17 pt | Used in `SectionHeaderRow` with `.accessibilityAddTraits(.isHeader)` |
| Body / Primary Copy | `.body` / `.subheadline` | 17 / 15 pt | Avoid Ultralight/Thin/Light weights |
| Metric Tile Value | `.system(.headline, design: .rounded).weight(.bold)` | 17 pt | `.monospacedDigit()` for aligned numeric telemetry |
| Metric Tile Label | `.caption.weight(.semibold)` | 12 pt | Secondary foreground; never below 11 pt |
| Monospace Data (IP/DNS/Headers) | `.system(.subheadline, design: .monospaced).weight(.medium)` / `.caption.monospaced()` | 15 / 12 pt | `.textSelection(.enabled)` where users copy records |
| Helper / Footer Text | `.caption` | 12 pt | Multi-line allowed; never aggressively truncated |
| Status Pill Label | `.caption2.weight(.semibold)` | 11 pt (floor) | Always paired with an SF Symbol icon |

### Accessibility Dynamic Type Reflow Rules
- Every 2-column `MetricTile` grid collapses to **1 column** when `dynamicTypeSize.isAccessibilitySize` is `true`.
- Every inline label + value row (`copyableRow`, HTTP header pair, saved endpoint add row) switches from `HStack` to stacked `VStack(alignment: .leading)` at accessibility sizes.
- Hardcoded widths on text containers (e.g., `width: 110`) are replaced with flexible layouts.

---

## 4. Color, Dark Mode & Native Surface Specification

Source: Apple HIG `color.md`, `dark-mode.md`, `accessibility.md` (WCAG AA: **≥ 4.5:1** for text ≤ 17 pt, **≥ 3:1** for ≥ 18 pt or bold).

### Native Inset Grouped Surfaces (No Borders, No Nested Boxes)
- **Screen background:** `Color(.systemGroupedBackground)`
- **Card surface:** `Color(.secondarySystemGroupedBackground)` with continuous `16 pt` radius (`20 pt` hero) and **no stroke border** — matching Apple Settings / Health / Wi-Fi Details.
- **Internal separation:** Whitespace + hairline `Divider()` rules. Nested gray rounded boxes inside cards are **not** used.
- **Liquid Glass compliance (`materials.md`):** Content cards remain standard opaque semantic surfaces. Native system `TabView` and `NavigationStack` bars provide Liquid Glass in the control/navigation layer.

### Restrained Monochrome + Single Accent Palette
- **Primary hierarchy:** `.primary` (`label`) for values and headings; `.secondary` (`secondaryLabel`) for labels, metadata, and normal statuses.
- **Single app tint:** Native Apple system colors (`AccentColor` = System Blue `#007AFF` Light / `#0A84FF` Dark). No purple metrics, neon green bars, or competing multi-color accents.
- **Secondary buttons:** Neutral `.buttonStyle(.bordered).tint(.primary)` — reserve prominent tinted fills strictly for the primary action in a section.
- **No capsule pill badges:** Status indicators use flat inline `StatusLabel` (subtle SF Symbol + plain text, **no background capsule or border**). Semantic tint (`orange` / `red`) is reserved strictly for actual warnings, errors, and destructive confirmations — never decorative green/purple/blue/amber pills.
- **Row actions:** Destructive actions use a quiet trailing `Menu` (`ellipsis.circle`) rather than repeating bright red trash icons on every row.

### Dark Mode Preference Note
Apple HIG recommends following the system appearance rather than offering an app-specific override. Because `NewNet` already ships an Appearance picker (`System` / `Dark` / `Light`), it defaults to **`System`** and includes a clarifying footer note so existing user functionality is preserved while encouraging system alignment.

---

## 5. Responsive Layout & Navigation Specification

### Navigation
- **4 peer top-level tabs** (≤ 5, concise single-word labels, no overflow): `Network`, `DNS`, `Tools`, `Settings`.
- On **iOS 18+ / iPadOS 18+**, `TabView` adopts `.tabViewStyle(.sidebarAdaptable)` so iPadOS automatically offers a convertible tab bar / sidebar while iPhone keeps the bottom floating Liquid Glass tab bar.
- On **iOS 17**, standard `TabView` is used.

### Size-Class Adaptation (`@Environment(\.horizontalSizeClass)`)
- **`.compact` (iPhone portrait, narrow iPad split):** Single-column scrolling stack, `16 pt` horizontal padding, `12 pt` vertical padding, `16 pt` vertical spacing between cards.
- **`.regular` (iPad full/wide split, large iPhone landscape):** Centered container (`maxWidth: 1040 pt`) with `24 pt` horizontal padding, `16 pt` vertical spacing, pairing peer cards in a balanced **2-column** layout (`16 pt` gutter) so lines never over-stretch:
  - `NetworkView`: Full-width Hero Speed Test card → 2-column (`Live Traffic & Cycle` | `Connection`) → 2-column (`Keep Awake` | `Recent Tests`, or single card if history is empty).
  - `DnsView`: Full-width `DoH Benchmark` card → 2-column (`Record Lookup` | `Hijack & Filtering Check`).
  - `ToolsView`: `Probe` centered at `680 pt` max width; `TLS & Web` uses 2-column (`TLS Inspector` | `HTTPS Probe`) + full-width `Saved Endpoints`; `Lookup` uses 2-column (`RDAP WHOIS` | `Subnet Calculator`).
  - `SettingsView`: Native `.insetGrouped` `Form` (natively readable width on iPadOS).

---

## 6. Controls, Interaction & Accessibility Checklist

- **Hit targets:** Every interactive control (icon buttons, refresh, copy, trash, add, capsule chips, small bordered buttons, toggles) has `minWidth: 44, minHeight: 44` or equivalent expanded tap shape.
- **Prominent buttons:** Maximum **1–2** `.borderedProminent` buttons per scrolling view (`Network`: `Run Speed Test`; `DNS`: `Run` benchmark primary, `Lookup` & `Check` `.bordered` tinted; `Tools`: one primary action per active segment card).
- **Async buttons:** Show inline `ProgressView` + status text instead of bare `"…"`.
- **VoiceOver:**
  - `SectionHeaderRow` carries `.accessibilityAddTraits(.isHeader)`.
  - Gauge, Swift Charts sparklines, and DNS latency bar rows provide concise `.accessibilityElement` / `.accessibilityLabel` / `.accessibilityValue` summaries.
  - Icon-only buttons (`refresh`, `copy`, `share`, `trash`, `add`, widget refresh) carry descriptive `.accessibilityLabel`s.
  - `—` placeholders read as `"Not available"` / `"Not measured"`.
- **Reduce Motion:** Honor `@Environment(\.accessibilityReduceMotion)` — disable arc spring/sweep flourish, `.numericText()` transitions, and sliding effects; use instant or subtle opacity crossfade.
- **Haptics:** Use `.sensoryFeedback` subtly on speed test completion, IP copy, and Keep Awake preset changes.
- **RTL:** Use `.leading` / `.trailing` exclusively (never `.left` / `.right`) and standard SwiftUI stacks/padding so Arabic/Hebrew mirror cleanly.
- **Writing:** Clear active verbs (`Run Speed Test`, `Check Portal`, `Lookup`, `Inspect`), consistent title case for buttons/headers, sentence case for helper copy, `"tap"` (never `"click"`).
