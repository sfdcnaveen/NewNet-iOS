import Darwin
import Foundation
import Network
import Observation

/// Zero-permission connection inspector combining:
/// - NWPathMonitor for active transport, expensive/constrained flags, and interface changes
/// - getifaddrs for local IPv4/CIDR and IPv6 addresses on en0 / pdp_ip0 / utun
/// - Cloudflare /cdn-cgi/trace over HTTPS for public IP, PoP (colo), country code, TLS/HTTP protocol
/// - https://cp.cloudflare.com/generate_204 for captive portal detection
@MainActor
@Observable
public final class ConnectionInfoProvider {
    public private(set) var snapshot: ConnectionSnapshot
    public private(set) var isRefreshing: Bool = false
    public private(set) var lastError: String?

    private let store: SharedStore
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.newnet.ios.pathmonitor")
    private var previousTransport: NetworkTransport?

    public init(store: SharedStore) {
        self.store = store
        self.snapshot = store.connectionSnapshot
        startMonitoring()
    }

    deinit {
        monitor.cancel()
    }

    private func startMonitoring() {
        monitor.pathUpdateHandler = { [weak self] path in
            let transport = Self.resolveTransport(from: path)
            let isConnected = path.status == .satisfied
            let isExpensive = path.isExpensive
            let isConstrained = path.isConstrained
            let interfaceName = path.availableInterfaces.first?.name ?? "—"
            let isVPN = Self.isScopedVPNActive()

            Task { @MainActor [weak self] in
                guard let self else { return }
                let local = Self.readLocalAddresses(preferredInterface: interfaceName)
                var updated = self.snapshot
                updated.transport = transport
                updated.isConnected = isConnected
                updated.isExpensive = isExpensive
                updated.isConstrained = isConstrained
                updated.isVPNActive = isVPN
                updated.interfaceName = interfaceName
                updated.localIPv4 = local.ipv4
                updated.localCIDR = local.cidr
                updated.localIPv6 = local.ipv6
                updated.updatedAt = Date()

                if !isConnected {
                    updated.captivePortal = .offline
                }

                self.snapshot = updated
                self.store.saveConnectionSnapshot(updated)

                if let prev = self.previousTransport, prev != transport {
                    self.store.recordEvent(
                        title: "Network Changed",
                        detail: "\(prev.rawValue) → \(transport.rawValue)"
                    )
                }
                self.previousTransport = transport
            }
        }
        monitor.start(queue: monitorQueue)
    }

    public func refresh(checkCaptivePortal: Bool = true) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        lastError = nil
        defer { isRefreshing = false }

        let local = Self.readLocalAddresses(preferredInterface: snapshot.interfaceName)
        var updated = snapshot
        updated.localIPv4 = local.ipv4
        updated.localCIDR = local.cidr
        updated.localIPv6 = local.ipv6
        updated.isVPNActive = Self.isScopedVPNActive()
        updated.updatedAt = Date()

        guard snapshot.isConnected else {
            updated.captivePortal = .offline
            snapshot = updated
            store.saveConnectionSnapshot(updated)
            return
        }

        async let traceResult = Self.fetchCloudflareTrace()
        async let captiveResult: CaptivePortalState? = checkCaptivePortal ? Self.probeCaptivePortal() : nil

        let (trace, captive) = await (traceResult, captiveResult)

        if let trace {
            updated.publicIP = trace["ip"]
            updated.colo = trace["colo"]?.uppercased()
            updated.locationCode = trace["loc"]?.uppercased()
            updated.tlsVersion = trace["tls"]
            updated.httpProtocol = trace["http"]
        } else {
            lastError = "Could not reach Cloudflare trace endpoint."
        }

        if let captive {
            updated.captivePortal = captive
        }

