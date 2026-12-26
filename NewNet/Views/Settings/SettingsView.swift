import SwiftUI

public struct SettingsView: View {
    @Environment(SharedStore.self) private var store

    public init() {}

    private var accent: Color { store.accentTheme.color }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Theme", selection: Binding(
                        get: { store.appearance },
                        set: { store.setAppearance($0) }
                    )) {
                        ForEach(AppAppearance.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .tint(accent)
                    .id("theme-\(store.appearance.rawValue)-\(store.accentTheme.rawValue)")

                    Picker("Accent Color", selection: Binding(
                        get: { store.accentTheme },
                        set: { store.setAccentTheme($0) }
                    )) {
                        ForEach(AccentTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .tint(accent)
                    .id("accent-\(store.appearance.rawValue)-\(store.accentTheme.rawValue)")
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Choose System to automatically follow your device's Light and Dark Mode schedule.")
                }

                Section("Privacy") {
                    HStack(spacing: NewNetLayout.Spacing.sm) {
                        Image(systemName: "hand.raised.shield")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                            Text("Zero Permissions • HTTPS Only")
                                .font(.subheadline.weight(.medium))
                            Text("No Location, no Local Network prompt, no VPN profile, no ads, no analytics, no telemetry.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, NewNetLayout.Spacing.xxs)
                    .accessibilityElement(children: .combine)

                    if let privacyURL = URL(string: "https://github.com/sfdcnaveen/NewNet-iOS/blob/main/PRIVACY_POLICY.md") {
                        Link(destination: privacyURL) {
                            Label("Privacy Policy", systemImage: "arrow.up.right.square")
                        }
                    }
                }

                Section("About") {
                    LabeledContent("App", value: "NewNet for iOS")
                    LabeledContent("Storage", value: "On-device (App Group)")
                    LabeledContent("Endpoints", value: "Cloudflare, Hetzner, RDAP.org")
                    LabeledContent("Frameworks", value: "SwiftUI, Charts, Network, WidgetKit")
                }
            }
            .navigationTitle("Settings")
            .tint(accent)
        }
    }
}
