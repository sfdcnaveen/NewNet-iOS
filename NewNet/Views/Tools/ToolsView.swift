import SwiftUI

public struct ToolsView: View {
    @Environment(SharedStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    enum ToolSection: String, CaseIterable, Identifiable {
        case probe = "Probe"
        case tlsWeb = "TLS & Web"
        case lookup = "Lookup"
        var id: String { rawValue }
    }

    @State private var selectedSection: ToolSection = .probe

    // Probe state
    private let pingClient = TcpPingClient()
    @State private var probeHost = "cloudflare.com"
    @State private var probeMode: ProbeMode = .tcp443
    @State private var probeSamples: [PingSample] = []
    @State private var probeResult: PingResult?
    @State private var isProbing = false

    // TLS & Web state
    private let tlsClient = TlsInspectorClient()
    private let httpsClient = HttpsProbeClient()
    @State private var tlsHost = "apple.com"
    @State private var tlsReport: TlsReport?
    @State private var tlsError: String?
    @State private var isInspectingTLS = false

    @State private var httpsURL = "https://www.apple.com"
    @State private var httpsResult: HttpsProbeResult?
    @State private var httpsError: String?
    @State private var isProbingHTTPS = false

    @State private var newEndpointLabel = ""
    @State private var newEndpointURL = ""

    // Lookup state
    private let rdapClient = RdapClient()
    @State private var rdapQuery = "cloudflare.com"
    @State private var rdapReport: RdapReport?
    @State private var rdapError: String?
    @State private var isLookingUpRDAP = false

    @State private var subnetInput = "192.168.1.0/24"
    @State private var subnetResult: SubnetResult?
    @State private var subnetError: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Tool Section", selection: $selectedSection) {
                        ForEach(ToolSection.allCases) { section in
                            Text(section.rawValue).tag(section)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch selectedSection {
                    case .probe:
                        probeSection
                    case .tlsWeb:
                        tlsAndWebSection
                    case .lookup:
                        lookupSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(NewNetTheme.screenBackground(for: colorScheme))
            .navigationTitle("Tools")
            .onAppear {
                if subnetResult == nil {
                    calculateSubnet()
                }
            }
        }
    }

    // MARK: - Probe (TCP 443 & HTTPS TTFB)

    private var probeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(title: "TCP / HTTPS Probe", systemImage: "waveform.path.ecg")

            Text("Measures TCP 443 connect latency or HTTPS HEAD time-to-first-byte without ICMP or private APIs.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("cloudflare.com", text: $probeHost)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await runProbe() } }

                Button(isProbing ? "…" : "Ping") {
                    Task { await runProbe() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isProbing)
            }

            Picker("Mode", selection: $probeMode) {
                ForEach(ProbeMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if let result = probeResult {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    MetricTile(title: "Avg", value: LatencyFormatter.milliseconds(result.avgMs), tint: .accentColor)
                    MetricTile(title: "Min / Max", value: "\(LatencyFormatter.milliseconds(result.minMs)) / \(LatencyFormatter.milliseconds(result.maxMs))")
                    MetricTile(title: "Jitter", value: LatencyFormatter.milliseconds(result.jitterMs))
                    MetricTile(title: "Loss", value: String(format: "%.0f%%", result.lossPercent), tint: result.lossPercent > 0 ? .red : .green)
                }
            }

            if !probeSamples.isEmpty {
                Divider()
                ForEach(probeSamples) { sample in
                    HStack {
                        Text("#\(sample.sequence)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let ms = sample.latencyMs {
                            Text(LatencyFormatter.milliseconds(ms))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                        } else {
                            Text(sample.error ?? "Failed")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
        }
        .glassCard()
    }

    // MARK: - TLS & Web

    private var tlsAndWebSection: some View {
        VStack(spacing: 16) {
            // TLS Inspector
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderRow(title: "TLS Inspector", systemImage: "lock.shield")

                HStack(spacing: 8) {
                    TextField("apple.com", text: $tlsHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await runTLSInspection() } }

                    Button(isInspectingTLS ? "…" : "Inspect") {
                        Task { await runTLSInspection() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isInspectingTLS)
                }

                if let error = tlsError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }

                if let report = tlsReport {
                    Divider()
                    HStack {
                        Text(report.subjectSummary)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        StatusPill(
                            report.isTrusted ? "Trusted" : "Untrusted",
                            systemImage: report.isTrusted ? "checkmark.shield.fill" : "xmark.shield.fill",
                            color: report.isTrusted ? .green : .red
                        )
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        MetricTile(title: "Protocol", value: report.protocolVersion)
                        MetricTile(title: "Handshake", value: LatencyFormatter.milliseconds(report.handshakeMs))
                        MetricTile(title: "Cipher Suite", value: report.cipherSuite)
                        MetricTile(title: "Chain Depth", value: "\(report.certificateCount)")
                    }
                    if !report.chainSummaries.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CERTIFICATE CHAIN")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(Array(report.chainSummaries.enumerated()), id: \.offset) { idx, cert in
                                Text("\(idx + 1). \(cert)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .glassCard()

            // HTTPS Probe
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderRow(title: "HTTPS Probe", systemImage: "globe")

                HStack(spacing: 8) {
                    TextField("https://www.apple.com", text: $httpsURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await runHTTPSProbe(url: httpsURL) } }

                    Button(isProbingHTTPS ? "…" : "Probe") {
                        Task { await runHTTPSProbe(url: httpsURL) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isProbingHTTPS)
                }

                if let error = httpsError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }

                if let res = httpsResult {
                    Divider()
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        MetricTile(
                            title: "Status",
                            value: "\(res.statusCode)",
                            tint: (200..<300).contains(res.statusCode) ? .green : .orange
                        )
                        MetricTile(title: "TTFB", value: LatencyFormatter.milliseconds(res.ttfbMs))
                        MetricTile(title: "Protocol", value: res.httpProtocol)
                        MetricTile(title: "Redirects", value: "\(res.redirectCount)")
                    }
                    if !res.keyHeaders.isEmpty {
                        ForEach(res.keyHeaders) { header in
                            HStack(alignment: .top) {
                                Text(header.name)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 110, alignment: .leading)
                                Text(header.value)
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                Spacer()
                            }
                        }
                    }
                }
            }
            .glassCard()

            // Saved Endpoints
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderRow(title: "Saved Endpoints", systemImage: "bookmark")

                ForEach(store.savedEndpoints) { endpoint in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(endpoint.label)
                                .font(.subheadline.weight(.semibold))
                            Text(endpoint.urlString)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if let status = endpoint.lastStatusCode {
                            StatusPill(
                                "\(status)",
                                color: (200..<300).contains(status) ? .green : .orange
                            )
                        }
                        Button("Check") {
                            Task { await checkSavedEndpoint(endpoint) }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Button(role: .destructive) {
                            store.removeEndpoint(id: endpoint.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }

                Divider()
                HStack(spacing: 8) {
                    TextField("Label", text: $newEndpointLabel)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 110)
                    TextField("https://...", text: $newEndpointURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        store.addEndpoint(label: newEndpointLabel, urlString: newEndpointURL)
                        newEndpointLabel = ""
                        newEndpointURL = ""
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .disabled(newEndpointURL.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .glassCard()
        }
    }

    // MARK: - Lookup (RDAP + Offline Subnet Calculator)

    private var lookupSection: some View {
        VStack(spacing: 16) {
            // RDAP
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderRow(title: "RDAP WHOIS", systemImage: "doc.text.magnifyingglass")

                Text("Queries https://rdap.org for domain or IP registration details.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("cloudflare.com or 1.1.1.1", text: $rdapQuery)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await runRDAP() } }

                    Button(isLookingUpRDAP ? "…" : "Lookup") {
                        Task { await runRDAP() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLookingUpRDAP)
                }

                if let error = rdapError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }

                if let report = rdapReport {
                    Divider()
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        MetricTile(title: "Type", value: report.objectClass)
                        MetricTile(title: "Name", value: report.name ?? report.handle ?? "—")
                        if let registrar = report.registrar {
                            MetricTile(title: "Registrar", value: registrar)
                        }
                        if let country = report.country {
                            MetricTile(title: "Country", value: country)
                        }
                    }
                    if !report.nameservers.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NAMESERVERS")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(report.nameservers.joined(separator: ", "))
                                .font(.caption.monospaced())
                        }
                    }
                    if !report.events.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("EVENTS")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(report.events.prefix(4), id: \.self) { event in
                                Text(event).font(.caption)
                            }
                        }
                    }
                }
            }
            .glassCard()

            // Offline Subnet Calculator
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderRow(
                    title: "Subnet Calculator",
                    systemImage: "number.square",
                    trailing: AnyView(StatusPill("Offline", color: .green))
                )

                HStack(spacing: 8) {
                    TextField("192.168.1.0/24", text: $subnetInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { calculateSubnet() }

                    Button("Calculate") {
                        calculateSubnet()
                    }
                    .buttonStyle(.borderedProminent)
                }

                if let error = subnetError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }

                if let sub = subnetResult {
                    Divider()
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        MetricTile(title: "Network", value: sub.networkAddress)
                        MetricTile(title: "Broadcast", value: sub.broadcastAddress)
                        MetricTile(title: "Mask", value: sub.subnetMask, subtitle: "/\(sub.prefixLength)")
                        MetricTile(title: "Usable Hosts", value: "\(sub.usableHosts)", subtitle: "\(sub.totalAddresses) total")
                        MetricTile(title: "First Usable", value: sub.firstUsableHost)
                        MetricTile(title: "Last Usable", value: sub.lastUsableHost)
                    }
                    HStack {
                        StatusPill(sub.addressClass, color: .accentColor)
                        StatusPill(sub.isPrivate ? "Private / RFC1918" : "Public", color: sub.isPrivate ? .orange : .green)
                    }
                }
            }
            .glassCard()
        }
    }

    // MARK: - Actions

    private func runProbe() async {
        isProbing = true
        probeSamples = []
        probeResult = nil
        defer { isProbing = false }

        let result = await pingClient.probe(host: probeHost, mode: probeMode, port: 443, count: 6) { sample in
            Task { @MainActor in
                probeSamples.append(sample)
            }
        }
        probeResult = result
    }

    private func runTLSInspection() async {
        isInspectingTLS = true
        tlsError = nil
        defer { isInspectingTLS = false }
        do {
            tlsReport = try await tlsClient.inspect(host: tlsHost)
        } catch {
            tlsError = error.localizedDescription
        }
    }

    private func runHTTPSProbe(url: String) async {
        isProbingHTTPS = true
        httpsError = nil
        defer { isProbingHTTPS = false }
        do {
            httpsResult = try await httpsClient.probe(urlString: url)
        } catch {
            httpsError = error.localizedDescription
        }
    }

    private func checkSavedEndpoint(_ endpoint: SavedEndpoint) async {
        if let res = try? await httpsClient.probe(urlString: endpoint.urlString) {
            store.updateEndpointStatus(id: endpoint.id, statusCode: res.statusCode, latencyMs: res.ttfbMs)
        } else {
            store.updateEndpointStatus(id: endpoint.id, statusCode: nil, latencyMs: nil)
        }
    }

    private func runRDAP() async {
        isLookingUpRDAP = true
        rdapError = nil
        defer { isLookingUpRDAP = false }
        do {
            rdapReport = try await rdapClient.lookup(query: rdapQuery)
        } catch {
            rdapError = error.localizedDescription
        }
    }

    private func calculateSubnet() {
        subnetError = nil
        do {
            subnetResult = try SubnetCalculator.calculate(input: subnetInput)
        } catch {
            subnetResult = nil
            subnetError = error.localizedDescription
        }
    }
}