        snapshot = updated
        store.saveConnectionSnapshot(updated)
    }

    public func checkCaptivePortalOnly() async {
        guard snapshot.isConnected else {
            var updated = snapshot
            updated.captivePortal = .offline
            snapshot = updated
            store.saveConnectionSnapshot(updated)
            return
        }
        let state = await Self.probeCaptivePortal()
        var updated = snapshot
        updated.captivePortal = state
        updated.updatedAt = Date()
        snapshot = updated
        store.saveConnectionSnapshot(updated)
    }

    // MARK: - Network Helpers

    /// Checks CFNetwork scoped proxy keys for an actual active VPN tunnel interface
    /// (avoiding false positives from iOS system utun interfaces used by Private Relay, Push, or 5G CLAT).
    nonisolated static func isScopedVPNActive() -> Bool {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any],
              let scoped = settings["__SCOPED__"] as? [String: Any] else {
            return false
        }
        let vpnPrefixes = ["tap", "tun", "ppp", "ipsec", "ipsec0", "utun"]
        for key in scoped.keys {
            let lower = key.lowercased()
            if vpnPrefixes.contains(where: { lower.hasPrefix($0) }) {
                return true
            }
        }
        return false
    }

    nonisolated private static func resolveTransport(from path: NWPath) -> NetworkTransport {
        guard path.status == .satisfied else { return .offline }
        if path.usesInterfaceType(.wifi) { return .wifi }
        if path.usesInterfaceType(.cellular) { return .cellular }
        if path.usesInterfaceType(.wiredEthernet) { return .ethernet }
        return .other
    }

    nonisolated static func fetchCloudflareTrace() async -> [String: String]? {
        guard let url = URL(string: "https://speed.cloudflare.com/cdn-cgi/trace") else { return nil }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 6

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }

        var map: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                map[String(parts[0]).trimmingCharacters(in: .whitespaces)] =
                    String(parts[1]).trimmingCharacters(in: .whitespaces)
            }
        }
        return map.isEmpty ? nil : map
    }

    nonisolated static func probeCaptivePortal() async -> CaptivePortalState {
        guard let url = URL(string: "https://cp.cloudflare.com/generate_204") else { return .unknown }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 5

        let delegate = NoRedirectDelegate()
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .unknown }
            if http.statusCode == 204 {
                return .open
            } else if (300..<400).contains(http.statusCode) || http.statusCode == 200 {
                return .captive
            }
            return .unknown
        } catch {
            return .offline
        }
    }

    nonisolated static func readLocalAddresses(
        preferredInterface: String
    ) -> (ipv4: String?, cidr: String?, ipv6: String?, hasTunnelInterface: Bool) {
        var ifaddrPointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPointer) == 0, let firstAddr = ifaddrPointer else {
            return (nil, nil, nil, false)
        }
        defer { freeifaddrs(ifaddrPointer) }

        var ipv4: String?
        var cidr: String?
        var ipv6: String?
        var fallbackIPv4: String?
        var fallbackCIDR: String?
        var fallbackIPv6: String?
        var hasTunnel = false

        var pointer: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let addr = pointer {
            defer { pointer = addr.pointee.ifa_next }
            guard let sockaddr = addr.pointee.ifa_addr else { continue }
            let name = String(cString: addr.pointee.ifa_name)
            let flags = Int32(addr.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            guard isUp && !isLoopback else { continue }

            if name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp") {
                hasTunnel = true
            }

            let family = sockaddr.pointee.sa_family
            if family == sa_family_t(AF_INET) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sockaddr, socklen_t(sockaddr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    var prefixText = ""
                    if let netmask = addr.pointee.ifa_netmask {
                        var maskHost = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        if getnameinfo(netmask, socklen_t(netmask.pointee.sa_len), &maskHost, socklen_t(maskHost.count), nil, 0, NI_NUMERICHOST) == 0 {
                            let maskString = String(cString: maskHost)
                            if let prefix = SubnetCalculator.maskPrefixLength(from: maskString) {
                                prefixText = "/\(prefix)"
                            }
                        }
                    }
                    let formattedCIDR = "\(ip)\(prefixText)"
                    if name == preferredInterface || (ipv4 == nil && (name == "en0" || name == "pdp_ip0")) {
                        ipv4 = ip
                        cidr = formattedCIDR
                    } else if fallbackIPv4 == nil {
                        fallbackIPv4 = ip
                        fallbackCIDR = formattedCIDR
                    }
                }
            } else if family == sa_family_t(AF_INET6) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sockaddr, socklen_t(sockaddr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    var ip = String(cString: host)
                    if let pct = ip.firstIndex(of: "%") {
                        ip = String(ip[..<pct])
                    }
                    let isLinkLocal = ip.lowercased().hasPrefix("fe80:")
                    if name == preferredInterface || (!isLinkLocal && (name == "en0" || name == "pdp_ip0")) {
                        if ipv6 == nil || (ipv6?.lowercased().hasPrefix("fe80:") == true && !isLinkLocal) {
                            ipv6 = ip
                        }
                    } else if fallbackIPv6 == nil && !isLinkLocal {
                        fallbackIPv6 = ip
                    }
                }
            }
        }

        return (ipv4 ?? fallbackIPv4, cidr ?? fallbackCIDR, ipv6 ?? fallbackIPv6, hasTunnel)
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
