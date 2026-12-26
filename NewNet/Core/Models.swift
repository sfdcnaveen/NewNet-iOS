import Foundation

// MARK: - Speed Test Models

public enum SpeedTestPhase: String, Codable, Sendable, Equatable {
    case idle
    case ping
    case download
    case upload
    case complete
    case failed

    public var label: String {
        switch self {
        case .idle: return "Ready"
        case .ping: return "Latency…"
        case .download: return "Downloading…"
        case .upload: return "Uploading…"
        case .complete: return "Complete"
        case .failed: return "Failed"
        }
    }

    public var isActive: Bool {
        self == .ping || self == .download || self == .upload
    }
}

public struct ThroughputSample: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let elapsedSeconds: Double
    public let megabitsPerSecond: Double
    public let isUpload: Bool

    public init(
        id: UUID = UUID(),
        elapsedSeconds: Double,
        megabitsPerSecond: Double,
        isUpload: Bool
    ) {
        self.id = id
        self.elapsedSeconds = elapsedSeconds
        self.megabitsPerSecond = megabitsPerSecond
        self.isUpload = isUpload
    }
}

public enum BufferbloatGrade: String, Codable, Sendable, Equatable {
    case aPlus = "A+"
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case f = "F"
    case unknown = "—"

    public var summary: String {
        switch self {
        case .aPlus: return "Excellent under load"
        case .a: return "Very responsive"
        case .b: return "Mild queueing"
        case .c: return "Noticeable bufferbloat"
        case .d: return "Heavy latency spikes"
        case .f: return "Severe bufferbloat"
        case .unknown: return "Not measured"
        }
    }

    public static func from(idleMs: Double, loadedDownMs: Double?, loadedUpMs: Double?) -> BufferbloatGrade {
        guard idleMs > 0 else { return .unknown }
        let deltas = [loadedDownMs, loadedUpMs].compactMap { $0 }.map { max(0, $0 - idleMs) }
        guard let worstDelta = deltas.max() else { return .unknown }
        switch worstDelta {
        case ..<5: return .aPlus
        case ..<30: return .a
        case ..<60: return .b
        case ..<200: return .c
        case ..<400: return .d
        default: return .f
        }
    }
}

