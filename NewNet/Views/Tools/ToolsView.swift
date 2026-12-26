import SwiftUI

public struct ToolsView: View {
    @Environment(SharedStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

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

    private var accent: Color { store.accentTheme.color }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: NewNetLayout.Spacing.md) {
                    Picker("Tool Section", selection: $selectedSection) {
                        ForEach(ToolSection.allCases) { section in
                            Text(section.rawValue).tag(section)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: horizontalSizeClass == .regular ? NewNetLayout.Width.readableMax : .infinity)

                    switch selectedSection {
                    case .probe:
                        probeSection
                            .frame(maxWidth: horizontalSizeClass == .regular ? NewNetLayout.Width.readableMax : .infinity)
                    case .tlsWeb:
                        tlsAndWebSection
                    case .lookup:
                        lookupSection
                    }
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? NewNetLayout.Width.twoColumnMax : .infinity)
                .padding(.horizontal, NewNetLayout.horizontalPadding(for: horizontalSizeClass))
                .padding(.vertical, NewNetLayout.Spacing.sm)
                .frame(maxWidth: .infinity)
            }
            .background(NewNetTheme.screenBackground)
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
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "TCP / HTTPS Probe") {
                if (probeResult != nil || !probeSamples.isEmpty) && !isProbing {
                    ResetButton("Reset") {
                        probeResult = nil
                        probeSamples = []
                    }
                    .accessibilityLabel("Reset probe results")
                }
            }

            Text("TCP 443 connect latency or HTTPS time-to-first-byte.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "cloudflare.com",
                    text: $probeHost,
                    keyboardType: .URL,
                    submitLabel: .go,
                    accessibilityLabel: "Host name for probe"
                ) {
                    Task { await runProbe() }
                }

                Button {
                    Task { await runProbe() }
                } label: {
                    AsyncActionLabel("Ping", loadingTitle: "Probing…", isLoading: isProbing)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(isProbing)
            }

            Picker("Mode", selection: $probeMode) {
                ForEach(ProbeMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if let result = probeResult {
                Divider()
                MetricGrid {
                    MetricTile(title: "Average", value: LatencyFormatter.milliseconds(result.avgMs))
                    MetricTile(
                        title: "Min / Max",
                        value: "\(LatencyFormatter.milliseconds(result.minMs)) / \(LatencyFormatter.milliseconds(result.maxMs))"
                    )
                    MetricTile(title: "Jitter", value: LatencyFormatter.milliseconds(result.jitterMs))
                    MetricTile(title: "Loss", value: String(format: "%.0f%%", result.lossPercent))
                }
            }

            if !probeSamples.isEmpty {
                Divider()
                ForEach(Array(probeSamples.enumerated()), id: \.element.id) { index, sample in
                    HStack {
                        Text("Sample \(sample.sequence)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let ms = sample.latencyMs {
                            Text(LatencyFormatter.milliseconds(ms))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.primary)
                        } else {
                            Text(sample.error ?? "Failed")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.vertical, NewNetLayout.Spacing.xxs)
                    .accessibilityElement(children: .combine)
                    if index < probeSamples.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .surfaceCard()
    }

    // MARK: - TLS & Web

    private var tlsAndWebSection: some View {
        Group {
            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: NewNetLayout.Spacing.md) {
                    tlsInspectorCard
                    httpsProbeCard
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: NewNetLayout.Spacing.md) {
                    tlsInspectorCard
                    httpsProbeCard
                }
            }
        }
    }

    private var tlsInspectorCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "TLS Inspector") {
                if (tlsReport != nil || tlsError != nil) && !isInspectingTLS {
                    ResetButton("Reset") {
                        tlsReport = nil
                        tlsError = nil
                    }
                    .accessibilityLabel("Reset TLS inspection results")
                }
            }

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "apple.com",
                    text: $tlsHost,
                    keyboardType: .URL,
                    submitLabel: .go,
                    accessibilityLabel: "Host name for TLS inspection"
                ) {
                    Task { await runTLSInspection() }
                }

                Button {
                    Task { await runTLSInspection() }
                } label: {
                    AsyncActionLabel("Inspect", loadingTitle: "Inspecting…", isLoading: isInspectingTLS)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(isInspectingTLS)
            }

            if let error = tlsError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let report = tlsReport {
                Divider()
                HStack(spacing: NewNetLayout.Spacing.xs) {
                    Text(report.subjectSummary)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                    Spacer(minLength: NewNetLayout.Spacing.xs)
                    StatusLabel(
                        report.isTrusted ? "Trusted" : "Untrusted",
                        systemImage: report.isTrusted ? "checkmark.shield" : "xmark.shield",
                        iconColor: report.isTrusted ? .secondary : .red,
                        textColor: report.isTrusted ? .secondary : .red
                    )
                }
                MetricGrid {
                    MetricTile(title: "Protocol", value: report.protocolVersion)
                    MetricTile(title: "Handshake", value: LatencyFormatter.milliseconds(report.handshakeMs))
                    MetricTile(title: "Cipher Suite", value: report.cipherSuite)
                    MetricTile(title: "Chain Depth", value: "\(report.certificateCount)")
                }
                if !report.chainSummaries.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                        SectionLabel("Certificate Chain")
                        ForEach(Array(report.chainSummaries.enumerated()), id: \.offset) { idx, cert in
                            Text("\(idx + 1). \(cert)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .surfaceCard()
    }

    private var httpsProbeCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "HTTPS Probe") {
                if (httpsResult != nil || httpsError != nil) && !isProbingHTTPS {
                    ResetButton("Reset") {
                        httpsResult = nil
                        httpsError = nil
                    }
                    .accessibilityLabel("Reset HTTPS probe results")
                }
            }

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "https://www.apple.com",
                    text: $httpsURL,
                    keyboardType: .URL,
                    submitLabel: .go,
                    accessibilityLabel: "URL for HTTPS probe"
                ) {
                    Task { await runHTTPSProbe(url: httpsURL) }
                }

                Button {
                    Task { await runHTTPSProbe(url: httpsURL) }
                } label: {
                    AsyncActionLabel("Probe", loadingTitle: "Probing…", isLoading: isProbingHTTPS)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .disabled(isProbingHTTPS)
            }

            if let error = httpsError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let res = httpsResult {
                Divider()
                MetricGrid {
                    MetricTile(title: "Status", value: "\(res.statusCode)")
                    MetricTile(title: "TTFB", value: LatencyFormatter.milliseconds(res.ttfbMs))
                    MetricTile(title: "Protocol", value: res.httpProtocol)
                    MetricTile(title: "Redirects", value: "\(res.redirectCount)")
                }
                if !res.keyHeaders.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xs) {
                        SectionLabel("Response Headers")
                        ForEach(res.keyHeaders) { header in
                            KeyValueRow(label: header.name, value: header.value, monospaced: true)
                        }
                    }
                }
            }
        }
        .surfaceCard()
    }

    // MARK: - Lookup (RDAP + Offline Subnet Calculator)

    private var lookupSection: some View {
        Group {
            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: NewNetLayout.Spacing.md) {
                    rdapCard
                    subnetCard
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: NewNetLayout.Spacing.md) {
                    rdapCard
                    subnetCard
                }
            }
        }
    }

    private var rdapCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "RDAP WHOIS") {
                if (rdapReport != nil || rdapError != nil) && !isLookingUpRDAP {
                    ResetButton("Reset") {
                        rdapReport = nil
                        rdapError = nil
                    }
                    .accessibilityLabel("Reset RDAP lookup results")
                }
            }

            Text("Queries https://rdap.org for domain or IP registration details.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "cloudflare.com or 1.1.1.1",
                    text: $rdapQuery,
                    keyboardType: .URL,
                    submitLabel: .search,
                    accessibilityLabel: "Domain or IP address for RDAP lookup"
                ) {
                    Task { await runRDAP() }
                }

                Button {
                    Task { await runRDAP() }
                } label: {
                    AsyncActionLabel("Lookup", loadingTitle: "Querying…", isLoading: isLookingUpRDAP)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(isLookingUpRDAP)
            }

            if let error = rdapError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let report = rdapReport {
                Divider()
                MetricGrid {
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
                    Divider()
                    VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                        SectionLabel("Nameservers")
                        Text(report.nameservers.joined(separator: ", "))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                if !report.events.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                        SectionLabel("Events")
                        ForEach(report.events.prefix(4), id: \.self) { event in
                            Text(event)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .surfaceCard()
    }

    private var subnetCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "Subnet Calculator") {
                if subnetResult != nil || subnetError != nil {
                    ResetButton("Reset") {
                        subnetInput = "192.168.1.0/24"
                        subnetResult = nil
                        subnetError = nil
                    }
                    .accessibilityLabel("Reset subnet calculator")
                } else {
                    Text("Offline")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "192.168.1.0/24",
                    text: $subnetInput,
                    keyboardType: .numbersAndPunctuation,
                    submitLabel: .done,
                    accessibilityLabel: "IPv4 CIDR block"
                ) {
                    calculateSubnet()
                }

                Button {
                    calculateSubnet()
                } label: {
                    Text("Calculate")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
            }

            if let error = subnetError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let sub = subnetResult {
                Divider()
                MetricGrid {
                    MetricTile(title: "Network", value: sub.networkAddress)
                    MetricTile(title: "Broadcast", value: sub.broadcastAddress)
                    MetricTile(title: "Mask", value: sub.subnetMask, subtitle: "/\(sub.prefixLength)")
                    MetricTile(title: "Usable Hosts", value: "\(sub.usableHosts)", subtitle: "\(sub.totalAddresses) total")
                    MetricTile(title: "First Usable", value: sub.firstUsableHost)
                    MetricTile(title: "Last Usable", value: sub.lastUsableHost)
                }
                Divider()
                Text("\(sub.addressClass) • \(sub.isPrivate ? "Private (RFC 1918)" : "Public")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .surfaceCard()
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
