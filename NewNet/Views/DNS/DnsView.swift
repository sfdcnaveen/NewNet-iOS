import SwiftUI

public struct DnsView: View {
    @Environment(\.colorScheme) private var colorScheme
    private let client = DnsClient()

    @State private var benchmarkResults: [DnsBenchmarkResult] = []
    @State private var isBenchmarking = false

    @State private var lookupDomain = "example.com"
    @State private var selectedRecordType: DnsRecordType = .A
    @State private var selectedResolver: DnsResolverPreset = DnsResolverPreset.jsonCapable[0]
    @State private var lookupResult: DnsLookupResult?
    @State private var lookupError: String?
    @State private var isLookingUp = false

    @State private var hijackDomain = "example.com"
    @State private var hijackReport: DnsHijackReport?
    @State private var hijackError: String?
    @State private var isCheckingHijack = false

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    benchmarkCard
                    recordLookupCard
                    hijackCheckCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(NewNetTheme.screenBackground(for: colorScheme))
            .navigationTitle("DNS")
        }
    }

    // MARK: - DoH Benchmark

    private var benchmarkCard: some View {
        let maxLatency = benchmarkResults.compactMap(\.latencyMs).max() ?? 100

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(
                title: "DoH Benchmark",
                systemImage: "speedometer",
                trailing: AnyView(
                    Button(isBenchmarking ? "Testing…" : "Run") {
                        Task { await runBenchmark() }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(isBenchmarking)
                )
            )

            Text("Measures RFC 8484 wire-format DNS-over-HTTPS median RTT across 5 resolvers (warm-up discarded).")
                .font(.caption)
                .foregroundStyle(.secondary)

            if isBenchmarking && benchmarkResults.isEmpty {
                HStack {
                    ProgressView()
                    Text("Benchmarking resolvers…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            }

            ForEach(Array(benchmarkResults.enumerated()), id: \.element.id) { index, item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.resolver.name)
                            .font(.subheadline.weight(.semibold))
                        if index == 0 && item.latencyMs != nil {
                            StatusPill("Fastest", color: .green)
                        }
                        Spacer()
                        if let latency = item.latencyMs {
                            Text(LatencyFormatter.milliseconds(latency))
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                        } else {
                            Text(item.error ?? "Failed")
                                .font(.caption)
                                .foregroundStyle(.red)
                                .lineLimit(1)
                        }
                    }

                    if let latency = item.latencyMs {
                        GeometryReader { geo in
                            let fraction = max(min(latency / max(maxLatency, 1), 1.0), 0.06)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.primary.opacity(0.08))
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(index == 0 ? Color.green : Color.accentColor)
                                        .frame(width: geo.size.width * fraction)
                                }
                        }
                        .frame(height: 6)
                    }

                    Text(item.resolver.tagline)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
        .glassCard()
    }

    // MARK: - Record Lookup

    private var recordLookupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(title: "Record Lookup", systemImage: "magnifyingglass")

            HStack(spacing: 8) {
                TextField("example.com", text: $lookupDomain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit { Task { await runLookup() } }

                Button(isLookingUp ? "…" : "Lookup") {
                    Task { await runLookup() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(isLookingUp)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(DnsRecordType.allCases) { type in
                        let selected = selectedRecordType == type
                        Button(type.rawValue) {
                            selectedRecordType = type
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .background(selected ? Color.accentColor : Color.primary.opacity(0.08), in: Capsule())
                    }
                }
            }

            Picker("Resolver", selection: $selectedResolver) {
                ForEach(DnsResolverPreset.jsonCapable) { resolver in
                    Text(resolver.name).tag(resolver)
                }
            }
            .pickerStyle(.segmented)

            if let error = lookupError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let result = lookupResult {
                Divider()
                HStack {
                    Text("\(result.domain) • \(result.recordType.rawValue)")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if result.dnssecAuthenticated {
                        StatusPill("DNSSEC", systemImage: "checkmark.seal.fill", color: .green)
                    }
                    Text(LatencyFormatter.milliseconds(result.latencyMs))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                if result.records.isEmpty {
                    Text("No \(result.recordType.rawValue) records returned (RCODE \(result.rcode)).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(result.records) { record in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                StatusPill(record.typeLabel, color: .accentColor)
                                Spacer()
                                Text("TTL \(record.ttlSeconds)s")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Text(record.data)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .glassCard()
    }

    // MARK: - Hijack / Filtering Check

    private var hijackCheckCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(title: "Hijack & Filtering Check", systemImage: "shield.lefthalf.filled")

            Text("Compares your device's system DNS (getaddrinfo) against Cloudflare DNS-over-HTTPS.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                TextField("example.com", text: $hijackDomain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await runHijackCheck() } }

                Button(isCheckingHijack ? "…" : "Check") {
                    Task { await runHijackCheck() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isCheckingHijack)
            }

            if let error = hijackError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let report = hijackReport {
                Divider()
                HStack {
                    Text(report.domain)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    StatusPill(report.status.rawValue, color: NewNetTheme.statusColor(report.status))
                }
                Text(report.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("SYSTEM DNS")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(report.systemIPs, id: \.self) { ip in
                            Text(ip).font(.caption.monospaced())
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("CLOUDFLARE DoH")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(report.dohIPs, id: \.self) { ip in
                            Text(ip).font(.caption.monospaced())
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .glassCard()
    }

    // MARK: - Actions

    private func runBenchmark() async {
        isBenchmarking = true
        defer { isBenchmarking = false }
        benchmarkResults = await client.benchmarkAll()
    }

    private func runLookup() async {
        isLookingUp = true
        lookupError = nil
        defer { isLookingUp = false }
        do {
            lookupResult = try await client.lookup(
                domain: lookupDomain,
                recordType: selectedRecordType,
                resolver: selectedResolver
            )
        } catch {
            lookupError = error.localizedDescription
        }
    }

    private func runHijackCheck() async {
        isCheckingHijack = true
        hijackError = nil
        defer { isCheckingHijack = false }
        do {
            hijackReport = try await client.checkHijack(domain: hijackDomain)
        } catch {
            hijackError = error.localizedDescription
        }
    }
}
