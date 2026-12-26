import AppIntents
import SwiftUI
import WidgetKit

struct SpeedTestWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SpeedTestWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> SpeedTestWidgetEntry {
        SpeedTestWidgetEntry(
            date: Date(),
            snapshot: WidgetSnapshot(
                connection: .placeholder,
                lastSpeedTest: SpeedTestResult(
                    pingMilliseconds: 18.4,
                    jitterMilliseconds: 1.8,
                    downloadMegabitsPerSecond: 312,
                    uploadMegabitsPerSecond: 84,
                    serverDescription: "Edge (MAA)",
                    connectionType: "Wi-Fi"
                )
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SpeedTestWidgetEntry) -> Void) {
        completion(SpeedTestWidgetEntry(date: Date(), snapshot: SharedStore.loadWidgetSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SpeedTestWidgetEntry>) -> Void) {
        let entry = SpeedTestWidgetEntry(date: Date(), snapshot: SharedStore.loadWidgetSnapshot())
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct SpeedTestWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SpeedTestWidgetEntry

    private var last: SpeedTestResult? { entry.snapshot.lastSpeedTest }
    private var isRunning: Bool { entry.snapshot.isWidgetSpeedTestRunning }
    private var errorText: String? { entry.snapshot.widgetSpeedTestError }

    private var transportLabel: String {
        if let type = last?.connectionType, !type.isEmpty, type != "Unknown" {
            return type
        }
        return entry.snapshot.connection.transport.rawValue
    }

    private var transportIcon: String {
        switch transportLabel.lowercased() {
        case "wi-fi", "wifi": return "wifi"
        case "cellular": return "antenna.radiowaves.left.and.right"
        case "ethernet": return "cable.connector"
        default: return "network"
        }
    }

    private var gaugeFraction: Double {
        guard let down = last?.downloadMegabitsPerSecond else { return 0 }
        return min(max(down / 500.0, 0.04), 1.0)
    }

    private var timestampText: String {
        guard let last else { return "No test yet" }
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: last.date)
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Button(intent: RunSpeedTestIntent()) {
                ZStack {
                    AccessoryWidgetBackground()
                    Circle()
                        .trim(from: 0.15, to: 0.85)
                        .stroke(Color.primary.opacity(0.22), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(90))
                        .padding(4)
                    Circle()
                        .trim(from: 0.15, to: 0.15 + 0.70 * gaugeFraction)
                        .stroke(Color.primary, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(90))
                        .padding(4)
                    if isRunning {
                        ProgressView()
                    } else if let last {
                        Text(SpeedFormatter.mbpsNumber(last.downloadMegabitsPerSecond))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                    } else {
                        Image(systemName: "play.fill")
                            .font(.caption)
                    }
                }
            }
            .buttonStyle(.plain)
            .widgetAccentable()
            .accessibilityLabel("Run speed test")

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: transportIcon)
                        .font(.caption2)
                    Text(transportLabel)
                        .font(.caption2.weight(.semibold))
                    Spacer()
                    if isRunning {
                        Text("Testing…")
                            .font(.caption2)
                    }
                }
                if let last {
                    Text("↓ \(SpeedFormatter.mbpsNumber(last.downloadMegabitsPerSecond))  ↑ \(SpeedFormatter.mbpsNumber(last.uploadMegabitsPerSecond)) Mbps")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .lineLimit(1)
                    Text("\(LatencyFormatter.milliseconds(last.pingMilliseconds)) • Jitter \(LatencyFormatter.milliseconds(last.jitterMilliseconds))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Tap to test")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

        case .accessoryInline:
            if isRunning {
                Label("Testing speed…", systemImage: "speedometer")
            } else if let last {
                Label("\(SpeedFormatter.mbpsNumber(last.downloadMegabitsPerSecond)) ↓ • \(LatencyFormatter.milliseconds(last.pingMilliseconds))", systemImage: transportIcon)
            } else {
                Label("Speed Test", systemImage: "speedometer")
            }

        case .systemSmall:
            VStack(alignment: .leading, spacing: 0) {
                // Header: transport icon/label + accent Run button
                HStack(spacing: 4) {
                    Image(systemName: transportIcon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .widgetAccentable()
                    Text(transportLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    runButton(size: 26, iconSize: 10)
                }

                Spacer(minLength: 4)

                if isRunning {
                    Text("Testing…")
                        .font(.headline.weight(.semibold))
                        .widgetAccentable()
                } else if let last {
                    // Hero Download
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(SpeedFormatter.mbpsNumber(last.downloadMegabitsPerSecond))
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .widgetAccentable()
                        Text("Mbps")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    // Upload + Ping + Jitter compact stack
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("↑ \(SpeedFormatter.mbpsString(last.uploadMegabitsPerSecond))")
                                .font(.caption2.monospacedDigit().weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        HStack(spacing: 6) {
                            Text("Ping \(LatencyFormatter.milliseconds(last.pingMilliseconds))")
                            Text("Jit \(LatencyFormatter.milliseconds(last.jitterMilliseconds))")
                        }
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }
                    .padding(.top, 4)
                } else {
                    Text(errorText ?? "Tap ▶ to test")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .widgetURL(URL(string: "newnet://network"))

        default:
            // Medium Widget — polished balanced layout inspired by native telemetry widgets
            VStack(spacing: 0) {
                // Top metadata bar
                HStack(spacing: 6) {
                    Image(systemName: transportIcon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .widgetAccentable()
                    Text(transportLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    if let errorText {
                        Text(errorText)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.orange)
                    } else if !isRunning {
                        Text(timestampText)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                            )
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 14) {
                    // Left compact arc gauge (Download hero)
                    ZStack {
                        Circle()
                            .trim(from: 0.15, to: 0.85)
                            .stroke(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(90))
                        Circle()
                            .trim(from: 0.15, to: 0.15 + 0.70 * gaugeFraction)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(90))
                            .widgetAccentable()
                        VStack(spacing: 0) {
                            if isRunning {
                                ProgressView()
                            } else if let last {
                                Text(SpeedFormatter.mbpsNumber(last.downloadMegabitsPerSecond))
                                    .font(.system(.title3, design: .rounded).weight(.bold))
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.65)
                                    .lineLimit(1)
                                Text("Mbps")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                            } else {
                                Image(systemName: "speedometer")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                    .frame(width: 86, height: 86)

                    // Center 2x2 crisp metrics grid (Download, Upload, Ping, Jitter)
                    if let last, !isRunning {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 12) {
                                widgetMetric(icon: "arrow.down", label: "Download", value: SpeedFormatter.mbpsString(last.downloadMegabitsPerSecond))
                                widgetMetric(icon: "arrow.up", label: "Upload", value: SpeedFormatter.mbpsString(last.uploadMegabitsPerSecond))
                            }
                            HStack(alignment: .top, spacing: 12) {
                                widgetMetric(icon: nil, label: "Ping", value: LatencyFormatter.milliseconds(last.pingMilliseconds))
                                widgetMetric(icon: nil, label: "Jitter", value: LatencyFormatter.milliseconds(last.jitterMilliseconds))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else if isRunning {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Testing speed…")
                                .font(.subheadline.weight(.semibold))
                            Text("Updating when finished")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("No speed test yet")
                                .font(.subheadline.weight(.semibold))
                            Text("Tap play to test now")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Far-right Run button
                    runButton(size: 36, iconSize: 13)
                }

                Spacer(minLength: 2)
            }
            .widgetURL(URL(string: "newnet://network"))
        }
    }

    private func runButton(size: CGFloat, iconSize: CGFloat) -> some View {
        Button(intent: RunSpeedTestIntent()) {
            ZStack {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: size, height: size)
                if isRunning {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.72)
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: iconSize, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: 0.8)
                }
            }
        }
        .buttonStyle(.plain)
        .widgetAccentable()
        .accessibilityLabel(isRunning ? "Speed test running" : "Run speed test")
    }

    private func widgetMetric(icon: String?, label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SpeedTestWidget: Widget {
    let kind: String = "SpeedTestWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpeedTestWidgetProvider()) { entry in
            SpeedTestWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Speed Test")
        .description("Shows your latest download, upload, ping, jitter, and Wi-Fi/Cellular status.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}
