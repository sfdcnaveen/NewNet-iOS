import AppIntents
import Foundation
import WidgetKit

// MARK: - Interactive Home Screen Speed Test (runs inside extension, without opening app)

struct RunSpeedTestIntent: AppIntent {
    static var title: LocalizedStringResource = "Run Speed Test"
    static var description = IntentDescription("Runs a fast HTTPS speed test directly from the widget without opening the app.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        var snapshot = SharedStore.loadWidgetSnapshot()
        snapshot.isWidgetSpeedTestRunning = true
        snapshot.widgetSpeedTestError = nil
        snapshot.updatedAt = Date()
        SharedStore.saveWidgetSnapshot(snapshot)
        WidgetCenter.shared.reloadTimelines(ofKind: "SpeedTestWidget")

        do {
            let result = try await WidgetSpeedTestRunner.runQuickTest(
                connectionType: snapshot.connection.transport.rawValue
            )
            SharedStore.recordWidgetSpeedTest(result)
        } catch {
            var failed = SharedStore.loadWidgetSnapshot()
            failed.isWidgetSpeedTestRunning = false
            failed.widgetSpeedTestError = "Retry"
            failed.updatedAt = Date()
            SharedStore.saveWidgetSnapshot(failed)
        }

        WidgetCenter.shared.reloadTimelines(ofKind: "SpeedTestWidget")
        return .result()
    }
}

// MARK: - Extension-Safe Fast Chunked Speed Test Runner

private enum WidgetSpeedTestRunner {
    private static let baseURL = "https://speed.cloudflare.com"

    private static func makeSession(delegate: URLSessionDelegate? = nil) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }

    static func runQuickTest(connectionType: String) async throws -> SpeedTestResult {
        let pingSession = makeSession()
        var pingSamples: [Double] = []
        var colo: String?
        if let pingURL = URL(string: "\(baseURL)/__down?bytes=0") {
            _ = try? await pingSession.data(from: pingURL)
            for _ in 0..<3 {
                let start = ContinuousClock.now
                let (_, response) = try await pingSession.data(from: pingURL)
                let elapsed = durationMs(start.duration(to: .now))
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                    pingSamples.append(elapsed)
                    if colo == nil, let ray = http.value(forHTTPHeaderField: "cf-ray") {
                        colo = ray.split(separator: "-").last.map(String.init)
                    }
                }
            }
        }
        pingSession.invalidateAndCancel()

        guard !pingSamples.isEmpty else {
            throw URLError(.cannotConnectToHost)
        }
        let sortedPings = pingSamples.sorted()
        let medianPing = sortedPings[sortedPings.count / 2]
        let jitter: Double
        if pingSamples.count >= 2 {
            let diffs = zip(pingSamples, pingSamples.dropFirst()).map { abs($1 - $0) }
            jitter = diffs.reduce(0, +) / Double(diffs.count)
        } else {
            jitter = 0
        }

        let downMbps = try await measureDownloadChunked(streamCount: 2, bytesPerStream: 15_000_000, durationSeconds: 3.0)
        let upMbps = (try? await measureUpload(bytes: 1_500_000)) ?? 0

        let serverLabel = colo.map { "Edge (\($0))" } ?? "Edge"
        return SpeedTestResult(
            date: Date(),
            pingMilliseconds: medianPing,
            jitterMilliseconds: jitter,
            loadedDownloadPingMilliseconds: nil,
            loadedUploadPingMilliseconds: nil,
            downloadMegabitsPerSecond: downMbps,
            uploadMegabitsPerSecond: upMbps,
            serverDescription: serverLabel,
            connectionType: connectionType
        )
    }

    private static func measureDownloadChunked(
        streamCount: Int,
        bytesPerStream: Int,
        durationSeconds: Double
    ) async throws -> Double {
        guard let url = URL(string: "\(baseURL)/__down?bytes=\(bytesPerStream)") else {
            throw URLError(.badURL)
        }
        let counter = ChunkByteCounter()
        let session = makeSession(delegate: counter)
        defer { session.invalidateAndCancel() }

        let start = ContinuousClock.now
        var tasks: [URLSessionDataTask] = []
        for _ in 0..<max(streamCount, 1) {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let task = session.dataTask(with: request)
            tasks.append(task)
            task.resume()
        }

        try? await Task.sleep(for: .milliseconds(Int(durationSeconds * 1000)))
        for task in tasks {
            task.cancel()
        }

        let elapsedSeconds = max(durationMs(start.duration(to: .now)) / 1000.0, 0.25)
        let received = counter.totalBytes
        guard received > 0 else {
            throw URLError(.zeroByteResource)
        }
        return (Double(received) * 8.0) / (elapsedSeconds * 1_000_000.0)
    }

    private static func measureUpload(bytes: Int) async throws -> Double {
        guard let url = URL(string: "\(baseURL)/__up") else {
            throw URLError(.badURL)
        }
        let session = makeSession()
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 5
        let payload = Data(repeating: 0, count: bytes)
        let start = ContinuousClock.now
        let (_, response) = try await session.upload(for: request, from: payload)
        let elapsedSeconds = max(durationMs(start.duration(to: .now)) / 1000.0, 0.05)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return (Double(bytes) * 8.0) / (elapsedSeconds * 1_000_000.0)
    }

    private static func durationMs(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000.0 + Double(duration.components.attoseconds) / 1e15
    }
}

private final class ChunkByteCounter: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var received: Int64 = 0

    var totalBytes: Int64 {
        lock.withLock { received }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.withLock {
            received += Int64(data.count)
        }
    }
}
