import Foundation
import Observation
import Security

public enum SpeedTestError: LocalizedError, Sendable, Equatable {
    case invalidResponse
    case insufficientLatencySamples
    case noDownloadData
    case noUploadConfirmation

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Speed test server returned an unexpected response."
        case .insufficientLatencySamples:
            return "Could not measure latency reliably. Check your connection."
        case .noDownloadData:
            return "Download test failed to receive valid data."
        case .noUploadConfirmation:
            return "Upload test could not be confirmed by the server."
        }
    }
}

/// 4-stream Cloudflare HTTPS speed test engine with idle ping/jitter,
/// concurrent loaded-latency (bufferbloat) probes, live throughput samples,
/// Hetzner download fallback, cancellation, and SharedStore history saving.
@MainActor
@Observable
public final class SpeedTestService {
    public struct Configuration: Sendable {
        public let cloudflareBaseURL: URL
        public let hetznerFallbackURL: URL
        public let streamCount: Int
        public let phaseDurationSeconds: Double
        public let rampUpSeconds: Double
        public let sampleIntervalMilliseconds: Int
        public let downloadChunkBytes: Int
        public let initialUploadChunkBytes: Int
        public let maxUploadChunkBytes: Int
        public let latencyProbeCount: Int

        public static let `default` = Configuration(
            cloudflareBaseURL: URL(string: "https://speed.cloudflare.com")!,
            hetznerFallbackURL: URL(string: "https://ash-speed.hetzner.com/100MB.bin")!,
            streamCount: 4,
            phaseDurationSeconds: 8.5,
            rampUpSeconds: 1.5,
            sampleIntervalMilliseconds: 250,
            downloadChunkBytes: 25_000_000,
            initialUploadChunkBytes: 512_000,
            maxUploadChunkBytes: 4_000_000,
            latencyProbeCount: 6
        )
    }

    public private(set) var phase: SpeedTestPhase = .idle
    public private(set) var errorMessage: String?
    public private(set) var progress: Double = 0
    public private(set) var liveMbps: Double = 0
    public private(set) var pingMilliseconds: Double?
    public private(set) var jitterMilliseconds: Double?
    public private(set) var loadedDownloadPingMilliseconds: Double?
    public private(set) var loadedUploadPingMilliseconds: Double?
    public private(set) var downloadMegabitsPerSecond: Double?
    public private(set) var uploadMegabitsPerSecond: Double?
    public private(set) var serverCode: String?
    public private(set) var usedFallback: Bool = false
    public private(set) var downloadSamples: [ThroughputSample] = []
    public private(set) var uploadSamples: [ThroughputSample] = []
    public private(set) var lastResult: SpeedTestResult?

    public var isRunning: Bool { phase.isActive }

    public var bufferbloatGrade: BufferbloatGrade {
        guard let idle = pingMilliseconds else { return .unknown }
        return BufferbloatGrade.from(
            idleMs: idle,
            loadedDownMs: loadedDownloadPingMilliseconds,
            loadedUpMs: loadedUploadPingMilliseconds
        )
    }

    private let store: SharedStore
    private let configuration: Configuration
    private var runTask: Task<Void, Never>?
    private var activeRunID = UUID()

    public init(store: SharedStore, configuration: Configuration = .default) {
        self.store = store
        self.configuration = configuration
        self.lastResult = store.speedTestHistory.first
    }

    public func start(connectionType: String = "Unknown") {
        guard !isRunning else { return }
        runTask?.cancel()

        let runID = UUID()
        activeRunID = runID
        phase = .ping
        errorMessage = nil
        progress = 0.02
        liveMbps = 0
        pingMilliseconds = nil
        jitterMilliseconds = nil
        loadedDownloadPingMilliseconds = nil
        loadedUploadPingMilliseconds = nil
        downloadMegabitsPerSecond = nil
        uploadMegabitsPerSecond = nil
        serverCode = nil
        usedFallback = false
        downloadSamples = []
        uploadSamples = []

        runTask = Task { [weak self] in
            await self?.executeRun(runID: runID, connectionType: connectionType)
        }
    }

    public func cancel() {
        activeRunID = UUID()
        runTask?.cancel()
        runTask = nil
        phase = .idle
        progress = 0
        liveMbps = 0
    }

