import Foundation
import Network
import Security

// MARK: - TCP 443 & HTTPS TTFB Ping Client

public struct TcpPingClient: Sendable {
    public init() {}

    public func probe(
        host: String,
        mode: ProbeMode = .tcp443,
        port: UInt16 = 443,
        count: Int = 6,
        onSample: (@Sendable (PingSample) -> Void)? = nil
    ) async -> PingResult {
        let cleanHost = Self.normalizeHost(host)
        var samples: [PingSample] = []

        for seq in 1...max(count, 1) {
            if Task.isCancelled { break }
            let sample: PingSample
            switch mode {
            case .tcp443:
                sample = await Self.tcpOnce(sequence: seq, host: cleanHost, port: port)
            case .httpsTTFB:
                sample = await Self.httpsOnce(sequence: seq, host: cleanHost, port: port)
            }
            samples.append(sample)
            onSample?(sample)
            if seq < count {
                try? await Task.sleep(for: .milliseconds(350))
            }
        }

        let latencies = samples.compactMap(\.latencyMs)
        let jitter: Double?
        if latencies.count > 1 {
            var sum = 0.0
            for index in 1..<latencies.count {
                sum += abs(latencies[index] - latencies[index - 1])
            }
            jitter = sum / Double(latencies.count - 1)
        } else {
            jitter = nil
        }

        return PingResult(
            host: cleanHost,
            mode: mode,
            port: port,
            samples: samples,
            sent: samples.count,
            received: latencies.count,
            minMs: latencies.min(),
            avgMs: latencies.isEmpty ? nil : latencies.reduce(0, +) / Double(latencies.count),
            maxMs: latencies.max(),
            jitterMs: jitter
        )
    }

    private static func tcpOnce(sequence: Int, host: String, port: UInt16) async -> PingSample {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            return PingSample(sequence: sequence, latencyMs: nil, error: "Invalid port")
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: nwPort)
        let connection = NWConnection(to: endpoint, using: .tcp)
        let queue = DispatchQueue(label: "com.newnet.ios.tcpping")
        let start = ContinuousClock.now

        return await withCheckedContinuation { continuation in
            let once = OnceFlag()
            let timeoutItem = DispatchWorkItem {
                if once.tryFire() {
                    connection.cancel()
                    continuation.resume(returning: PingSample(sequence: sequence, latencyMs: nil, error: "Timed out"))
                }
            }
            queue.asyncAfter(deadline: .now() + 5.0, execute: timeoutItem)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.tryFire() {
                        timeoutItem.cancel()
                        let ms = Self.durationMilliseconds(start.duration(to: .now))
                        connection.cancel()
                        continuation.resume(returning: PingSample(sequence: sequence, latencyMs: ms))
                    }
                case .failed(let error):
                    if once.tryFire() {
                        timeoutItem.cancel()
                        connection.cancel()
                        continuation.resume(returning: PingSample(sequence: sequence, latencyMs: nil, error: error.localizedDescription))
                    }
                case .cancelled:
                    if once.tryFire() {
                        timeoutItem.cancel()
                        continuation.resume(returning: PingSample(sequence: sequence, latencyMs: nil, error: "Cancelled"))
                    }
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }

    private static func httpsOnce(sequence: Int, host: String, port: UInt16) async -> PingSample {
        let portSuffix = port == 443 ? "" : ":\(port)"
        guard let url = URL(string: "https://\(host)\(portSuffix)/") else {
            return PingSample(sequence: sequence, latencyMs: nil, error: "Invalid URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 5

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let start = ContinuousClock.now
        do {
            let (_, response) = try await session.data(for: request)
            guard response is HTTPURLResponse else {
                return PingSample(sequence: sequence, latencyMs: nil, error: "No HTTP response")
            }
            let ms = Self.durationMilliseconds(start.duration(to: .now))
            return PingSample(sequence: sequence, latencyMs: ms)
        } catch {
            return PingSample(sequence: sequence, latencyMs: nil, error: error.localizedDescription)
        }
    }

    static func normalizeHost(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("https://") {
            text = String(text.dropFirst("https://".count))
        } else if text.hasPrefix("http://") {
            text = String(text.dropFirst("http://".count))
        }
        if let slash = text.firstIndex(of: "/") {
            text = String(text[..<slash])
        }
        if let colon = text.firstIndex(of: ":") {
            text = String(text[..<colon])
        }
        return text
    }

    static func durationMilliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000.0 + Double(duration.components.attoseconds) / 1_000_000_000_000_000.0
    }
}

// MARK: - TLS Inspector Client (NWConnection + SecTrust)

public struct TlsInspectorClient: Sendable {
    public enum TlsError: LocalizedError, Sendable {
        case invalidHost
        case timeout
        case missingMetadata