public struct SpeedTestResult: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let date: Date
    public let pingMilliseconds: Double
    public let jitterMilliseconds: Double
    public let loadedDownloadPingMilliseconds: Double?
    public let loadedUploadPingMilliseconds: Double?
    public let downloadMegabitsPerSecond: Double
    public let uploadMegabitsPerSecond: Double
    public let serverDescription: String
    public let connectionType: String

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        pingMilliseconds: Double,
        jitterMilliseconds: Double,
        loadedDownloadPingMilliseconds: Double? = nil,
        loadedUploadPingMilliseconds: Double? = nil,
        downloadMegabitsPerSecond: Double,
        uploadMegabitsPerSecond: Double,
        serverDescription: String,
        connectionType: String = "Unknown"
    ) {
        self.id = id
        self.date = date
        self.pingMilliseconds = pingMilliseconds
        self.jitterMilliseconds = jitterMilliseconds
        self.loadedDownloadPingMilliseconds = loadedDownloadPingMilliseconds
        self.loadedUploadPingMilliseconds = loadedUploadPingMilliseconds
        self.downloadMegabitsPerSecond = downloadMegabitsPerSecond
        self.uploadMegabitsPerSecond = uploadMegabitsPerSecond
        self.serverDescription = serverDescription
        self.connectionType = connectionType
    }

    public var bufferbloatGrade: BufferbloatGrade {
        BufferbloatGrade.from(
            idleMs: pingMilliseconds,
            loadedDownMs: loadedDownloadPingMilliseconds,
            loadedUpMs: loadedUploadPingMilliseconds
        )
    }

    /// Clean short server label (e.g. "MAA", "SJC") for UI without exposing provider brand names.
    public var serverCodeLabel: String? {
        if let start = serverDescription.firstIndex(of: "("),
           let end = serverDescription.firstIndex(of: ")"),
           start < end {
            let inside = serverDescription[serverDescription.index(after: start)..<end]
                .trimmingCharacters(in: .whitespaces)
            if !inside.isEmpty && inside.lowercased() != "fallback" {
                return inside
            }
        }
        return nil
    }

    public var shareSummary: String {
        let down = SpeedFormatter.mbpsString(downloadMegabitsPerSecond)
        let up = SpeedFormatter.mbpsString(uploadMegabitsPerSecond)
        let ping = LatencyFormatter.milliseconds(pingMilliseconds)
        let jitter = LatencyFormatter.milliseconds(jitterMilliseconds)
        var lines = [
            "NewNet Speed Test",
            "Download: \(down)",
            "Upload: \(up)",
            "Ping: \(ping) (Jitter \(jitter))"
        ]
        if let ld = loadedDownloadPingMilliseconds {
            lines.append("Loaded Down Ping: \(LatencyFormatter.milliseconds(ld))")
        }
        if let lu = loadedUploadPingMilliseconds {
            lines.append("Loaded Up Ping: \(LatencyFormatter.milliseconds(lu))")
        }
        lines.append("Bufferbloat: \(bufferbloatGrade.rawValue) (\(bufferbloatGrade.summary))")
        lines.append("Server: \(serverDescription) • \(connectionType)")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Connection Models

public enum NetworkTransport: String, Codable, Sendable, Equatable {
    case wifi = "Wi-Fi"
    case cellular = "Cellular"
    case ethernet = "Ethernet"
    case offline = "Offline"
    case other = "Other"

    public var systemImage: String {
        switch self {
        case .wifi: return "wifi"
        case .cellular: return "antenna.radiowaves.left.and.right"
        case .ethernet: return "cable.connector"
        case .offline: return "wifi.slash"
        case .other: return "network"
        }
    }
}

public enum CaptivePortalState: String, Codable, Sendable, Equatable {
    case unknown = "Not Checked"
    case open = "Internet Open"
    case captive = "Captive Portal"
    case offline = "Offline"
}

public struct ConnectionSnapshot: Codable, Sendable, Equatable {
    public var transport: NetworkTransport
    public var isConnected: Bool
    public var isExpensive: Bool
    public var isConstrained: Bool
    public var isVPNActive: Bool
    public var interfaceName: String
    public var localIPv4: String?
    public var localCIDR: String?
    public var localIPv6: String?
    public var publicIP: String?
    public var colo: String?
    public var locationCode: String?
    public var tlsVersion: String?
    public var httpProtocol: String?
    public var captivePortal: CaptivePortalState
    public var updatedAt: Date

    public init(
        transport: NetworkTransport = .offline,
        isConnected: Bool = false,
        isExpensive: Bool = false,
        isConstrained: Bool = false,
        isVPNActive: Bool = false,
        interfaceName: String = "—",
        localIPv4: String? = nil,
        localCIDR: String? = nil,
        localIPv6: String? = nil,
        publicIP: String? = nil,
        colo: String? = nil,
        locationCode: String? = nil,
        tlsVersion: String? = nil,
        httpProtocol: String? = nil,
        captivePortal: CaptivePortalState = .unknown,
        updatedAt: Date = Date()
    ) {
        self.transport = transport
        self.isConnected = isConnected
        self.isExpensive = isExpensive
        self.isConstrained = isConstrained
        self.isVPNActive = isVPNActive
        self.interfaceName = interfaceName
        self.localIPv4 = localIPv4
        self.localCIDR = localCIDR
        self.localIPv6 = localIPv6
        self.publicIP = publicIP
        self.colo = colo
        self.locationCode = locationCode
        self.tlsVersion = tlsVersion
        self.httpProtocol = httpProtocol
        self.captivePortal = captivePortal
        self.updatedAt = updatedAt
    }

    public static let placeholder = ConnectionSnapshot(
        transport: .wifi,
        isConnected: true,
        isExpensive: false,
        isConstrained: false,
        isVPNActive: false,
        interfaceName: "en0",
        localIPv4: "192.168.1.42",
        localCIDR: "192.168.1.42/24",
        localIPv6: "fe80::1",
        publicIP: "203.0.113.10",
        colo: "SJC",
        locationCode: "US",
        tlsVersion: "TLSv1.3",
        httpProtocol: "http/2",
        captivePortal: .open,
        updatedAt: Date()
    )
}

public struct IpHistoryEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let publicIP: String
    public let transport: String
    public let colo: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        publicIP: String,
        transport: String,
        colo: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.publicIP = publicIP
        self.transport = transport
        self.colo = colo
    }
}

