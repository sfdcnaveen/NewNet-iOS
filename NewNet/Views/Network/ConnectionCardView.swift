import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct ConnectionCardView: View {
    @Environment(SharedStore.self) private var store
    @Environment(ConnectionInfoProvider.self) private var connectionProvider
    @State private var copiedLabel: String?
    @State private var showHistory = false

    public init() {}

    public var body: some View {
        let snapshot = connectionProvider.snapshot

        VStack(alignment: .leading, spacing: 14) {
            SectionHeaderRow(
                title: "Connection",
                systemImage: snapshot.transport.systemImage,
                trailing: AnyView(
                    HStack(spacing: 6) {
                        StatusPill(
                            snapshot.transport.rawValue,
                            systemImage: snapshot.transport.systemImage,
                            color: snapshot.isConnected ? .accentColor : .red
                        )
                        if snapshot.isVPNActive {
                            StatusPill("VPN", systemImage: "lock.shield", color: .purple)
                        }
                        Button {
                            Task { await connectionProvider.refresh(checkCaptivePortal: true) }
                        } label: {
                            if connectionProvider.isRefreshing {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Refresh connection info")
                    }
                )
            )

            VStack(spacing: 8) {
                copyableRow(label: "Public IP", value: snapshot.publicIP ?? "—")
                copyableRow(label: "Local IPv4", value: snapshot.localCIDR ?? snapshot.localIPv4 ?? "—")
                if let ipv6 = snapshot.localIPv6 {
                    copyableRow(label: "Local IPv6", value: ipv6)
                }
                HStack(spacing: 8) {
                    MetricTile(
                        title: "Interface",
                        value: snapshot.interfaceName,
                        subtitle: snapshot.isConstrained ? "Low Data Mode" : (snapshot.isExpensive ? "Metered" : "Standard")
                    )
                    MetricTile(
                        title: "Edge PoP",
                        value: snapshot.colo ?? "—",
                        subtitle: [snapshot.locationCode, snapshot.tlsVersion].compactMap { $0 }.joined(separator: " • ").nilIfEmpty
                    )
                }
            }

            HStack(spacing: 10) {
                StatusPill(
                    snapshot.captivePortal.rawValue,
                    systemImage: snapshot.captivePortal == .open ? "checkmark.shield" : "exclamationmark.shield",
                    color: NewNetTheme.captiveColor(snapshot.captivePortal)
                )
                Spacer()
                Button("Check Portal") {
                    Task { await connectionProvider.checkCaptivePortalOnly() }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            if let error = connectionProvider.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let copiedLabel {
                Label("Copied \(copiedLabel)", systemImage: "doc.on.doc.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .transition(.opacity)
            }

            DisclosureGroup("IP History & Events (\(store.ipHistory.count + store.eventLog.count))", isExpanded: $showHistory) {
                VStack(alignment: .leading, spacing: 10) {
                    if !store.ipHistory.isEmpty {
                        Text("RECENT PUBLIC IPS")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(store.ipHistory.prefix(5)) { entry in
                            HStack {
                                Text(entry.publicIP)
                                    .font(.caption.monospaced())
                                Spacer()
                                Text(entry.transport)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(LatencyFormatter.relativeTime(entry.timestamp))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if !store.eventLog.isEmpty {
                        Text("NETWORK EVENTS")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                        ForEach(store.eventLog.prefix(5)) { event in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(event.title)
                                        .font(.caption.weight(.semibold))
                                    Spacer()
                                    Text(LatencyFormatter.relativeTime(event.timestamp))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(event.detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if store.ipHistory.isEmpty && store.eventLog.isEmpty {
                        Text("Refresh connection info or run a test to record history.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 6)
            }
            .font(.caption.weight(.semibold))
            .tint(.secondary)
        }
        .glassCard()
    }

    private func copyableRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .monospaced).weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if value != "—" {
                Button {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = value
                    #endif
                    withAnimation {
                        copiedLabel = label
                    }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation {
                            if copiedLabel == label { copiedLabel = nil }
                        }
                    }
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Copy \(label)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