    public func reset() {
        activeRunID = UUID()
        runTask?.cancel()
        runTask = nil
        phase = .idle
        errorMessage = nil
        progress = 0
        liveMbps = 0
        pingMilliseconds = nil
        jitterMilliseconds = nil
        loadedDownloadPingMilliseconds = nil
        loadedUploadPingMilliseconds = nil
        downloadMegabitsPerSecond = nil
        uploadMegabitsPerSecond = nil
        serverCode = nil
        usedFallback = false
        downloadSamples = []
        uploadSamples = []
        lastResult = nil
    }

    // MARK: - Orchestration

    private func executeRun(runID: UUID, connectionType: String) async {
        defer {
            if activeRunID == runID {
                runTask = nil
            }
        }

        do {
            // 1. Idle Latency & Jitter (1 discarded warm-up + N steady keep-alive probes)
            let latency = try await measureLatency(runID: runID)
            try Task.checkCancellation()
            guard activeRunID == runID else { return }
            pingMilliseconds = latency.medianMs
            jitterMilliseconds = latency.jitterMs
            serverCode = latency.colo

            // 2. Multi-stream Download (+ loaded ping probe + Hetzner fallback)
            phase = .download
            progress = 0.14
            liveMbps = 0

            let downloadOutcome: (mbps: Double, colo: String?, loadedPingMs: Double?)
            do {
                downloadOutcome = try await measureDownload(
                    runID: runID,
                    targetURL: nil,
                    isFallback: false
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard activeRunID == runID else { return }
                usedFallback = true
                downloadSamples = []
                downloadOutcome = try await measureDownload(
                    runID: runID,
                    targetURL: configuration.hetznerFallbackURL,
                    isFallback: true
                )
            }

            try Task.checkCancellation()
            guard activeRunID == runID else { return }
            downloadMegabitsPerSecond = downloadOutcome.mbps
            loadedDownloadPingMilliseconds = downloadOutcome.loadedPingMs
            if serverCode == nil, let colo = downloadOutcome.colo {
                serverCode = colo
            }

            // 3. Multi-stream Upload (+ loaded ping probe)
            phase = .upload
            progress = 0.57
            liveMbps = 0

            let uploadOutcome = try await measureUpload(runID: runID)
            try Task.checkCancellation()
            guard activeRunID == runID else { return }
            uploadMegabitsPerSecond = uploadOutcome.mbps
            loadedUploadPingMilliseconds = uploadOutcome.loadedPingMs
            if serverCode == nil, let colo = uploadOutcome.colo {
                serverCode = colo
            }

            let serverLabel: String
            if usedFallback {
                serverLabel = "Hetzner (fallback)"
            } else if let serverCode, !serverCode.isEmpty {
                serverLabel = "Cloudflare (\(serverCode))"
            } else {
                serverLabel = "Cloudflare Edge"
            }

            let result = SpeedTestResult(
                date: Date(),
                pingMilliseconds: latency.medianMs,
                jitterMilliseconds: latency.jitterMs,
                loadedDownloadPingMilliseconds: downloadOutcome.loadedPingMs,
                loadedUploadPingMilliseconds: uploadOutcome.loadedPingMs,
                downloadMegabitsPerSecond: downloadOutcome.mbps,
                uploadMegabitsPerSecond: uploadOutcome.mbps,
                serverDescription: serverLabel,
                connectionType: connectionType
            )

            lastResult = result
            store.recordSpeedTest(result)
            store.recordEvent(
                title: "Speed Test Complete",
                detail: "\(SpeedFormatter.mbpsString(result.downloadMegabitsPerSecond)) down / \(SpeedFormatter.mbpsString(result.uploadMegabitsPerSecond)) up • \(LatencyFormatter.milliseconds(result.pingMilliseconds))"
            )

            liveMbps = 0
            progress = 1.0
            phase = .complete
        } catch is CancellationError {
            if activeRunID == runID {
                phase = .idle
                progress = 0
                liveMbps = 0
            }
        } catch let urlError as URLError where urlError.code == .cancelled {
            if activeRunID == runID {
                phase = .idle
                progress = 0
                liveMbps = 0
            }
        } catch {
            if activeRunID == runID {
                errorMessage = error.localizedDescription
                phase = .failed
                progress = 0
                liveMbps = 0
            }
        }
    }

    // MARK: - Phases

    private func measureLatency(runID: UUID) async throws -> (medianMs: Double, jitterMs: Double, colo: String?) {
        let session = Self.makeEphemeralSession(requestTimeout: 5, resourceTimeout: 6)
        defer { session.invalidateAndCancel() }

        var samples: [Double] = []
        var detectedColo: String?
        let totalProbes = configuration.latencyProbeCount + 1

        for index in 0..<totalProbes {
            try Task.checkCancellation()
            guard let url = Self.makeDownloadURL(
                baseURL: configuration.cloudflareBaseURL,
                byteCount: 0,
                nonce: UUID().uuidString
            ) else {
                throw SpeedTestError.invalidResponse
            }

            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

            let start = ContinuousClock.now
            let pair: (Data, URLResponse)?
            do {
                pair = try await session.data(for: request)
            } catch is CancellationError {
                throw CancellationError()
            } catch let urlError as URLError where urlError.code == .cancelled {
                throw CancellationError()
            } catch {
                pair = nil
            }
            let elapsedMs = Self.durationMilliseconds(start.duration(to: .now))

            if let (_, response) = pair,
               let http = response as? HTTPURLResponse,
               Self.isValidHTTPResponse(http, rejectHTML: true) {
                if detectedColo == nil,
                   let colo = http.value(forHTTPHeaderField: "cf-meta-colo"),
                   !colo.isEmpty {
                    detectedColo = colo.uppercased()
                }
                if index >= 1 {
                    let serverTiming = Self.combinedServerTiming(from: http)
                    if let rttMs = Self.parseServerTimingRTTMilliseconds(from: serverTiming) {
                        samples.append(rttMs)
                    } else {
                        let processingMs = Self.parseServerProcessingMilliseconds(from: serverTiming)
                        samples.append(max(elapsedMs - processingMs, 1.0))
                    }
                }
            }

            if activeRunID == runID {
                progress = 0.02 + 0.12 * (Double(index + 1) / Double(totalProbes))
            }
        }

        let minimumRequired = min(3, configuration.latencyProbeCount)
        guard samples.count >= minimumRequired,
              let metrics = Self.computeLatencyMetrics(samplesMs: samples) else {
            throw SpeedTestError.insufficientLatencySamples
        }

        return (metrics.median, metrics.jitter, detectedColo)
    }

    private func measureDownload(
        runID: UUID,
        targetURL: URL?,
        isFallback: Bool
    ) async throws -> (mbps: Double, colo: String?, loadedPingMs: Double?) {
        let runner = DownloadPhaseRunner(
            configuration: configuration,
            overrideURL: targetURL
        )
        let loadedPingTask = startLoadedPingProbeTask()
        defer { loadedPingTask.cancel() }

        let result = try await withTaskCancellationHandler {
            try await runner.run { [weak self] fraction, sample, steadyMbps, colo in
                Task { @MainActor [weak self] in
                    guard let self, self.activeRunID == runID, self.phase == .download else { return }
                    self.progress = 0.14 + 0.43 * fraction
                    if let sample {
                        self.downloadSamples.append(sample)
                        self.liveMbps = steadyMbps ?? sample.megabitsPerSecond
                    }
                    if let steadyMbps, steadyMbps > 0 {
                        self.downloadMegabitsPerSecond = steadyMbps
                    }
                    if !isFallback, self.serverCode == nil, let colo {
                        self.serverCode = colo
                    }
                }
            }
        } onCancel: {
            runner.stop()
            loadedPingTask.cancel()
        }

        loadedPingTask.cancel()
        let loadedPing = await loadedPingTask.value
        return (result.mbps, result.colo, loadedPing)
    }

    private func measureUpload(runID: UUID) async throws -> (mbps: Double, colo: String?, loadedPingMs: Double?) {
        let payload = Self.generateRandomPayload(byteCount: configuration.maxUploadChunkBytes)
        let runner = UploadPhaseRunner(
            configuration: configuration,
            payloadPool: payload
        )
        let loadedPingTask = startLoadedPingProbeTask()
        defer { loadedPingTask.cancel() }

        let result = try await withTaskCancellationHandler {
            try await runner.run { [weak self] fraction, sample, steadyMbps, colo in
                Task { @MainActor [weak self] in
                    guard let self, self.activeRunID == runID, self.phase == .upload else { return }
                    self.progress = 0.57 + 0.41 * fraction
                    if let sample {
                        self.uploadSamples.append(sample)
                        self.liveMbps = steadyMbps ?? sample.megabitsPerSecond
                    }
                    if let steadyMbps, steadyMbps > 0 {
                        self.uploadMegabitsPerSecond = steadyMbps
                    }
                    if self.serverCode == nil, let colo {
                        self.serverCode = colo
                    }
                }
            }
        } onCancel: {
            runner.stop()
            loadedPingTask.cancel()
        }

        loadedPingTask.cancel()
        let loadedPing = await loadedPingTask.value
        return (result.mbps, result.colo, loadedPing)
    }

    private func startLoadedPingProbeTask() -> Task<Double?, Never> {
        let baseURL = configuration.cloudflareBaseURL
        return Task.detached(priority: .utility) {
            let session = SpeedTestService.makeEphemeralSession(requestTimeout: 4, resourceTimeout: 4)
            defer { session.invalidateAndCancel() }
            var samples: [Double] = []

            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(900))
                if Task.isCancelled { break }
                guard let url = SpeedTestService.makeDownloadURL(
                    baseURL: baseURL,
                    byteCount: 0,
                    nonce: UUID().uuidString
                ) else { continue }

                var request = URLRequest(url: url)
                request.cachePolicy = .reloadIgnoringLocalCacheData
                let start = ContinuousClock.now
                if let (_, response) = try? await session.data(for: request),
                   SpeedTestService.isValidHTTPResponse(response, rejectHTML: true) {
                    let ms = SpeedTestService.durationMilliseconds(start.duration(to: .now))
                    if ms.isFinite && ms > 0 {
                        samples.append(ms)
                    }
                }
            }

            return SpeedTestService.computeLatencyMetrics(samplesMs: samples)?.median
        }
    }

    // MARK: - Pure Static Helpers

    nonisolated static func makeDownloadURL(baseURL: URL, byteCount: Int, nonce: String) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = "/__down"
        components.queryItems = [
            URLQueryItem(name: "bytes", value: String(max(byteCount, 0))),
            URLQueryItem(name: "nocache", value: nonce)
        ]
        return components.url
    }

    nonisolated static func makeUploadURL(baseURL: URL, nonce: String) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = "/__up"
        components.queryItems = [
            URLQueryItem(name: "nocache", value: nonce)
        ]
        return components.url
    }

    nonisolated static func isValidHTTPResponse(_ response: URLResponse?, rejectHTML: Bool = true) -> Bool {
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return false
        }
        if rejectHTML,
           let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
           contentType.contains("text/html") {
            return false
        }
        return true
    }

    nonisolated static func combinedServerTiming(from response: HTTPURLResponse) -> String {
        response.allHeaderFields.compactMap { key, value -> String? in
            guard String(describing: key).lowercased() == "server-timing" else { return nil }
            return String(describing: value)
        }.joined(separator: ", ")
    }

    nonisolated static func parseServerTimingRTTMilliseconds(from header: String?) -> Double? {
        guard let header, !header.isEmpty else { return nil }
        guard let range = header.range(of: #"(?:^|[?&;,\s])rtt=(\d+(?:\.\d+)?)"#, options: .regularExpression) else {
            return nil
        }
        let match = header[range]
        guard let eqIndex = match.firstIndex(of: "=") else { return nil }
        let numberText = match[match.index(after: eqIndex)...]
        guard let microseconds = Double(numberText), microseconds > 0 else { return nil }
        let ms = microseconds / 1_000.0
        guard ms >= 0.1, ms <= 10_000 else { return nil }
        return ms
    }

    nonisolated static func parseServerProcessingMilliseconds(from header: String?) -> Double {
        guard let header, !header.isEmpty else { return 0 }
        var total = 0.0
        for token in ["cfSpeedEdge", "cfSpeedWorker"] {
            let pattern = "\(token)\\s*;\\s*dur=(\\d+(?:\\.\\d+)?)"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let nsRange = NSRange(header.startIndex..<header.endIndex, in: header)
            for match in regex.matches(in: header, range: nsRange) {
                guard match.numberOfRanges > 1,
                      let range = Range(match.range(at: 1), in: header),
                      let ms = Double(header[range]),
                      ms >= 0, ms < 10_000 else { continue }
                total += ms
            }
        }
        return total
    }

    nonisolated static func computeLatencyMetrics(samplesMs: [Double]) -> (median: Double, jitter: Double)? {
        let valid = samplesMs.filter { $0.isFinite && $0 > 0 }
        guard !valid.isEmpty else { return nil }

        let rawMedian = median(ofSorted: valid.sorted())
        let filtered: [Double]
        if valid.count >= 4 {
            let cap = max(rawMedian * 4.0, 250.0)
            let trimmed = valid.filter { $0 <= cap }
            filtered = trimmed.count >= 2 ? trimmed : valid
        } else {
            filtered = valid
        }

        let finalMedian = median(ofSorted: filtered.sorted())
        let jitter: Double
        if filtered.count > 1 {
            var sum = 0.0
            for index in 1..<filtered.count {
                sum += abs(filtered[index] - filtered[index - 1])
            }
            jitter = sum / Double(filtered.count - 1)
        } else {
            jitter = 0
        }
        return (finalMedian, jitter)
    }

    nonisolated static func computeThroughputMbps(
        samples: [ThroughputSample],
        rampUpSeconds: Double
    ) -> Double? {
        let positive = samples.filter { $0.megabitsPerSecond.isFinite && $0.megabitsPerSecond > 0 }
        guard !positive.isEmpty else { return nil }

        let steady = positive.filter { $0.elapsedSeconds >= rampUpSeconds }
        let pool = steady.count >= 4 ? steady : positive
        let sortedValues = pool.map(\.megabitsPerSecond).sorted()

        let trimmed: ArraySlice<Double>
        if sortedValues.count >= 5 {
            let trimCount = max(1, sortedValues.count / 10)
            if sortedValues.count > trimCount * 2 {
                trimmed = sortedValues[trimCount..<(sortedValues.count - trimCount)]
            } else {
                trimmed = sortedValues[...]
            }
        } else {
            trimmed = sortedValues[...]
        }

        guard !trimmed.isEmpty else { return nil }
        return trimmed.reduce(0, +) / Double(trimmed.count)
    }

    nonisolated static func nextUploadChunkSize(
        current: Int,
        durationSeconds: Double,
        minSize: Int = 512_000,
        maxSize: Int = 4_000_000
    ) -> Int {
        guard durationSeconds > 0 else { return current }
        if durationSeconds < 0.75 {
            return min(maxSize, max(minSize, current * 4))
        } else if durationSeconds < 1.5 {
            return min(maxSize, max(minSize, current * 2))
        }
        return min(maxSize, max(minSize, current))
    }

    nonisolated static func generateRandomPayload(byteCount: Int) -> Data {
        var data = Data(count: max(byteCount, 1))
        data.withUnsafeMutableBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            let status = SecRandomCopyBytes(kSecRandomDefault, rawBuffer.count, base)
            if status != errSecSuccess {
                let ptr = base.assumingMemoryBound(to: UInt8.self)
                var state: UInt64 = 0x9E37_79B9_7F4A_7C15
                for index in 0..<rawBuffer.count {
                    state = state &* 6364136223846793005 &+ 1442695040888963407
                    ptr[index] = UInt8(truncatingIfNeeded: state >> 33)
                }
            }
        }
        return data
    }

    nonisolated static func durationSeconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1_000_000_000_000_000_000.0
    }

    nonisolated static func durationMilliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000.0 + Double(duration.components.attoseconds) / 1_000_000_000_000_000.0
    }

    nonisolated private static func median(ofSorted values: [Double]) -> Double {
        let mid = values.count / 2
        if values.count.isMultiple(of: 2) {
            return (values[mid - 1] + values[mid]) / 2.0
        }
        return values[mid]
    }

    nonisolated static func makeEphemeralSession(
        requestTimeout: TimeInterval,
        resourceTimeout: TimeInterval,
        delegate: URLSessionDelegate? = nil
    ) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpMaximumConnectionsPerHost = 8
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        config.waitsForConnectivity = false
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }
}