public struct NetworkEventEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let title: String
    public let detail: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        title: String,
        detail: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.title = title
        self.detail = detail
    }
}

// MARK: - Data Usage Cycle

public struct DataUsageCycle: Codable, Sendable, Equatable {
    public var cycleStartDay: Int
    public var monthlyCapBytes: Int64
    public var manualOffsetBytes: Int64
    public var wifiCycleBytes: Int64
    public var cellularCycleBytes: Int64
    public var lastRawWifiBytes: Int64
    public var lastRawCellularBytes: Int64
    public var currentPeriodKey: String

    public init(
        cycleStartDay: Int = 1,
        monthlyCapBytes: Int64 = 50 * 1_000_000_000, // 50 GB
        manualOffsetBytes: Int64 = 0,
        wifiCycleBytes: Int64 = 0,
        cellularCycleBytes: Int64 = 0,
        lastRawWifiBytes: Int64 = 0,
        lastRawCellularBytes: Int64 = 0,
        currentPeriodKey: String = ""
    ) {
        self.cycleStartDay = min(max(cycleStartDay, 1), 28)
        self.monthlyCapBytes = max(monthlyCapBytes, 1_000_000_000)
        self.manualOffsetBytes = max(manualOffsetBytes, 0)
        self.wifiCycleBytes = max(wifiCycleBytes, 0)
        self.cellularCycleBytes = max(cellularCycleBytes, 0)
        self.lastRawWifiBytes = max(lastRawWifiBytes, 0)
        self.lastRawCellularBytes = max(lastRawCellularBytes, 0)
        self.currentPeriodKey = currentPeriodKey
    }

    public var totalTrackedBytes: Int64 {
        wifiCycleBytes + cellularCycleBytes + manualOffsetBytes
    }

    public var cellularTrackedBytes: Int64 {
        cellularCycleBytes + manualOffsetBytes
    }

    public var capProgress: Double {
        guard monthlyCapBytes > 0 else { return 0 }
        return min(max(Double(cellularTrackedBytes) / Double(monthlyCapBytes), 0), 1)
    }

    public static func periodKey(for date: Date = Date(), startDay: Int) -> String {
        let calendar = Calendar.current
        let clampedStart = min(max(startDay, 1), 28)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 2026
        let month = components.month ?? 1
        let day = components.day ?? 1
        if day >= clampedStart {
            return String(format: "%04d-%02d-%02d", year, month, clampedStart)
        }
        let prev = calendar.date(byAdding: .month, value: -1, to: date) ?? date
        let prevComponents = calendar.dateComponents([.year, .month], from: prev)
        return String(format: "%04d-%02d-%02d", prevComponents.year ?? year, prevComponents.month ?? month, clampedStart)
    }
}

// MARK: - DNS Models

