import AppIntents
import SwiftUI
import WidgetKit

struct ConnectionWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct ConnectionWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ConnectionWidgetEntry {
        ConnectionWidgetEntry(
            date: Date(),
            snapshot: WidgetSnapshot(connection: .placeholder)
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ConnectionWidgetEntry) -> Void) {
        completion(ConnectionWidgetEntry(date: Date(), snapshot: SharedStore.loadWidgetSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ConnectionWidgetEntry>) -> Void) {
        let entry = ConnectionWidgetEntry(date: Date(), snapshot: SharedStore.loadWidgetSnapshot())
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct ConnectionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ConnectionWidgetEntry

    private var connection: ConnectionSnapshot { entry.snapshot.connection }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: connection.transport.systemImage)
                    .font(.title3.weight(.semibold))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(connection.transport.rawValue, systemImage: connection.transport.systemImage)
                    .font(.caption.weight(.bold))
                Text(connection.publicIP ?? "No IP yet")
                    .font(.caption2.monospaced())
                    .lineLimit(1)
                if let colo = connection.colo {
                    Text("Edge \(colo)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        case .accessoryInline:
            Label("\(connection.transport.rawValue) • \(connection.publicIP ?? "—")", systemImage: connection.transport.systemImage)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: connection.transport.systemImage)
                        .foregroundStyle(.tint)
                    Text(connection.transport.rawValue)
                        .font(.caption.weight(.bold))
                    Spacer()
                    Button(intent: RefreshConnectionIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(connection.publicIP ?? "Tap to open")
                    .font(.caption.monospaced().weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(connection.localCIDR ?? connection.localIPv4 ?? "Local IP —")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(connection.colo.map { "PoP: \($0)" } ?? connection.captivePortal.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .widgetURL(URL(string: "newnet://network"))
        default:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: connection.transport.systemImage)
                            .foregroundStyle(.tint)
                        Text(connection.transport.rawValue)
                            .font(.subheadline.weight(.bold))
                        if connection.isVPNActive {
                            Text("VPN")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.purple.opacity(0.2), in: Capsule())
                        }
                    }
                    Text("Public: \(connection.publicIP ?? "—")")
                        .font(.caption.monospaced())
                        .lineLimit(1)
                    Text("Local: \(connection.localCIDR ?? connection.localIPv4 ?? "—")")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(connection.captivePortal.rawValue)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(connection.captivePortal == .open ? .green : .secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Button(intent: RefreshConnectionIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .padding(6)
                            .background(.quaternary, in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if let colo = connection.colo {
                        Text(colo)
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                        Text("Edge PoP")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .widgetURL(URL(string: "newnet://network"))
        }
    }
}

struct ConnectionWidget: Widget {
    let kind: String = "ConnectionWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ConnectionWidgetProvider()) { entry in
            ConnectionWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Connection")
        .description("Shows your active transport, public IP, local IP, and edge PoP.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}
