import Darwin
import Foundation

/// Pure HTTPS DNS-over-HTTPS (RFC 8484 wire format & JSON) client.
/// Zero VPN, zero private APIs, zero extra permissions.
public struct DnsClient: Sendable {
    public enum DnsError: LocalizedError, Sendable {
        case invalidDomain
        case invalidURL
        case unsupportedJSONResolver
        case httpStatus(Int)
        case invalidResponse

        public var errorDescription: String? {
            switch self {
            case .invalidDomain: return "Enter a valid domain name (e.g., example.com)."
            case .invalidURL: return "Invalid DoH endpoint URL."
            case .unsupportedJSONResolver: return "Selected resolver does not support JSON lookups."
            case .httpStatus(let code): return "Resolver returned HTTP \(code)."
            case .invalidResponse: return "Could not decode DNS response."
            }
        }
    }

    private struct DohJSONResponse: Decodable {
        let Status: Int?
        let AD: Bool?
        let Answer: [DohJSONAnswer]?
    }

    private struct DohJSONAnswer: Decodable {
        let name: String?
        let type: Int?
        let TTL: Int?
        let data: String?
    }

    public init() {}

    // MARK: - Benchmark (RFC 8484 Wire Format)

    public func benchmarkAll(
        resolvers: [DnsResolverPreset] = DnsResolverPreset.presets
    ) async -> [DnsBenchmarkResult] {
        let wireQuery = Self.buildWireQueryBase64URL(domain: "example.com", typeID: DnsRecordType.A.typeID)
        let results = await withTaskGroup(of: DnsBenchmarkResult.self) { group in
            for resolver in resolvers {
                group.addTask {
                    await self.benchmarkOne(resolver: resolver, wireQuery: wireQuery)
                }
            }
            var collected: [DnsBenchmarkResult] = []
            for await item in group {
                collected.append(item)
            }
            return collected
        }

        return results.sorted { lhs, rhs in
            switch (lhs.latencyMs, rhs.latencyMs) {
            case let (l?, r?): return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return lhs.resolver.name < rhs.resolver.name
            }
        }
    }

    private func benchmarkOne(resolver: DnsResolverPreset, wireQuery: String) async -> DnsBenchmarkResult {
        guard var components = URLComponents(string: resolver.dohURLString) else {
            return DnsBenchmarkResult(resolver: resolver, error: "Invalid URL")
        }
        components.queryItems = [URLQueryItem(name: "dns", value: wireQuery)]
        guard let url = components.url else {
            return DnsBenchmarkResult(resolver: resolver, error: "Invalid URL")
        }

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 6
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        func probeOnce() async throws -> Double {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("application/dns-message", forHTTPHeaderField: "Accept")
            request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
            let start = ContinuousClock.now
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                throw DnsError.httpStatus(code)
            }
            let duration = start.duration(to: .now)
            return max(Self.durationMilliseconds(duration), 1.0)
        }