public struct DnsResolverPreset: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let host: String
    public let dohURLString: String
    public let jsonURLString: String?
    public let tagline: String

    public init(
        id: String,
        name: String,
        host: String,
        dohURLString: String,
        jsonURLString: String? = nil,
        tagline: String
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.dohURLString = dohURLString
        self.jsonURLString = jsonURLString
        self.tagline = tagline
    }

    public static let presets: [DnsResolverPreset] = [
        DnsResolverPreset(
            id: "cloudflare",
            name: "Cloudflare",
            host: "cloudflare-dns.com",
            dohURLString: "https://cloudflare-dns.com/dns-query",
            jsonURLString: "https://cloudflare-dns.com/dns-query",
            tagline: "1.1.1.1 • Fast & privacy-first"
        ),
        DnsResolverPreset(
            id: "google",
            name: "Google",
            host: "dns.google",
            dohURLString: "https://dns.google/dns-query",
            jsonURLString: "https://dns.google/resolve",
            tagline: "8.8.8.8 • Global anycast"
        ),
        DnsResolverPreset(
            id: "quad9",
            name: "Quad9",
            host: "dns.quad9.net",
            dohURLString: "https://dns.quad9.net/dns-query",
            jsonURLString: nil,
            tagline: "9.9.9.9 • Malware blocking"
        ),
        DnsResolverPreset(
            id: "opendns",
            name: "OpenDNS",
            host: "doh.opendns.com",
            dohURLString: "https://doh.opendns.com/dns-query",
            jsonURLString: nil,
            tagline: "Cisco Umbrella • Anycast"
        ),
        DnsResolverPreset(
            id: "adguard",
            name: "AdGuard",
            host: "dns.adguard-dns.com",
            dohURLString: "https://dns.adguard-dns.com/dns-query",
            jsonURLString: nil,
            tagline: "Ad & tracker filtering"
        )
    ]

    public static let jsonCapable: [DnsResolverPreset] = presets.filter { $0.jsonURLString != nil }
}

public enum DnsRecordType: String, CaseIterable, Identifiable, Codable, Sendable {
    case A
    case AAAA
    case CNAME
    case MX
    case TXT
    case NS
    case SOA

    public var id: String { rawValue }

    public var typeID: UInt16 {
        switch self {
        case .A: return 1
        case .AAAA: return 28
        case .CNAME: return 5
        case .MX: return 15
        case .TXT: return 16
        case .NS: return 2
        case .SOA: return 6
        }
    }

    public var shortMeaning: String {
        switch self {
        case .A: return "IPv4"
        case .AAAA: return "IPv6"
        case .CNAME: return "Alias"
        case .MX: return "Mail"
        case .TXT: return "Text"
        case .NS: return "Nameserver"
        case .SOA: return "Admin"
        }
    }

    public static func label(for typeCode: Int) -> String {
        switch typeCode {
        case 1: return "A"
        case 2: return "NS"
        case 5: return "CNAME"
        case 6: return "SOA"
        case 15: return "MX"
        case 16: return "TXT"
        case 28: return "AAAA"
        default: return "TYPE \(typeCode)"
        }
    }
}

public struct DnsBenchmarkResult: Identifiable, Codable, Sendable, Equatable {
    public var id: String { resolver.id }
    public let resolver: DnsResolverPreset
    public let latencyMs: Double?
    public let error: String?

    public init(resolver: DnsResolverPreset, latencyMs: Double? = nil, error: String? = nil) {
        self.resolver = resolver
        self.latencyMs = latencyMs
        self.error = error
    }
}

public struct DnsLookupRecord: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let typeLabel: String
    public let ttlSeconds: Int
    public let data: String

    public init(id: UUID = UUID(), name: String, typeLabel: String, ttlSeconds: Int, data: String) {
        self.id = id
        self.name = name
        self.typeLabel = typeLabel
        self.ttlSeconds = ttlSeconds
        self.data = data
    }
}

public struct DnsLookupResult: Codable, Sendable, Equatable {
    public let domain: String
    public let recordType: DnsRecordType
    public let resolverName: String
    public let latencyMs: Double
    public let dnssecAuthenticated: Bool
    public let rcode: Int
    public let records: [DnsLookupRecord]

