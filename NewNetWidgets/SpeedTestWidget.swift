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
                lastSpeedTest: SpeedTestResult(
                    pingMilliseconds: 18,
                    jitterMilliseconds: 2.1,
                    downloadMegabitsPerSecond: 312,
                    uploadMegabitsPerSecond: 84,
                    serverDescription: "Cloudflare (SJC)",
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

    var body: some View {
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "bolt.fill")
                        .foregroundStyle(.tint)
                    Text("Speed")
                        .font(.caption.weight(.bold))
                    Spacer()
                }
                Spacer()
                if let last {
                    Text("\(SpeedFormatter.mbpsNumber(last.downloadMegabitsPerSecond))")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("Mbps ↓  •  \(SpeedFormatter.mbpsNumber(last.uploadMegabitsPerSecond)) ↑")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text(LatencyFormatter.milliseconds(last.pingMilliseconds))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Text("No test yet")
                        .font(.caption.weight(.semibold))
                    Text("Tap to run")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .widgetURL(URL(string: "newnet://speedtest"))
        default:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Last Speed Test", systemImage: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tint)
                    if let last {
                        Text(SpeedFormatter.mbpsString(last.downloadMegabitsPerSecond))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                        Text("Up: \(SpeedFormatter.mbpsString(last.uploadMegabitsPerSecond))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Text("\(last.serverDescription) • \(LatencyFormatter.milliseconds(last.pingMilliseconds))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Run your first speed test")
                            .font(.subheadline.weight(.semibold))
                        Text("Tap to start a 4-stream HTTPS test")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                VStack(spacing: 4) {
                    Image(systemName: "play.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                    Text("Run")
                        .font(.caption2.weight(.semibold))
                }
            }
            .widgetURL(URL(string: "newnet://speedtest"))
        }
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
        .description("Shows your last Download, Upload, and Ping with one-tap test launch.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