        do {
            // Discard warm-up query (DNS + TLS handshake) so we measure steady resolver RTT.
            _ = try await probeOnce()
            var samples: [Double] = []
            for _ in 0..<3 {
                samples.append(try await probeOnce())
            }
            let sorted = samples.sorted()
            let median = sorted[sorted.count / 2]
            return DnsBenchmarkResult(resolver: resolver, latencyMs: median)
        } catch {
            return DnsBenchmarkResult(resolver: resolver, error: error.localizedDescription)
        }
    }

    // MARK: - JSON Record Lookup

    public func lookup(
        domain: String,
        recordType: DnsRecordType,
        resolver: DnsResolverPreset = DnsResolverPreset.jsonCapable[0]
    ) async throws -> DnsLookupResult {
        guard let normalized = Self.normalizeDomain(domain) else {
            throw DnsError.invalidDomain
        }
        guard let jsonURLString = resolver.jsonURLString,
              var components = URLComponents(string: jsonURLString) else {
            throw DnsError.unsupportedJSONResolver
        }
        components.queryItems = [
            URLQueryItem(name: "name", value: normalized),
            URLQueryItem(name: "type", value: recordType.rawValue)
        ]
        guard let url = components.url else {
            throw DnsError.invalidURL
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 6
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let start = ContinuousClock.now
        let (data, response) = try await session.data(for: request)
        let elapsedMs = max(Self.durationMilliseconds(start.duration(to: .now)), 1.0)

        guard let http = response as? HTTPURLResponse else {
            throw DnsError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw DnsError.httpStatus(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(DohJSONResponse.self, from: data)
        let records = (decoded.Answer ?? []).map { answer in
            DnsLookupRecord(
                name: answer.name ?? normalized,
                typeLabel: DnsRecordType.label(for: answer.type ?? Int(recordType.typeID)),
                ttlSeconds: answer.TTL ?? 0,
                data: answer.data ?? ""
            )
        }

        return DnsLookupResult(
            domain: normalized,
            recordType: recordType,
            resolverName: resolver.name,
            latencyMs: elapsedMs,
            dnssecAuthenticated: decoded.AD ?? false,
            rcode: decoded.Status ?? 0,
            records: records
        )
    }

    // MARK: - Hijack / Filtering Check (DoH vs getaddrinfo)

    public func checkHijack(domain: String = "example.com") async throws -> DnsHijackReport {
        guard let normalized = Self.normalizeDomain(domain) else {
            throw DnsError.invalidDomain
        }

        let dohLookup = try await lookup(
            domain: normalized,
            recordType: .A,
            resolver: DnsResolverPreset.jsonCapable[0]
        )
        let dohIPs = dohLookup.records
            .filter { $0.typeLabel == "A" || $0.typeLabel == "AAAA" }
            .map(\.data)
            .sorted()

        let systemIPs = await Task.detached(priority: .userInitiated) {
            Self.resolveSystemIPs(host: normalized)
        }.value

        let status: HijackStatus
        let note: String

        if dohIPs.isEmpty || systemIPs.isEmpty {
            status = .unavailable
            note = "Could not collect both system and DoH answers for comparison."
        } else if systemIPs.contains(where: { $0 == "0.0.0.0" || $0 == "127.0.0.1" || $0 == "::" || $0 == "::1" }) {
            status = .intercepted
            note = "System DNS returned a sinkhole/loopback address while DoH returned routable IPs."
        } else if !Set(systemIPs).isDisjoint(with: Set(dohIPs)) {
            status = .clean
            note = "System DNS matches Cloudflare DoH answers."
        } else {
            status = .differentIPs
            note = "Different CDN/anycast IPs returned. This is often normal for geo-balanced services, or indicates DNS steering."
        }

        return DnsHijackReport(
            domain: normalized,
            status: status,
            systemIPs: systemIPs,
            dohIPs: dohIPs,
            note: note
        )
    }

    // MARK: - Helpers

    public static func normalizeDomain(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !text.isEmpty, text.count <= 253, text.contains(".") else { return nil }
        let labels = text.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 63 }) else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-"))
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return text
    }

    /// Encodes a minimal RFC 1035 DNS query message into unpadded base64url (RFC 8484 GET).
    public static func buildWireQueryBase64URL(domain: String, typeID: UInt16) -> String {
        var packet = Data()
        // Header (12 bytes): ID=0, Flags=RD (0x0100), QDCOUNT=1, AN/NS/AR=0
        packet.append(contentsOf: [0x00, 0x00, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        for label in domain.split(separator: ".") {
            let bytes = Array(label.utf8)
            guard bytes.count <= 63 else { continue }
            packet.append(UInt8(bytes.count))
            packet.append(contentsOf: bytes)
        }
        packet.append(0x00) // root terminator
        // QTYPE (2 bytes), QCLASS IN = 1 (2 bytes)
        packet.append(UInt8((typeID >> 8) & 0xFF))
        packet.append(UInt8(typeID & 0xFF))
        packet.append(contentsOf: [0x00, 0x01])

        return packet.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    nonisolated private static func resolveSystemIPs(host: String) -> [String] {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM

        var resultPointer: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &resultPointer) == 0, let first = resultPointer else {
            return []
        }
        defer { freeaddrinfo(resultPointer) }

        var ips = Set<String>()
        var pointer: UnsafeMutablePointer<addrinfo>? = first
        while let info = pointer {
            defer { pointer = info.pointee.ai_next }
            guard let sa = info.pointee.ai_addr else { continue }
            var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, info.pointee.ai_addrlen, &hostBuffer, socklen_t(hostBuffer.count), nil, 0, NI_NUMERICHOST) == 0 {
                ips.insert(String(cString: hostBuffer))
            }
        }
        return Array(ips).sorted()
    }

    private static func durationMilliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000.0 + Double(duration.components.attoseconds) / 1_000_000_000_000_000.0
    }
}