    public init(
        domain: String,
        recordType: DnsRecordType,
        resolverName: String,
        latencyMs: Double,
        dnssecAuthenticated: Bool,
        rcode: Int,
        records: [DnsLookupRecord]
    ) {
        self.domain = domain
        self.recordType = recordType
        self.resolverName = resolverName
        self.latencyMs = latencyMs
        self.dnssecAuthenticated = dnssecAuthenticated
        self.rcode = rcode
        self.records = records
    }
}

public enum HijackStatus: String, Codable, Sendable, Equatable {
    case clean = "Clean"
    case differentIPs = "Different IPs"
    case intercepted = "Filtered / Intercepted"
    case unavailable = "Unavailable"
}

public struct DnsHijackReport: Codable, Sendable, Equatable {
    public let domain: String
    public let status: HijackStatus
    public let systemIPs: [String]
    public let dohIPs: [String]
    public let note: String

    public init(domain: String, status: HijackStatus, systemIPs: [String], dohIPs: [String], note: String) {
        self.domain = domain
        self.status = status
        self.systemIPs = systemIPs
        self.dohIPs = dohIPs
        self.note = note
    }
}

// MARK: - Diagnostic Tools Models

public enum ProbeMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case tcp443 = "TCP 443"
    case httpsTTFB = "HTTPS TTFB"

    public var id: String { rawValue }
}

public struct PingSample: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let sequence: Int
    public let latencyMs: Double?
    public let error: String?

    public init(id: UUID = UUID(), sequence: Int, latencyMs: Double?, error: String? = nil) {
        self.id = id
        self.sequence = sequence
        self.latencyMs = latencyMs
        self.error = error
    }
}

public struct PingResult: Codable, Sendable, Equatable {
    public let host: String
    public let mode: ProbeMode
    public let port: UInt16
    public let samples: [PingSample]
    public let sent: Int
    public let received: Int
    public let minMs: Double?
    public let avgMs: Double?
    public let maxMs: Double?
    public let jitterMs: Double?

    public init(
        host: String,
        mode: ProbeMode,
        port: UInt16,
        samples: [PingSample],
        sent: Int,
        received: Int,
        minMs: Double?,
        avgMs: Double?,
        maxMs: Double?,
        jitterMs: Double?
    ) {
        self.host = host
        self.mode = mode
        self.port = port
        self.samples = samples
        self.sent = sent
        self.received = received
        self.minMs = minMs
        self.avgMs = avgMs
        self.maxMs = maxMs
        self.jitterMs = jitterMs
    }

    public var lossPercent: Double {
        guard sent > 0 else { return 0 }
        return Double(sent - received) / Double(sent) * 100.0
    }
}

public struct TlsReport: Codable, Sendable, Equatable {
    public let host: String
    public let port: UInt16
    public let protocolVersion: String
    public let cipherSuite: String
    public let isTrusted: Bool
    public let trustMessage: String
    public let subjectSummary: String
    public let certificateCount: Int
    public let handshakeMs: Double
    public let chainSummaries: [String]
    public let checkedAt: Date

    public init(
        host: String,
        port: UInt16,
        protocolVersion: String,
        cipherSuite: String,
        isTrusted: Bool,
        trustMessage: String,
        subjectSummary: String,
        certificateCount: Int,
        handshakeMs: Double,
        chainSummaries: [String],
        checkedAt: Date = Date()
    ) {
        self.host = host
        self.port = port
        self.protocolVersion = protocolVersion
        self.cipherSuite = cipherSuite
        self.isTrusted = isTrusted
        self.trustMessage = trustMessage
        self.subjectSummary = subjectSummary
        self.certificateCount = certificateCount
        self.handshakeMs = handshakeMs
        self.chainSummaries = chainSummaries
        self.checkedAt = checkedAt
    }
}