// MARK: - Download Phase Runner

private final class DownloadPhaseRunner: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let configuration: SpeedTestService.Configuration
    private let overrideURL: URL?
    private let lock = NSLock()

    private var session: URLSession?
    private var activeTasks: [Int: URLSessionDataTask] = [:]
    private var validatedTaskIDs: Set<Int> = []
    private var nextTaskID = 0
    private var totalBytes: Int64 = 0
    private var validatedResponseCount = 0
    private var failedTaskCount = 0
    private var detectedColo: String?
    private var isStopped = false

    init(configuration: SpeedTestService.Configuration, overrideURL: URL?) {
        self.configuration = configuration
        self.overrideURL = overrideURL
    }

    func run(
        onProgress: @escaping @Sendable (_ fraction: Double, _ sample: ThroughputSample?, _ steadyMbps: Double?, _ colo: String?) -> Void
    ) async throws -> (mbps: Double, colo: String?) {
        let session = SpeedTestService.makeEphemeralSession(
            requestTimeout: 8,
            resourceTimeout: max(configuration.phaseDurationSeconds + 6, 12),
            delegate: self
        )

        let abortEarly = lock.withLock { () -> Bool in
            self.session = session
            return isStopped
        }
        guard !abortEarly else {
            session.invalidateAndCancel()
            throw CancellationError()
        }

        defer {
            stop()
            session.invalidateAndCancel()
        }

        let start = ContinuousClock.now
        for _ in 0..<max(configuration.streamCount, 1) {
            spawnNextTask()
        }

        var samples: [ThroughputSample] = []
        var prevBytes: Int64 = 0
        var prevTime = start
        let intervalMs = max(configuration.sampleIntervalMilliseconds, 50)
        let targetDuration = max(configuration.phaseDurationSeconds, 0.5)

        while true {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(intervalMs))

            let now = ContinuousClock.now
            let elapsed = SpeedTestService.durationSeconds(start.duration(to: now))
            let dt = max(SpeedTestService.durationSeconds(prevTime.duration(to: now)), 0.001)

            let (currentBytes, currentColo, failures, validResponses, activeCount) = lock.withLock {
                (totalBytes, detectedColo, failedTaskCount, validatedResponseCount, activeTasks.count)
            }

            let deltaBytes = max(currentBytes - prevBytes, 0)
            var newSample: ThroughputSample?
            if deltaBytes > 0 {
                let instantMbps = Double(deltaBytes) * 8.0 / dt / 1_000_000.0
                let sample = ThroughputSample(
                    elapsedSeconds: elapsed,
                    megabitsPerSecond: instantMbps,
                    isUpload: false
                )
                samples.append(sample)
                newSample = sample
            }

            let liveMbps = SpeedTestService.computeThroughputMbps(
                samples: samples,
                rampUpSeconds: configuration.rampUpSeconds
            )
            onProgress(min(elapsed / targetDuration, 1.0), newSample, liveMbps, currentColo)

            prevBytes = currentBytes
            prevTime = now

            if validResponses == 0 && activeCount == 0 && failures >= max(configuration.streamCount, 1) {
                throw SpeedTestError.noDownloadData
            }
            if validResponses == 0 && failures >= max(configuration.streamCount * 2, 4) {
                throw SpeedTestError.noDownloadData
            }
            if elapsed >= targetDuration {
                break
            }
        }

        stop()

        let (finalBytes, finalColo, finalValid) = lock.withLock {
            (totalBytes, detectedColo, validatedResponseCount)
        }

        guard finalValid > 0, finalBytes > 0,
              let mbps = SpeedTestService.computeThroughputMbps(
                samples: samples,
                rampUpSeconds: configuration.rampUpSeconds
              ) else {
            throw SpeedTestError.noDownloadData
        }

        return (mbps, finalColo)
    }

    func stop() {
        let tasks = lock.withLock { () -> [URLSessionDataTask] in
            guard !isStopped else { return [] }
            isStopped = true
            let list = Array(activeTasks.values)
            activeTasks.removeAll()
            validatedTaskIDs.removeAll()
            return list
        }
        for task in tasks { task.cancel() }
    }

    private func spawnNextTask() {
        let taskToStart = lock.withLock { () -> URLSessionDataTask? in
            guard !isStopped,
                  let session,
                  failedTaskCount < max(configuration.streamCount * 4, 8) else {
                return nil
            }
            let url: URL?
            if let overrideURL {
                url = overrideURL
            } else {
                url = SpeedTestService.makeDownloadURL(
                    baseURL: configuration.cloudflareBaseURL,
                    byteCount: configuration.downloadChunkBytes,
                    nonce: UUID().uuidString
                )
            }
            guard let finalURL = url else { return nil }

            let id = nextTaskID
            nextTaskID += 1
            var request = URLRequest(url: finalURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            let task = session.dataTask(with: request)
            task.taskDescription = String(id)
            activeTasks[id] = task
            return task
        }
        taskToStart?.resume()
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let desc = dataTask.taskDescription, let id = Int(desc) else {
            completionHandler(.cancel)
            return
        }
        guard SpeedTestService.isValidHTTPResponse(response, rejectHTML: true) else {
            lock.withLock { failedTaskCount += 1 }
            completionHandler(.cancel)
            return
        }

        let allowed = lock.withLock { () -> Bool in
            guard !isStopped else { return false }
            validatedTaskIDs.insert(id)
            validatedResponseCount += 1
            if detectedColo == nil,
               let http = response as? HTTPURLResponse,
               let colo = http.value(forHTTPHeaderField: "cf-meta-colo"),
               !colo.isEmpty {
                detectedColo = colo.uppercased()
            }
            return true
        }
        completionHandler(allowed ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let desc = dataTask.taskDescription, let id = Int(desc) else { return }
        lock.withLock {
            if !isStopped && validatedTaskIDs.contains(id) {
                totalBytes += Int64(data.count)
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let desc = task.taskDescription, let id = Int(desc) else { return }
        let shouldRespawn = lock.withLock { () -> Bool in
            activeTasks.removeValue(forKey: id)
            let wasValidated = validatedTaskIDs.remove(id) != nil
            if error != nil && !isStopped && !wasValidated {
                failedTaskCount += 1
            }
            return !isStopped && (wasValidated || failedTaskCount < max(configuration.streamCount * 4, 8))
        }
        if shouldRespawn {
            spawnNextTask()
        }
    }
}

// MARK: - Upload Phase Runner

private final class UploadPhaseRunner: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let configuration: SpeedTestService.Configuration
    private let payloadPool: Data
    private let lock = NSLock()

    private var session: URLSession?
    private var activeTasks: [Int: URLSessionUploadTask] = [:]
    private var taskStartTimes: [Int: ContinuousClock.Instant] = [:]
    private var taskChunkSizes: [Int: Int] = [:]
    private var nextTaskID = 0
    private var currentChunkSize: Int
    private var totalBytesSent: Int64 = 0
    private var confirmedResponses = 0
    private var failedTaskCount = 0
    private var detectedColo: String?
    private var isStopped = false

    init(configuration: SpeedTestService.Configuration, payloadPool: Data) {
        self.configuration = configuration
        self.payloadPool = payloadPool
        self.currentChunkSize = min(configuration.initialUploadChunkBytes, payloadPool.count)
    }

    func run(
        onProgress: @escaping @Sendable (_ fraction: Double, _ sample: ThroughputSample?, _ steadyMbps: Double?, _ colo: String?) -> Void
    ) async throws -> (mbps: Double, colo: String?) {
        let session = SpeedTestService.makeEphemeralSession(
            requestTimeout: 8,
            resourceTimeout: max(configuration.phaseDurationSeconds + 6, 12),
            delegate: self
        )

        let abortEarly = lock.withLock { () -> Bool in
            self.session = session
            return isStopped
        }
        guard !abortEarly else {
            session.invalidateAndCancel()
            throw CancellationError()
        }

        defer {
            stop()
            session.invalidateAndCancel()
        }

        let start = ContinuousClock.now
        for _ in 0..<max(configuration.streamCount, 1) {
            spawnNextTask()
        }

        var samples: [ThroughputSample] = []
        var prevBytes: Int64 = 0
        var prevTime = start
        let intervalMs = max(configuration.sampleIntervalMilliseconds, 50)
        let targetDuration = max(configuration.phaseDurationSeconds, 0.5)

        while true {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(intervalMs))

            let now = ContinuousClock.now
            let elapsed = SpeedTestService.durationSeconds(start.duration(to: now))
            let dt = max(SpeedTestService.durationSeconds(prevTime.duration(to: now)), 0.001)

            let (currentBytes, currentColo, failures, confirmed, activeCount) = lock.withLock {
                (totalBytesSent, detectedColo, failedTaskCount, confirmedResponses, activeTasks.count)
            }

            let deltaBytes = max(currentBytes - prevBytes, 0)
            var newSample: ThroughputSample?
            if deltaBytes > 0 {
                let instantMbps = Double(deltaBytes) * 8.0 / dt / 1_000_000.0
                let sample = ThroughputSample(
                    elapsedSeconds: elapsed,
                    megabitsPerSecond: instantMbps,
                    isUpload: true
                )
                samples.append(sample)
                newSample = sample
            }

            let liveMbps = SpeedTestService.computeThroughputMbps(
                samples: samples,
                rampUpSeconds: configuration.rampUpSeconds
            )
            onProgress(min(elapsed / targetDuration, 1.0), newSample, liveMbps, currentColo)

            prevBytes = currentBytes
            prevTime = now

            if confirmed == 0 && activeCount == 0 && failures >= max(configuration.streamCount, 1) {
                throw SpeedTestError.noUploadConfirmation
            }
            if confirmed == 0 && failures >= max(configuration.streamCount * 2, 4) {
                throw SpeedTestError.noUploadConfirmation
            }
            if elapsed >= targetDuration {
                break
            }
        }

        stop()

        let (finalBytes, finalColo, finalConfirmed) = lock.withLock {
            (totalBytesSent, detectedColo, confirmedResponses)
        }

        guard finalConfirmed > 0, finalBytes > 0,
              let mbps = SpeedTestService.computeThroughputMbps(
                samples: samples,
                rampUpSeconds: configuration.rampUpSeconds
              ) else {
            throw SpeedTestError.noUploadConfirmation
        }

        return (mbps, finalColo)
    }

    func stop() {
        let tasks = lock.withLock { () -> [URLSessionUploadTask] in
            guard !isStopped else { return [] }
            isStopped = true
            let list = Array(activeTasks.values)
            activeTasks.removeAll()
            taskStartTimes.removeAll()
            taskChunkSizes.removeAll()
            return list
        }
        for task in tasks { task.cancel() }
    }

    private func spawnNextTask() {
        let taskToStart = lock.withLock { () -> URLSessionUploadTask? in
            guard !isStopped,
                  let session,
                  failedTaskCount < max(configuration.streamCount * 4, 8),
                  let url = SpeedTestService.makeUploadURL(
                    baseURL: configuration.cloudflareBaseURL,
                    nonce: UUID().uuidString
                  ) else {
                return nil
            }
            let id = nextTaskID
            nextTaskID += 1
            let chunkSize = min(max(currentChunkSize, 1), payloadPool.count)
            let body = payloadPool.prefix(chunkSize)

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

            let task = session.uploadTask(with: request, from: body)
            task.taskDescription = String(id)
            activeTasks[id] = task
            taskStartTimes[id] = .now
            taskChunkSizes[id] = chunkSize
            return task
        }
        taskToStart?.resume()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        lock.withLock {
            if !isStopped {
                self.totalBytesSent += bytesSent
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let desc = dataTask.taskDescription, let id = Int(desc) else {
            completionHandler(.cancel)
            return
        }
        guard SpeedTestService.isValidHTTPResponse(response, rejectHTML: false) else {
            lock.withLock { failedTaskCount += 1 }
            completionHandler(.cancel)
            return
        }

        lock.withLock {
            if !isStopped {
                confirmedResponses += 1
                if detectedColo == nil,
                   let http = response as? HTTPURLResponse,
                   let colo = http.value(forHTTPHeaderField: "cf-meta-colo"),
                   !colo.isEmpty {
                    detectedColo = colo.uppercased()
                }
                if let started = taskStartTimes[id], let chunkSize = taskChunkSizes[id] {
                    let elapsed = SpeedTestService.durationSeconds(started.duration(to: .now))
                    let nextSize = SpeedTestService.nextUploadChunkSize(
                        current: chunkSize,
                        durationSeconds: elapsed,
                        minSize: min(configuration.initialUploadChunkBytes, payloadPool.count),
                        maxSize: payloadPool.count
                    )
                    currentChunkSize = max(currentChunkSize, nextSize)
                }
            }
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let desc = task.taskDescription, let id = Int(desc) else { return }
        let shouldRespawn = lock.withLock { () -> Bool in
            activeTasks.removeValue(forKey: id)
            taskStartTimes.removeValue(forKey: id)
            taskChunkSizes.removeValue(forKey: id)
            if error != nil && !isStopped {
                failedTaskCount += 1
            }
            return !isStopped && failedTaskCount < max(configuration.streamCount * 4, 8)
        }
        if shouldRespawn {
            spawnNextTask()
        }
    }
}