        public var errorDescription: String? {
            switch self {
            case .invalidHost: return "Enter a valid hostname."
            case .timeout: return "TLS handshake timed out."
            case .missingMetadata: return "TLS metadata unavailable."
            }
        }
    }

    public init() {}

    public func inspect(host: String, port: UInt16 = 443) async throws -> TlsReport {
        let cleanHost = TcpPingClient.normalizeHost(host)
        guard !cleanHost.isEmpty, let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw TlsError.invalidHost
        }

        let tlsOptions = NWProtocolTLS.Options()
        let queue = DispatchQueue(label: "com.newnet.ios.tlsinspector")
        let captured = TlsCaptureBox()

        // Clear read-only inspection note: complete(true) is strictly scoped to inspecting
        // untrusted certificate metadata. No request payload is sent and the connection is
        // immediately cancelled in `.ready`. Never reuse these NWParameters for app traffic.
        sec_protocol_options_set_verify_block(tlsOptions.securityProtocolOptions, { _, trust, complete in
            let secTrust = sec_trust_copy_ref(trust).takeRetainedValue()
            var cfError: CFError?
            let trusted = SecTrustEvaluateWithError(secTrust, &cfError)
            let message = trusted ? "Verified certificate chain" : (cfError.map { CFErrorCopyDescription($0) as String } ?? "Trust evaluation failed")

            var summaries: [String] = []
            if let chain = SecTrustCopyCertificateChain(secTrust) as? [SecCertificate] {
                summaries = chain.compactMap { SecCertificateCopySubjectSummary($0) as String? }
            }
            captured.setTrust(
                isTrusted: trusted,
                message: message,
                chain: summaries
            )
            // Always allow completion inside the inspector so we can display untrusted cert details.
            complete(true)
        }, queue)

        let parameters = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        let connection = NWConnection(to: NWEndpoint.hostPort(host: NWEndpoint.Host(cleanHost), port: nwPort), using: parameters)
        let start = ContinuousClock.now

        return try await withCheckedThrowingContinuation { continuation in
            let once = OnceFlag()
            let timeoutItem = DispatchWorkItem {
                if once.tryFire() {
                    connection.cancel()
                    continuation.resume(throwing: TlsError.timeout)
                }
            }
            queue.asyncAfter(deadline: .now() + 7.0, execute: timeoutItem)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.tryFire() {
                        timeoutItem.cancel()
                        let handshakeMs = TcpPingClient.durationMilliseconds(start.duration(to: .now))

                        var protocolVersion = "Unknown"
                        var cipherSuite = "Unknown"
                        if let meta = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata {
                            let secMeta = meta.securityProtocolMetadata
                            let version = sec_protocol_metadata_get_negotiated_tls_protocol_version(secMeta)
                            protocolVersion = Self.describeProtocol(version)
                            let suite = sec_protocol_metadata_get_negotiated_tls_ciphersuite(secMeta)
                            cipherSuite = String(format: "0x%04X", suite.rawValue)
                        }

                        let trustInfo = captured.readTrust()
                        connection.cancel()

                        let report = TlsReport(
                            host: cleanHost,
                            port: port,
                            protocolVersion: protocolVersion,
                            cipherSuite: cipherSuite,
                            isTrusted: trustInfo.isTrusted,
                            trustMessage: trustInfo.message,
                            subjectSummary: trustInfo.chain.first ?? cleanHost,
                            certificateCount: trustInfo.chain.count,
                            handshakeMs: handshakeMs,
                            chainSummaries: trustInfo.chain
                        )
                        continuation.resume(returning: report)
                    }
                case .failed(let error):
                    if once.tryFire() {
                        timeoutItem.cancel()
                        connection.cancel()
                        continuation.resume(throwing: error)
                    }
                case .cancelled:
                    if once.tryFire() {
                        timeoutItem.cancel()
                        continuation.resume(throwing: CancellationError())
                    }
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }

    private static func describeProtocol(_ version: tls_protocol_version_t) -> String {
        switch version {
        case .TLSv13: return "TLS 1.3"
        case .TLSv12: return "TLS 1.2"
        case .TLSv11: return "TLS 1.1"
        case .TLSv10: return "TLS 1.0"
        default: return "TLS"
        }
    }
}

private final class TlsCaptureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var isTrusted = false
    private var message = "Not evaluated"
    private var chain: [String] = []

    func setTrust(isTrusted: Bool, message: String, chain: [String]) {
        lock.withLock {
            self.isTrusted = isTrusted
            self.message = message
            self.chain = chain
        }
    }

    func readTrust() -> (isTrusted: Bool, message: String, chain: [String]) {
        lock.withLock { (isTrusted, message, chain) }
    }
}

// MARK: - HTTPS Probe Client

public struct HttpsProbeClient: Sendable {
    public enum ProbeError: LocalizedError, Sendable {
        case invalidURL
        case nonHTTPResponse

        public var errorDescription: String? {
            switch self {
            case .invalidURL: return "Enter a valid HTTPS URL."
            case .nonHTTPResponse: return "Server did not return an HTTP response."
            }
        }
    }

    public init() {}

    public func probe(urlString: String) async throws -> HttpsProbeResult {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProbeError.invalidURL }
        let normalized: String
        if trimmed.lowercased().hasPrefix("https://") {
            normalized = trimmed
        } else if trimmed.lowercased().hasPrefix("http://") {
            normalized = "https://" + trimmed.dropFirst("http://".count)
        } else {
            normalized = "https://\(trimmed)"
        }
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(), scheme == "https",
              url.host != nil else {
            throw ProbeError.invalidURL
        }

        let collector = RedirectAndMetricsDelegate()
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 8
        let session = URLSession(configuration: config, delegate: collector, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        // Use HEAD first to avoid downloading huge response bodies just to inspect headers.
        // Fall back to a 1-byte Range GET if a server rejects HEAD (405 / 501).
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalCacheData

        var start = ContinuousClock.now
        var (_, response) = try await session.data(for: request)
        var totalMs = TcpPingClient.durationMilliseconds(start.duration(to: .now))

        if let initialHTTP = response as? HTTPURLResponse,
           initialHTTP.statusCode == 405 || initialHTTP.statusCode == 501 {
            var rangeRequest = URLRequest(url: url)
            rangeRequest.httpMethod = "GET"
            rangeRequest.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            rangeRequest.cachePolicy = .reloadIgnoringLocalCacheData
            start = ContinuousClock.now
            (_, response) = try await session.data(for: rangeRequest)
            totalMs = TcpPingClient.durationMilliseconds(start.duration(to: .now))
        }

        guard let http = response as? HTTPURLResponse else {
            throw ProbeError.nonHTTPResponse
        }

        let interestedHeaders = [
            "server", "content-type", "content-length", "cache-control",
            "strict-transport-security", "alt-svc", "cf-ray", "x-cache"
        ]
        var pairs: [HttpHeaderPair] = []
        for headerName in interestedHeaders {
            if let value = http.value(forHTTPHeaderField: headerName) {
                pairs.append(HttpHeaderPair(name: headerName, value: value))
            }
        }

        let metrics = collector.readSnapshot()
        return HttpsProbeResult(
            requestedURL: normalized,
            finalURL: http.url?.absoluteString ?? normalized,
            statusCode: http.statusCode,
            redirectCount: metrics.redirectCount,
            ttfbMs: metrics.ttfbMs ?? totalMs,
            totalMs: totalMs,
            httpProtocol: metrics.httpProtocol,
            keyHeaders: pairs
        )
    }
}