public struct HttpHeaderPair: Identifiable, Codable, Sendable, Equatable {
    public var id: String { "\(name):\(value)" }
    public let name: String
    public let value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

public struct HttpsProbeResult: Codable, Sendable, Equatable {
    public let requestedURL: String
    public let finalURL: String
    public let statusCode: Int
    public let redirectCount: Int
    public let ttfbMs: Double
    public let totalMs: Double
    public let httpProtocol: String
    public let keyHeaders: [HttpHeaderPair]
    public let checkedAt: Date

    public init(
        requestedURL: String,
        finalURL: String,
        statusCode: Int,
        redirectCount: Int,
        ttfbMs: Double,
        totalMs: Double,
        httpProtocol: String,
        keyHeaders: [HttpHeaderPair],
        checkedAt: Date = Date()
    ) {
        self.requestedURL = requestedURL
        self.finalURL = finalURL
        self.statusCode = statusCode
        self.redirectCount = redirectCount
        self.ttfbMs = ttfbMs
        self.totalMs = totalMs
        self.httpProtocol = httpProtocol
        self.keyHeaders = keyHeaders
        self.checkedAt = checkedAt
    }
}

public struct SavedEndpoint: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var label: String
    public var urlString: String
    public var lastStatusCode: Int?
    public var lastLatencyMs: Double?
    public var lastCheckedAt: Date?

    public init(
        id: UUID = UUID(),
        label: String,
        urlString: String,
        lastStatusCode: Int? = nil,
        lastLatencyMs: Double? = nil,
        lastCheckedAt: Date? = nil
    ) {
        self.id = id
        self.label = label
        self.urlString = urlString
        self.lastStatusCode = lastStatusCode
        self.lastLatencyMs = lastLatencyMs
        self.lastCheckedAt = lastCheckedAt
    }

    public static let defaults: [SavedEndpoint] = [
        SavedEndpoint(label: "Cloudflare Trace", urlString: "https://speed.cloudflare.com/cdn-cgi/trace"),
        SavedEndpoint(label: "Apple", urlString: "https://www.apple.com"),
        SavedEndpoint(label: "GitHub", urlString: "https://github.com")
    ]
}

public struct RdapReport: Codable, Sendable, Equatable {
    public let query: String
    public let objectClass: String
    public let handle: String?
    public let name: String?
    public let registrar: String?
    public let country: String?
    public let statuses: [String]
    public let nameservers: [String]
    public let events: [String]
    public let sourceURL: String

    public init(
        query: String,
        objectClass: String,
        handle: String?,
        name: String?,
        registrar: String?,
        country: String?,
        statuses: [String],
        nameservers: [String],
        events: [String],
        sourceURL: String
    ) {
        self.query = query
        self.objectClass = objectClass
        self.handle = handle
        self.name = name
        self.registrar = registrar
        self.country = country
        self.statuses = statuses
        self.nameservers = nameservers
        self.events = events
        self.sourceURL = sourceURL
    }
}

public struct SubnetResult: Codable, Sendable, Equatable {
    public let inputCIDR: String
    public let networkAddress: String
    public let broadcastAddress: String
    public let subnetMask: String
    public let wildcardMask: String
    public let firstUsableHost: String
    public let lastUsableHost: String
    public let prefixLength: Int
    public let totalAddresses: UInt64
    public let usableHosts: UInt64
    public let addressClass: String
    public let isPrivate: Bool

    public init(
        inputCIDR: String,
        networkAddress: String,
        broadcastAddress: String,
        subnetMask: String,
        wildcardMask: String,
        firstUsableHost: String,
        lastUsableHost: String,
        prefixLength: Int,
        totalAddresses: UInt64,
        usableHosts: UInt64,
        addressClass: String,
        isPrivate: Bool
    ) {
        self.inputCIDR = inputCIDR
        self.networkAddress = networkAddress
        self.broadcastAddress = broadcastAddress
        self.subnetMask = subnetMask
        self.wildcardMask = wildcardMask
        self.firstUsableHost = firstUsableHost
        self.lastUsableHost = lastUsableHost
        self.prefixLength = prefixLength
        self.totalAddresses = totalAddresses
        self.usableHosts = usableHosts
        self.addressClass = addressClass
        self.isPrivate = isPrivate
    }
}

