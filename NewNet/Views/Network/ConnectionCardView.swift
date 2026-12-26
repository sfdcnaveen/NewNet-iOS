import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct ConnectionCardView: View {
    @Environment(SharedStore.self) private var store
    @Environment(ConnectionInfoProvider.self) private var connectionProvider
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var copiedLabel: String?
    @State private var copyTrigger = 0

    public init() {}

    private var accent: Color { store.accentTheme.color }

    public var body: some View {
        let snapshot = connectionProvider.snapshot

        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.md) {
            // Header
            HStack(alignment: .center, spacing: NewNetLayout.Spacing.sm) {
                VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                    Text("Connection")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(connectionMetaSummary(snapshot))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: NewNetLayout.Spacing.xs)
                AccentCircleButton(
                    systemImage: "arrow.clockwise",
                    accent: accent,
                    isLoading: connectionProvider.isRefreshing,
                    yOpticalOffset: -0.5
                ) {
                    Task { await connectionProvider.refresh(checkCaptivePortal: false) }
                }
                .accessibilityLabel("Refresh connection info")
            }

            // Highlighted Public IP Block (clean tonal inset, zero divider lines)
            publicIPBlock(snapshot.publicIP ?? "—")

            // Clean 2-column borderless metadata grid
            MetricGrid {
                copyableStatTile(label: "Local IPv4", value: snapshot.localCIDR ?? snapshot.localIPv4 ?? "—")
                if let ipv6 = snapshot.localIPv6 {
                    copyableStatTile(label: "Local IPv6", value: ipv6)
                }
                MetricTile(
                    title: "Interface",
                    value: snapshot.interfaceName,
                    subtitle: snapshot.isConstrained ? "Low Data" : (snapshot.isExpensive ? "Metered" : "Standard")
                )
                MetricTile(
                    title: "Edge",
                    value: snapshot.colo ?? "—",
                    subtitle: [snapshot.locationCode, snapshot.tlsVersion]
                        .compactMap { $0 }
                        .joined(separator: " • ")
                        .nilIfEmpty
                )
            }

            if let error = connectionProvider.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let copiedLabel {
                Label("Copied \(copiedLabel)", systemImage: "checkmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .surfaceCard()
        .sensoryFeedback(.success, trigger: copyTrigger)
    }

    private func connectionMetaSummary(_ snapshot: ConnectionSnapshot) -> String {
        var parts = [snapshot.transport.rawValue]
        if snapshot.isVPNActive {
            parts.append("VPN")
        }
        if !snapshot.isConnected {
            parts.append("Disconnected")
        }
        return parts.joined(separator: " • ")
    }

    @ViewBuilder
    private func publicIPBlock(_ value: String) -> some View {
        let canCopy = value != "—"
        let block = HStack(alignment: .center, spacing: NewNetLayout.Spacing.sm) {
            VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                Text("Public IP")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(dynamicTypeSize.isAccessibilitySize ? .headline.monospaced() : .title3.monospaced().weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    .truncationMode(.middle)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: NewNetLayout.Spacing.xs)
            if canCopy {
                Image(systemName: "doc.on.doc")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, NewNetLayout.Spacing.md)
        .padding(.vertical, NewNetLayout.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(.tertiarySystemFill),
            in: RoundedRectangle(cornerRadius: NewNetLayout.Radius.inner, style: .continuous)
        )

        if canCopy {
            Button {
                copyValue(value, label: "Public IP")
            } label: {
                block
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Public IP, \(value)")
            .accessibilityHint("Double-tap to copy to clipboard")
        } else {
            block
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Public IP")
                .accessibilityValue("Not available")
        }
    }

    @ViewBuilder
    private func copyableStatTile(label: String, value: String) -> some View {
        let canCopy = value != "—"
        let tile = VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
            HStack(spacing: NewNetLayout.Spacing.xxs) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if canCopy {
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            Text(value)
                .font(.subheadline.monospaced().weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .truncationMode(.middle)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, NewNetLayout.Spacing.xs)
        .contentShape(Rectangle())

        if canCopy {
            Button {
                copyValue(value, label: label)
            } label: {
                tile
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label), \(value)")
            .accessibilityHint("Double-tap to copy to clipboard")
        } else {
            tile
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue("Not available")
        }
    }

    private func copyValue(_ value: String, label: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        UIAccessibility.post(notification: .announcement, argument: "Copied \(label)")
        #endif
        copyTrigger += 1
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            copiedLabel = label
        }
        Task {
            try? await Task.sleep(for: .seconds(2.0))
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                if copiedLabel == label { copiedLabel = nil }
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