private final class RedirectAndMetricsDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var redirectCount = 0
    private var ttfbMs: Double?
    private var httpProtocol = "HTTP"

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        lock.withLock {
            redirectCount += 1
        }
        completionHandler(redirectCount <= 10 ? request : nil)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didFinishCollecting metrics: URLSessionTaskMetrics
    ) {
        guard let last = metrics.transactionMetrics.last else { return }
        lock.withLock {
            if let proto = last.networkProtocolName, !proto.isEmpty {
                httpProtocol = proto.uppercased()
            }
            if let start = last.requestStartDate, let end = last.responseStartDate {
                ttfbMs = max(end.timeIntervalSince(start) * 1_000.0, 1.0)
            }
        }
    }

    func readSnapshot() -> (redirectCount: Int, ttfbMs: Double?, httpProtocol: String) {
        lock.withLock { (redirectCount, ttfbMs, httpProtocol) }
    }
}

// MARK: - RDAP Client (https://rdap.org)

public struct RdapClient: Sendable {
    public enum RdapError: LocalizedError, Sendable {
        case invalidQuery
        case httpStatus(Int)
        case invalidResponse

        public var errorDescription: String? {
            switch self {
            case .invalidQuery: return "Enter a valid domain name or IP address."
            case .httpStatus(let code): return "RDAP server returned HTTP \(code)."
            case .invalidResponse: return "Could not parse RDAP response."
            }
        }
    }

    public init() {}

    public func lookup(query: String) async throws -> RdapReport {
        let trimmed = TcpPingClient.normalizeHost(query)
        guard !trimmed.isEmpty else { throw RdapError.invalidQuery }

        let isIP = Self.looksLikeIP(trimmed)
        let pathSegment = isIP ? "ip" : "domain"
        var strictPathChars = CharacterSet.alphanumerics
        strictPathChars.insert(charactersIn: ".-:")
        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: strictPathChars),
              let url = URL(string: "https://rdap.org/\(pathSegment)/\(encoded)") else {
            throw RdapError.invalidQuery
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/rdap+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 8

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw RdapError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw RdapError.httpStatus(http.statusCode)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RdapError.invalidResponse
        }

        let objectClass = (json["objectClassName"] as? String)?.capitalized ?? (isIP ? "IP Network" : "Domain")
        let handle = json["handle"] as? String
        let name = (json["ldhName"] as? String) ?? (json["name"] as? String)
        let country = json["country"] as? String
        let statuses = (json["status"] as? [String]) ?? []

        let nameservers: [String] = (json["nameservers"] as? [[String: Any]])?
            .compactMap { $0["ldhName"] as? String } ?? []

        let events: [String] = (json["events"] as? [[String: Any]])?.compactMap { event in
            guard let action = event["eventAction"] as? String,
                  let date = event["eventDate"] as? String else { return nil }
            let day = String(date.prefix(10))
            return "\(action.capitalized): \(day)"
        } ?? []

        var registrar: String?
        if let entities = json["entities"] as? [[String: Any]] {
            for entity in entities {
                let roles = (entity["roles"] as? [String]) ?? []
                if roles.contains("registrar"),
                   let vcard = entity["vcardArray"] as? [Any],
                   vcard.count == 2,
                   let fields = vcard[1] as? [[Any]] {
                    for field in fields where field.count >= 4 {
                        if (field[0] as? String) == "fn", let fn = field[3] as? String {
                            registrar = fn
                            break
                        }
                    }
                }
            }
        }

        return RdapReport(
            query: trimmed,
            objectClass: objectClass,
            handle: handle,
            name: name,
            registrar: registrar,
            country: country,
            statuses: statuses,
            nameservers: nameservers,
            events: events,
            sourceURL: url.absoluteString
        )
    }

    private static func looksLikeIP(_ value: String) -> Bool {
        if value.contains(":") { return true }
        let parts = value.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { Int($0) != nil }
    }
}

// MARK: - Concurrency Helper

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func tryFire() -> Bool {
        lock.withLock {
            guard !fired else { return false }
            fired = true
            return true
        }
    }
}
