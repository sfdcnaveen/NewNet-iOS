import AppIntents
import SwiftUI
import WidgetKit

struct DataUsageWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct DataUsageWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> DataUsageWidgetEntry {
        DataUsageWidgetEntry(date: Date(), snapshot: WidgetSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (DataUsageWidgetEntry) -> Void) {
        completion(DataUsageWidgetEntry(date: Date(), snapshot: SharedStore.loadWidgetSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DataUsageWidgetEntry>) -> Void) {
        let entry = DataUsageWidgetEntry(date: Date(), snapshot: SharedStore.loadWidgetSnapshot())
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct DataUsageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DataUsageWidgetEntry

    private var cycle: DataUsageCycle { entry.snapshot.dataCycle }

    var body: some View {
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "chart.bar.fill")
                        .foregroundStyle(.tint)
                    Text("Cycle")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Button(intent: RefreshDataIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(ByteFormatter.format(cycle.cellularTrackedBytes))
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
                ProgressView(value: cycle.capProgress)
                    .tint(cycle.capProgress > 0.85 ? .red : .accentColor)
                Text("of \(ByteFormatter.format(cycle.monthlyCapBytes))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .widgetURL(URL(string: "newnet://network"))
        default:
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Data Cycle", systemImage: "chart.bar.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tint)
                    Text("\(ByteFormatter.format(cycle.cellularTrackedBytes)) / \(ByteFormatter.format(cycle.monthlyCapBytes))")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                    ProgressView(value: cycle.capProgress)
                        .tint(cycle.capProgress > 0.85 ? .red : .accentColor)
                    Text("Wi-Fi: \(ByteFormatter.format(cycle.wifiCycleBytes))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Divider()
                Link(destination: URL(string: "newnet://keepawake")!) {
                    VStack(spacing: 6) {
                        Image(systemName: entry.snapshot.keepAwakeActive ? "sun.max.fill" : "moon.zzz")
                            .font(.title2)
                            .foregroundStyle(entry.snapshot.keepAwakeActive ? .orange : .secondary)
                        Text("Keep Awake")
                            .font(.caption2.weight(.semibold))
                        Text(entry.snapshot.keepAwakeLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct DataUsageWidget: Widget {
    let kind: String = "DataUsageWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DataUsageWidgetProvider()) { entry in
            DataUsageWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Data Cycle & Awake")
        .description("Tracks foreground cellular/Wi-Fi cycle usage with a Keep Awake shortcut.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