// MARK: - Keep Awake & Preferences

public enum KeepAwakePreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case off
    case m15
    case m30
    case h1
    case h2
    case indefinite

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off: return "Off"
        case .m15: return "15m"
        case .m30: return "30m"
        case .h1: return "1h"
        case .h2: return "2h"
        case .indefinite: return "Always"
        }
    }

    public var durationSeconds: TimeInterval? {
        switch self {
        case .off: return 0
        case .m15: return 15 * 60
        case .m30: return 30 * 60
        case .h1: return 60 * 60
        case .h2: return 2 * 60 * 60
        case .indefinite: return nil
        }
    }
}

public enum AppAppearance: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "System"
    case dark = "Dark"
    case light = "Light"

    public var id: String { rawValue }
}

public enum AccentTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case red = "Red"
    case emerald = "Emerald"
    case amber = "Amber"
    case indigo = "Indigo"
    case system = "System"

    public var id: String { rawValue }
}

public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public var connection: ConnectionSnapshot
    public var lastSpeedTest: SpeedTestResult?
    public var dataCycle: DataUsageCycle
    public var keepAwakeActive: Bool
    public var keepAwakeLabel: String
    public var lastLiveDownBps: Double
    public var lastLiveUpBps: Double
    public var lastLiveUpdatedAt: Date?
    public var isWidgetSpeedTestRunning: Bool
    public var widgetSpeedTestError: String?
    public var updatedAt: Date

    public init(
        connection: ConnectionSnapshot = ConnectionSnapshot(),
        lastSpeedTest: SpeedTestResult? = nil,
        dataCycle: DataUsageCycle = DataUsageCycle(),
        keepAwakeActive: Bool = false,
        keepAwakeLabel: String = "Off",
        lastLiveDownBps: Double = 0,
        lastLiveUpBps: Double = 0,
        lastLiveUpdatedAt: Date? = nil,
        isWidgetSpeedTestRunning: Bool = false,
        widgetSpeedTestError: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.connection = connection
        self.lastSpeedTest = lastSpeedTest
        self.dataCycle = dataCycle
        self.keepAwakeActive = keepAwakeActive
        self.keepAwakeLabel = keepAwakeLabel
        self.lastLiveDownBps = lastLiveDownBps
        self.lastLiveUpBps = lastLiveUpBps
        self.lastLiveUpdatedAt = lastLiveUpdatedAt
        self.isWidgetSpeedTestRunning = isWidgetSpeedTestRunning
        self.widgetSpeedTestError = widgetSpeedTestError
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        connection = try container.decodeIfPresent(ConnectionSnapshot.self, forKey: .connection) ?? ConnectionSnapshot()
        lastSpeedTest = try container.decodeIfPresent(SpeedTestResult.self, forKey: .lastSpeedTest)
        dataCycle = try container.decodeIfPresent(DataUsageCycle.self, forKey: .dataCycle) ?? DataUsageCycle()
        keepAwakeActive = try container.decodeIfPresent(Bool.self, forKey: .keepAwakeActive) ?? false
        keepAwakeLabel = try container.decodeIfPresent(String.self, forKey: .keepAwakeLabel) ?? "Off"
        lastLiveDownBps = try container.decodeIfPresent(Double.self, forKey: .lastLiveDownBps) ?? 0
        lastLiveUpBps = try container.decodeIfPresent(Double.self, forKey: .lastLiveUpBps) ?? 0
        lastLiveUpdatedAt = try container.decodeIfPresent(Date.self, forKey: .lastLiveUpdatedAt)
        isWidgetSpeedTestRunning = try container.decodeIfPresent(Bool.self, forKey: .isWidgetSpeedTestRunning) ?? false
        widgetSpeedTestError = try container.decodeIfPresent(String.self, forKey: .widgetSpeedTestError)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}
