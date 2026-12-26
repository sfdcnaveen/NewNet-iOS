import SwiftUI

public struct SettingsView: View {
    @Environment(SharedStore.self) private var store
    @State private var capGB: Double = 50
    @State private var startDay: Int = 1
    @State private var manualOffsetGB: Double = 0
    @State private var showClearConfirmation = false

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: Binding(
                        get: { store.appearance },
                        set: { store.setAppearance($0) }
                    )) {
                        ForEach(AppAppearance.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }

                    Picker("Accent Color", selection: Binding(
                        get: { store.accentTheme },
                        set: { store.setAccentTheme($0) }
                    )) {
                        ForEach(AccentTheme.allCases) { theme in
                            HStack {
                                Circle()
                                    .fill(theme.color)
                                    .frame(width: 12, height: 12)
                                Text(theme.rawValue)
                            }
                            .tag(theme)
                        }
                    }
                }

                Section {
                    Stepper("Cycle Start Day: \(startDay)", value: $startDay, in: 1...28)
                    HStack {
                        Text("Monthly Cap")
                        Spacer()
                        Text("\(Int(capGB)) GiB")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $capGB, in: 5...500, step: 5)

                    HStack {
                        Text("Manual Offset")
                        Spacer()
                        Text(String(format: "%.1f GiB", manualOffsetGB))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $manualOffsetGB, in: 0...100, step: 0.5)

                    Button("Save Cycle Settings") {
                        var cycle = store.dataCycle
                        cycle.cycleStartDay = startDay
                        cycle.monthlyCapBytes = Int64(capGB * 1_073_741_824)
                        cycle.manualOffsetBytes = Int64(manualOffsetGB * 1_073_741_824)
                        cycle.currentPeriodKey = DataUsageCycle.periodKey(startDay: startDay)
                        store.saveDataCycle(cycle, reloadWidgets: true)
                    }

                    Button("Reset Cycle Counters", role: .destructive) {
                        store.resetDataCycleCounters()
                        manualOffsetGB = 0
                    }
                } header: {
                    Text("Data Cycle")
                } footer: {
                    Text("NewNet counts interface bytes only while active in the foreground. Use Manual Offset to match your carrier statement.")
                }

                Section("History & Data") {
                    LabeledContent("Speed Tests Saved", value: "\(store.speedTestHistory.count)")
                    LabeledContent("IP History Entries", value: "\(store.ipHistory.count)")
                    LabeledContent("Network Events", value: "\(store.eventLog.count)")

                    Button("Clear All Histories", role: .destructive) {
                        showClearConfirmation = true
                    }
                }

                Section("Privacy") {
                    HStack(spacing: 12) {
                        Image(systemName: "hand.raised.shield.fill")
                            .font(.title2)
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zero Permissions • HTTPS Only")
                                .font(.subheadline.weight(.semibold))
                            Text("No Location, no Local Network prompt, no VPN profile, no ads, no analytics, no telemetry.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)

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
            .onAppear {
                capGB = Double(store.dataCycle.monthlyCapBytes) / 1_073_741_824.0
                startDay = store.dataCycle.cycleStartDay
                manualOffsetGB = Double(store.dataCycle.manualOffsetBytes) / 1_073_741_824.0
            }
            .confirmationDialog(
                "Clear all saved histories?",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("Clear Histories", role: .destructive) {
                    store.clearAllHistories()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}
