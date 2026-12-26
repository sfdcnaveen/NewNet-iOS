import Charts
import SwiftUI

public struct NetworkView: View {
    @Environment(SharedStore.self) private var store
    @Environment(SpeedTestService.self) private var speedTest
    @Environment(ConnectionInfoProvider.self) private var connectionProvider
    @Environment(LiveSpeedSampler.self) private var liveSampler
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ScaledMetric(relativeTo: .largeTitle) private var gaugeValueSize: CGFloat = 42
    @ScaledMetric(relativeTo: .largeTitle) private var gaugeHeight: CGFloat = 196

    @State private var showBufferbloatInfo = false
    @State private var storyResult: SpeedTestResult?

    public init() {}

    private var accent: Color { store.accentTheme.color }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: NewNetLayout.Spacing.md) {
                    // Natural scrolling header — no pinned centered title bar or hard divider on scroll
                    HStack {
                        Text("NewNet")
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(.primary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                    }
                    .padding(.top, NewNetLayout.Spacing.xs)

                    speedTestHeroCard

                    if horizontalSizeClass == .regular {
                        HStack(alignment: .top, spacing: NewNetLayout.Spacing.md) {
                            liveTrafficCard
                            ConnectionCardView()
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        liveTrafficCard
                        ConnectionCardView()
                    }
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? NewNetLayout.Width.twoColumnMax : .infinity)
                .padding(.horizontal, NewNetLayout.horizontalPadding(for: horizontalSizeClass))
                .padding(.bottom, NewNetLayout.Spacing.md)
                .frame(maxWidth: .infinity)
            }
            .background(NewNetTheme.screenBackground)
            .overlay(alignment: .top) {
                GeometryReader { geo in
                    let fadeHeight = geo.safeAreaInsets.top + 36
                    LinearGradient(
                        stops: [
                            .init(color: NewNetTheme.screenBackground, location: 0.0),
                            .init(color: NewNetTheme.screenBackground.opacity(0.92), location: 0.45),
                            .init(color: NewNetTheme.screenBackground.opacity(0.0), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: fadeHeight)
                    .ignoresSafeArea(edges: .top)
                }
                .allowsHitTesting(false)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.success, trigger: speedTest.lastResult?.id)
            .task {
                if connectionProvider.snapshot.publicIP == nil {
                    await connectionProvider.refresh(checkCaptivePortal: false)
                }
            }
            .refreshable {
                await connectionProvider.refresh(checkCaptivePortal: false)
            }
            .sheet(item: $storyResult) { result in
                ShareStorySheet(result: result)
            }
        }
    }

    // MARK: - Hero Speed Test Card

    private var speedTestHeroCard: some View {
        VStack(spacing: NewNetLayout.Spacing.md) {
            HStack(alignment: .center, spacing: NewNetLayout.Spacing.sm) {
                VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                    Text("Speed Test")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle = speedTestSubtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: NewNetLayout.Spacing.xs)
                if let result = speedTest.lastResult {
                    AccentCircleButton(
                        systemImage: "square.and.arrow.up",
                        accent: accent,
                        yOpticalOffset: -1.5
                    ) {
                        storyResult = result
                    }
                    .accessibilityLabel("Share speed test result")
                }
            }

            // Clean Native Arc Gauge
            let clampedValueSize = min(gaugeValueSize, 56)
            let clampedGaugeHeight = min(max(gaugeHeight, 188), 240)

            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(
                        Color(.tertiarySystemFill),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))

                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.70 * gaugeFraction)
                    .stroke(
                        accent,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: gaugeFraction)

                VStack(spacing: NewNetLayout.Spacing.xxs) {
                    Text(gaugeHeadlineNumber)
                        .font(.system(size: clampedValueSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                    Text(speedTest.isRunning ? "Mbps • \(speedTest.phase.label)" : "Mbps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if speedTest.bufferbloatGrade != .unknown {
                        Button {
                            showBufferbloatInfo = true
                        } label: {
                            HStack(spacing: NewNetLayout.Spacing.xxs) {
                                Text("Bufferbloat \(speedTest.bufferbloatGrade.rawValue)")
                                Image(systemName: "info.circle")
                                    .accessibilityHidden(true)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, NewNetLayout.Spacing.xxs)
                        .popover(isPresented: $showBufferbloatInfo) {
                            bufferbloatPopover
                        }
                        .accessibilityLabel("Bufferbloat grade \(speedTest.bufferbloatGrade.rawValue). Tap to learn more.")
                    }
                }
                .padding(.horizontal, NewNetLayout.Spacing.xl)
            }
            .frame(height: clampedGaugeHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Speed test gauge")
            .accessibilityValue(gaugeAccessibilityValue)

            // Live Throughput Sparkline (Swift Charts — single accent hue)
            let activeSamples = speedTest.phase == .upload ? speedTest.uploadSamples : speedTest.downloadSamples
            if !activeSamples.isEmpty {
                Chart(activeSamples) { sample in
                    AreaMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Mbps", sample.megabitsPerSecond)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accent.opacity(0.22), accent.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Mbps", sample.megabitsPerSecond)
                    )
                    .foregroundStyle(accent)
                    .lineStyle(
                        sample.isUpload
                            ? StrokeStyle(lineWidth: 2, dash: [4, 3])
                            : StrokeStyle(lineWidth: 2)
                    )
                }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) {
                        AxisValueLabel()
                            .font(.caption2)
                    }
                }
                .frame(height: 80)
                .accessibilityLabel(speedTest.phase == .upload ? "Live upload throughput chart" : "Live download throughput chart")
                .accessibilityValue(activeSamples.last.map { SpeedFormatter.mbpsString($0.megabitsPerSecond) } ?? "No samples")
            }

            Divider()

            // Flat native stat grid
            MetricGrid {
                MetricTile(
                    title: "Download",
                    value: SpeedFormatter.mbpsString(speedTest.downloadMegabitsPerSecond ?? speedTest.lastResult?.downloadMegabitsPerSecond ?? 0),
                    subtitle: (speedTest.loadedDownloadPingMilliseconds ?? speedTest.lastResult?.loadedDownloadPingMilliseconds).map { "Load ping \(LatencyFormatter.milliseconds($0))" }
                )
                MetricTile(
                    title: "Upload",
                    value: SpeedFormatter.mbpsString(speedTest.uploadMegabitsPerSecond ?? speedTest.lastResult?.uploadMegabitsPerSecond ?? 0),
                    subtitle: (speedTest.loadedUploadPingMilliseconds ?? speedTest.lastResult?.loadedUploadPingMilliseconds).map { "Load ping \(LatencyFormatter.milliseconds($0))" }
                )
                MetricTile(
                    title: "Ping",
                    value: LatencyFormatter.milliseconds(speedTest.pingMilliseconds ?? speedTest.lastResult?.pingMilliseconds)
                )
                MetricTile(
                    title: "Jitter",
                    value: LatencyFormatter.milliseconds(speedTest.jitterMilliseconds ?? speedTest.lastResult?.jitterMilliseconds),
                    subtitle: activeServerCode.map { "Edge: \($0)" }
                )
            }

            if let error = speedTest.errorMessage, speedTest.phase == .failed {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: NewNetLayout.Spacing.sm) {
                if !speedTest.isRunning && hasSpeedTestData {
                    Button {
                        speedTest.reset()
                    } label: {
                        Text("Reset")
                            .fontWeight(.semibold)
                            .frame(minWidth: 76, minHeight: NewNetLayout.HitTarget.minimum - NewNetLayout.Spacing.md)
                    }
                    .buttonStyle(.bordered)
                    .tint(.primary)
                    .controlSize(.large)
                    .accessibilityLabel("Reset speed test results")
                }

                Button {
                    if speedTest.isRunning {
                        speedTest.cancel()
                    } else {
                        speedTest.start(connectionType: connectionProvider.snapshot.transport.rawValue)
                    }
                } label: {
                    Text(speedTest.isRunning ? "Cancel Test" : "Run Speed Test")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: NewNetLayout.HitTarget.minimum - NewNetLayout.Spacing.md)
                }
                .buttonStyle(.borderedProminent)
                .tint(speedTest.isRunning ? Color.red : accent)
                .controlSize(.large)
            }
        }
        .surfaceCard(cornerRadius: NewNetLayout.Radius.hero, padding: NewNetLayout.Spacing.lg)
    }

    private var bufferbloatPopover: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xs) {
            Text("What is Bufferbloat?")
                .font(.headline)
            Text("Measures how much your ping spikes while downloading or uploading heavily (which causes video call lag or gaming spikes).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Divider()
            VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                Text("A+ / A — Excellent (< 30 ms spike)")
                Text("B — Good (< 60 ms spike)")
                Text("C — Noticeable lag (< 200 ms spike)")
                Text("D — Heavy spikes (< 400 ms spike)")
                Text("F — Severe lag (400+ ms spike)")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(NewNetLayout.Spacing.md)
        .frame(maxWidth: 300, alignment: .leading)
        .presentationCompactAdaptation(.popover)
    }

    private var hasSpeedTestData: Bool {
        speedTest.lastResult != nil
            || speedTest.downloadMegabitsPerSecond != nil
            || speedTest.uploadMegabitsPerSecond != nil
            || speedTest.pingMilliseconds != nil
            || speedTest.errorMessage != nil
    }

    private var activeServerCode: String? {
        if let live = speedTest.serverCode, !live.isEmpty {
            return live
        }
        return speedTest.lastResult?.serverCodeLabel
    }

    private var speedTestSubtitle: String? {
        if speedTest.isRunning {
            return "Testing… \(Int(speedTest.progress * 100))%"
        }
        if let last = speedTest.lastResult {
            return "100% • \(LatencyFormatter.relativeTime(last.date))"
        }
        return nil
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

    private var gaugeAccessibilityValue: String {
        var parts = ["\(gaugeHeadlineNumber) megabits per second"]
        if speedTest.isRunning {
            parts.append(speedTest.phase.label)
        }
        if speedTest.bufferbloatGrade != .unknown {
            parts.append("Bufferbloat grade \(speedTest.bufferbloatGrade.rawValue)")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - Live Foreground Traffic Card

    private var liveTrafficCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "Live Traffic") {
                Toggle("Live traffic sampling", isOn: Binding(
                    get: { liveSampler.isSampling },
                    set: { enabled in
                        if enabled { liveSampler.start() } else { liveSampler.stop() }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(accent)
            }

            MetricGrid {
                MetricTile(
                    title: "Download",
                    value: SpeedFormatter.liveRate(bytesPerSecond: liveSampler.downloadBytesPerSecond)
                )
                MetricTile(
                    title: "Upload",
                    value: SpeedFormatter.liveRate(bytesPerSecond: liveSampler.uploadBytesPerSecond)
                )
            }

            if !liveSampler.recentSamples.isEmpty && liveSampler.isSampling {
                let latestX = liveSampler.recentSamples.last?.elapsedSeconds ?? 40
                let windowStart = max(0, latestX - 40)
                let windowEnd = max(windowStart + 40, latestX)
                Chart(liveSampler.recentSamples) { sample in
                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Mbps", sample.megabitsPerSecond)
                    )
                    .foregroundStyle(accent)
                    .interpolationMethod(.catmullRom)
                }
                .chartXScale(domain: windowStart...windowEnd)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 44)
                .accessibilityLabel("Live traffic trend")
                .accessibilityValue(liveSampler.recentSamples.last.map { SpeedFormatter.mbpsString($0.megabitsPerSecond) } ?? "No samples")
            }
        }
        .surfaceCard()
    }
}
