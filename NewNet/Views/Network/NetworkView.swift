import Charts
import SwiftUI

public struct NetworkView: View {
    @Environment(SharedStore.self) private var store
    @Environment(SpeedTestService.self) private var speedTest
    @Environment(ConnectionInfoProvider.self) private var connectionProvider
    @Environment(LiveSpeedSampler.self) private var liveSampler
    @Environment(KeepAwakeManager.self) private var keepAwake
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    speedTestHeroCard
                    liveSpeedAndCycleCard
                    ConnectionCardView()
                    keepAwakeCard
                    if !store.speedTestHistory.isEmpty {
                        speedTestHistoryCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(NewNetTheme.screenBackground(for: colorScheme))
            .navigationTitle("NewNet")
            .task {
                if connectionProvider.snapshot.publicIP == nil {
                    await connectionProvider.refresh(checkCaptivePortal: true)
                }
            }
            .refreshable {
                await connectionProvider.refresh(checkCaptivePortal: true)
            }
        }
    }

    // MARK: - Hero Speed Test Card

    private var speedTestHeroCard: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speed Test")
                        .font(.title3.weight(.bold))
                    Text(speedTestSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let result = speedTest.lastResult {
                    ShareLink(item: result.shareSummary) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            // Animated Arc Gauge
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(Color.primary.opacity(0.10), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(90))

                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.70 * gaugeFraction)
                    .stroke(
                        AngularGradient(
                            colors: [.accentColor.opacity(0.7), .accentColor, .cyan],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .animation(.easeOut(duration: 0.28), value: gaugeFraction)

                VStack(spacing: 4) {
                    Text(gaugeHeadlineNumber)
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(speedTest.isRunning ? "Mbps • \(speedTest.phase.label)" : "Mbps")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if speedTest.bufferbloatGrade != .unknown {
                        StatusPill(
                            "Bufferbloat \(speedTest.bufferbloatGrade.rawValue)",
                            systemImage: "waveform.path.ecg",
                            color: NewNetTheme.gradeColor(speedTest.bufferbloatGrade)
                        )
                        .padding(.top, 2)
                    }
                }
            }
            .frame(height: 196)
            .padding(.top, 4)

            // Live Throughput Sparkline (Swift Charts)
            let activeSamples = speedTest.phase == .upload ? speedTest.uploadSamples : speedTest.downloadSamples
            if !activeSamples.isEmpty {
                Chart(activeSamples) { sample in
                    AreaMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Mbps", sample.megabitsPerSecond)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.accentColor.opacity(0.35), .accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Mbps", sample.megabitsPerSecond)
                    )
                    .foregroundStyle(sample.isUpload ? Color.purple : Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) {
                        AxisValueLabel()
                            .font(.caption2)
                    }
                }
                .frame(height: 82)
            }

            // Telemetry Grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                MetricTile(
                    title: "Download",
                    value: SpeedFormatter.mbpsString(speedTest.downloadMegabitsPerSecond ?? speedTest.lastResult?.downloadMegabitsPerSecond ?? 0),
                    subtitle: speedTest.loadedDownloadPingMilliseconds.map { "Loaded \(LatencyFormatter.milliseconds($0))" },
                    tint: .accentColor
                )
                MetricTile(
                    title: "Upload",
                    value: SpeedFormatter.mbpsString(speedTest.uploadMegabitsPerSecond ?? speedTest.lastResult?.uploadMegabitsPerSecond ?? 0),
                    subtitle: speedTest.loadedUploadPingMilliseconds.map { "Loaded \(LatencyFormatter.milliseconds($0))" },
                    tint: .purple
                )
                MetricTile(
                    title: "Idle Ping",
                    value: LatencyFormatter.milliseconds(speedTest.pingMilliseconds ?? speedTest.lastResult?.pingMilliseconds),
                    subtitle: "Median HTTPS RTT"
                )
                MetricTile(
                    title: "Jitter",
                    value: LatencyFormatter.milliseconds(speedTest.jitterMilliseconds ?? speedTest.lastResult?.jitterMilliseconds),
                    subtitle: speedTest.usedFallback ? "Hetzner fallback" : (speedTest.serverCode.map { "Cloudflare \($0)" } ?? "Cloudflare Edge")
                )
            }

            if let error = speedTest.errorMessage, speedTest.phase == .failed {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button {
                if speedTest.isRunning {
                    speedTest.cancel()
                } else {
                    speedTest.start(connectionType: connectionProvider.snapshot.transport.rawValue)
                }
            } label: {
                HStack {
                    Image(systemName: speedTest.isRunning ? "stop.fill" : "bolt.fill")
                    Text(speedTest.isRunning ? "Cancel Test" : "Run Speed Test")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(speedTest.isRunning ? .red : .accentColor)
            .controlSize(.large)
        }
        .glassCard(cornerRadius: 24, padding: 18)
    }

    private var speedTestSubtitle: String {
        if speedTest.isRunning {
            return "4-stream HTTPS • \(Int(speedTest.progress * 100))%"
        }
        if let last = speedTest.lastResult {
            return "Last: \(last.serverDescription) • \(LatencyFormatter.relativeTime(last.date))"
        }
        return "4-stream Cloudflare HTTPS • Zero tracking"
    }

    private var gaugeFraction: Double {
        if speedTest.isRunning {
            return min(max(speedTest.progress, 0.04), 1.0)
        }
        if let down = speedTest.lastResult?.downloadMegabitsPerSecond {
            return min(down / 500.0, 1.0)
        }
        return 0
    }

    private var gaugeHeadlineNumber: String {
        if speedTest.isRunning {
            return speedTest.phase == .ping
                ? (speedTest.pingMilliseconds.map { String(format: "%.0f", $0) } ?? "…")
                : SpeedFormatter.mbpsNumber(speedTest.liveMbps)
        }
        if let down = speedTest.lastResult?.downloadMegabitsPerSecond {
            return SpeedFormatter.mbpsNumber(down)
        }
        return "0"
    }

    // MARK: - Live Foreground Speed & Data Cycle Card

    private var liveSpeedAndCycleCard: some View {
        let cycle = store.dataCycle

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(
                title: "Live Traffic & Cycle",
                systemImage: "arrow.up.arrow.down",
                trailing: AnyView(
                    Toggle("Live", isOn: Binding(
                        get: { liveSampler.isSampling },
                        set: { enabled in
                            if enabled { liveSampler.start() } else { liveSampler.stop() }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                )
            )

            HStack(spacing: 8) {
                MetricTile(
                    title: "Live Down",
                    value: SpeedFormatter.liveRate(bytesPerSecond: liveSampler.downloadBytesPerSecond),
                    tint: .accentColor
                )
                MetricTile(
                    title: "Live Up",
                    value: SpeedFormatter.liveRate(bytesPerSecond: liveSampler.uploadBytesPerSecond),
                    tint: .purple
                )
            }

            if !liveSampler.recentSamples.isEmpty && liveSampler.isSampling {
                Chart(liveSampler.recentSamples) { sample in
                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Mbps", sample.megabitsPerSecond)
                    )
                    .foregroundStyle(Color.accentColor)
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 44)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Cellular Cycle")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text("\(ByteFormatter.format(cycle.cellularTrackedBytes)) / \(ByteFormatter.format(cycle.monthlyCapBytes))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: cycle.capProgress)
                    .tint(cycle.capProgress > 0.85 ? .red : .accentColor)
                HStack {
                    Text("Wi-Fi tracked: \(ByteFormatter.format(cycle.wifiCycleBytes))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Foreground only")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .glassCard()
    }

    // MARK: - Keep Awake Card

    private var keepAwakeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(
                title: "Keep Awake",
                systemImage: keepAwake.isActive ? "sun.max.fill" : "moon.zzz",
                trailing: AnyView(
                    Group {
                        if let remaining = keepAwake.remainingSeconds {
                            StatusPill(LatencyFormatter.countdown(remaining), systemImage: "timer", color: .orange)
                        } else if keepAwake.isActive {
                            StatusPill("Always On", systemImage: "infinity", color: .orange)
                        } else {
                            StatusPill("Off", color: .secondary)
                        }
                    }
                )
            )

            Text("Keeps the screen awake while NewNet is open in the foreground.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(KeepAwakePreset.allCases) { preset in
                        let selected = keepAwake.activePreset == preset
                        Button(preset.label) {
                            keepAwake.setPreset(preset)
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .background(
                            selected ? Color.orange : Color.primary.opacity(0.08),
                            in: Capsule()
                        )
                    }
                }
            }
        }
        .glassCard()
    }

    // MARK: - History Card

    private var speedTestHistoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(
                title: "Recent Tests",
                systemImage: "clock.arrow.circlepath",
                trailing: AnyView(
                    Text("Last \(store.speedTestHistory.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                )
            )

            ForEach(store.speedTestHistory.prefix(10)) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(SpeedFormatter.mbpsString(item.downloadMegabitsPerSecond)) ↓  \(SpeedFormatter.mbpsString(item.uploadMegabitsPerSecond)) ↑")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text("\(LatencyFormatter.milliseconds(item.pingMilliseconds)) • \(item.serverDescription) • \(LatencyFormatter.relativeTime(item.date))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    StatusPill(
                        item.bufferbloatGrade.rawValue,
                        color: NewNetTheme.gradeColor(item.bufferbloatGrade)
                    )
                }
                .padding(.vertical, 4)
                if item.id != store.speedTestHistory.prefix(10).last?.id {
                    Divider()
                }
            }
        }
        .glassCard()
    }
}
