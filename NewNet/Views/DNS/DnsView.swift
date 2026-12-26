import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct DnsView: View {
    @Environment(SharedStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let client = DnsClient()

    @State private var benchmarkResults: [DnsBenchmarkResult] = []
    @State private var isBenchmarking = false
    @State private var copiedResolverNote: String?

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

    private var accent: Color { store.accentTheme.color }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: NewNetLayout.Spacing.md) {
                    benchmarkCard

                    if horizontalSizeClass == .regular {
                        HStack(alignment: .top, spacing: NewNetLayout.Spacing.md) {
                            recordLookupCard
                            hijackCheckCard
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        recordLookupCard
                        hijackCheckCard
                    }
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? NewNetLayout.Width.twoColumnMax : .infinity)
                .padding(.horizontal, NewNetLayout.horizontalPadding(for: horizontalSizeClass))
                .padding(.vertical, NewNetLayout.Spacing.sm)
                .frame(maxWidth: .infinity)
            }
            .background(NewNetTheme.screenBackground)
            .navigationTitle("DNS")
        }
    }

    // MARK: - DoH Benchmark

    private var benchmarkCard: some View {
        let maxLatency = benchmarkResults.compactMap(\.latencyMs).max() ?? 100

        return VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "DoH Benchmark") {
                HStack(spacing: NewNetLayout.Spacing.xs) {
                    if !benchmarkResults.isEmpty && !isBenchmarking {
                        Button {
                            benchmarkResults = []
                            copiedResolverNote = nil
                        } label: {
                            Text("Clear")
                                .font(.subheadline.weight(.medium))
                                .frame(minWidth: 56, minHeight: 20)
                        }
                        .buttonStyle(.bordered)
                        .tint(.primary)
                        .controlSize(.regular)
                        .accessibilityLabel("Clear benchmark results")
                    }

                    Button {
                        Task { await runBenchmark() }
                    } label: {
                        AsyncActionLabel("Run", loadingTitle: "Testing…", isLoading: isBenchmarking)
                            .font(.subheadline.weight(.medium))
                            .frame(minWidth: 56, minHeight: 20)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.regular)
                    .disabled(isBenchmarking)
                    .accessibilityLabel(isBenchmarking ? "Benchmarking DNS resolvers" : "Run DoH benchmark")
                }
            }

            Text("Compares RFC 8484 DNS-over-HTTPS median RTT across 5 resolvers.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if benchmarkResults.isEmpty && !isBenchmarking {
                Text("Tap Run to measure resolver latency on your current connection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, NewNetLayout.Spacing.xxs)
            }

            if isBenchmarking && benchmarkResults.isEmpty {
                HStack(spacing: NewNetLayout.Spacing.xs) {
                    ProgressView()
                    Text("Benchmarking resolvers…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, NewNetLayout.Spacing.xs)
            }

            ForEach(Array(benchmarkResults.enumerated()), id: \.element.id) { index, item in
                let isFastest = index == 0 && item.latencyMs != nil
                VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                    HStack(spacing: NewNetLayout.Spacing.xs) {
                        Text(item.resolver.name)
                            .font(.subheadline.weight(isFastest ? .semibold : .regular))
                        if isFastest {
                            Text("Fastest")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: NewNetLayout.Spacing.xs)
                        if let latency = item.latencyMs {
                            Text(LatencyFormatter.milliseconds(latency))
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                        } else {
                            Text(item.error ?? "Failed")
                                .font(.caption)
                                .foregroundStyle(.red)
                                .lineLimit(2)
                        }
                    }

                    if let latency = item.latencyMs {
                        GeometryReader { geo in
                            let fraction = max(min(latency / max(maxLatency, 1), 1.0), 0.06)
                            RoundedRectangle(cornerRadius: NewNetLayout.Radius.bar, style: .continuous)
                                .fill(Color(.tertiarySystemFill))
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: NewNetLayout.Radius.bar, style: .continuous)
                                        .fill(isFastest ? accent : Color(.tertiaryLabel))
                                        .frame(width: geo.size.width * fraction)
                                }
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                    }

                    Text(item.resolver.tagline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, NewNetLayout.Spacing.xl)
                }
                .padding(.vertical, NewNetLayout.Spacing.xxs)
                .overlay(alignment: .bottomTrailing) {
                    Menu {
                        if let ip = Self.resolverIP(item.resolver) {
                            Button {
                                copyDNS(ip, label: "\(item.resolver.name) IP")
                            } label: {
                                Label("Copy IP (\(ip))", systemImage: "doc.on.doc")
                            }
                        }
                        Button {
                            copyDNS(item.resolver.host, label: "\(item.resolver.name) Hostname")
                        } label: {
                            Label("Copy Hostname", systemImage: "network")
                        }
                        Button {
                            copyDNS(item.resolver.dohURLString, label: "\(item.resolver.name) DoH URL")
                        } label: {
                            Label("Copy DoH URL", systemImage: "link")
                        }
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, NewNetLayout.Spacing.xxs)
                            .padding(.leading, NewNetLayout.Spacing.sm)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Copy \(item.resolver.name) DNS settings")
                }
                .accessibilityElement(children: .contain)

                if index < benchmarkResults.count - 1 {
                    Divider()
                }
            }

            if let note = copiedResolverNote {
                Label("Copied \(note)", systemImage: "checkmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, NewNetLayout.Spacing.xxs)
            }
        }
        .surfaceCard()
    }

    // MARK: - Record Lookup

    private var recordLookupCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "Record Lookup") {
                if lookupResult != nil || lookupError != nil {
                    ResetButton("Reset") {
                        lookupResult = nil
                        lookupError = nil
                    }
                    .accessibilityLabel("Reset record lookup results")
                }
            }

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "example.com",
                    text: $lookupDomain,
                    keyboardType: .URL,
                    submitLabel: .search,
                    accessibilityLabel: "Domain name for DNS lookup"
                ) {
                    Task { await runLookup() }
                }

                Button {
                    Task { await runLookup() }
                } label: {
                    AsyncActionLabel("Lookup", loadingTitle: "Querying…", isLoading: isLookingUp)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .disabled(isLookingUp)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: NewNetLayout.Spacing.xs) {
                    ForEach(DnsRecordType.allCases) { type in
                        let selected = selectedRecordType == type
                        Button {
                            selectedRecordType = type
                        } label: {
                            Text(type.rawValue)
                                .font(.caption.weight(selected ? .semibold : .regular))
                                .padding(.horizontal, NewNetLayout.Spacing.sm)
                                .padding(.vertical, NewNetLayout.Spacing.xs)
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .background(
                                    selected ? accent : Color(.tertiarySystemFill),
                                    in: RoundedRectangle(cornerRadius: NewNetLayout.Radius.inner, style: .continuous)
                                )
                                .frame(minWidth: NewNetLayout.HitTarget.minimum, minHeight: NewNetLayout.HitTarget.minimum)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(type.rawValue) record, \(type.shortMeaning)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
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
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let result = lookupResult {
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: NewNetLayout.Spacing.xs) {
                        Text("\(result.domain) • \(result.recordType.rawValue)")
                            .font(.subheadline.weight(.medium))
                        Spacer(minLength: NewNetLayout.Spacing.xs)
                        if result.dnssecAuthenticated {
                            StatusLabel("DNSSEC", systemImage: "checkmark.seal", iconColor: .secondary)
                        }
                        Text(LatencyFormatter.milliseconds(result.latencyMs))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                        Text("\(result.domain) • \(result.recordType.rawValue)")
                            .font(.subheadline.weight(.medium))
                        HStack(spacing: NewNetLayout.Spacing.sm) {
                            if result.dnssecAuthenticated {
                                StatusLabel("DNSSEC", systemImage: "checkmark.seal", iconColor: .secondary)
                            }
                            Text(LatencyFormatter.milliseconds(result.latencyMs))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if result.records.isEmpty {
                    Text("No \(result.recordType.rawValue) records returned (RCODE \(result.rcode)).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(result.records.enumerated()), id: \.element.id) { index, record in
                        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                            HStack {
                                Text(record.typeLabel)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("TTL \(record.ttlSeconds)s")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Text(record.data)
                                .font(.caption.monospaced())
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, NewNetLayout.Spacing.xs)
                        if index < result.records.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .surfaceCard()
    }

    // MARK: - Hijack / Filtering Check

    private var hijackCheckCard: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
            SectionHeaderRow(title: "Hijack & Filtering Check") {
                if hijackReport != nil || hijackError != nil {
                    ResetButton("Reset") {
                        hijackReport = nil
                        hijackError = nil
                    }
                    .accessibilityLabel("Reset hijack check results")
                }
            }

            Text("Compares system DNS (getaddrinfo) against Cloudflare DNS-over-HTTPS.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: NewNetLayout.Spacing.xs) {
                NewNetSearchBar(
                    "example.com",
                    text: $hijackDomain,
                    keyboardType: .URL,
                    submitLabel: .go,
                    accessibilityLabel: "Domain name for hijack check"
                ) {
                    Task { await runHijackCheck() }
                }

                Button {
                    Task { await runHijackCheck() }
                } label: {
                    AsyncActionLabel("Check", loadingTitle: "Checking…", isLoading: isCheckingHijack)
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .disabled(isCheckingHijack)
            }

            if let error = hijackError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let report = hijackReport {
                Divider()
                HStack(spacing: NewNetLayout.Spacing.xs) {
                    Text(report.domain)
                        .font(.subheadline.weight(.medium))
                    Spacer(minLength: NewNetLayout.Spacing.xs)
                    StatusLabel(
                        report.status.rawValue,
                        systemImage: NewNetTheme.statusIcon(report.status),
                        iconColor: NewNetTheme.statusColor(report.status),
                        textColor: report.status == .intercepted || report.status == .differentIPs ? .primary : .secondary
                    )
                }
                Text(report.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: NewNetLayout.Spacing.sm) {
                        ipColumn(title: "System DNS", ips: report.systemIPs)
                        Divider()
                        ipColumn(title: "Cloudflare DoH", ips: report.dohIPs)
                    }
                } else {
                    HStack(alignment: .top, spacing: NewNetLayout.Spacing.md) {
                        ipColumn(title: "System DNS", ips: report.systemIPs)
                        ipColumn(title: "Cloudflare DoH", ips: report.dohIPs)
                    }
                }
            }
        }
        .surfaceCard()
    }

    private func ipColumn(title: String, ips: [String]) -> some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
            SectionLabel(title)
            if ips.isEmpty {
                Text("None")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(ips, id: \.self) { ip in
                    Text(ip)
                        .font(.caption.monospaced())
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    private func copyDNS(_ value: String, label: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        UIAccessibility.post(notification: .announcement, argument: "Copied \(label)")
        #endif
        copiedResolverNote = label
        Task {
            try? await Task.sleep(for: .seconds(2.0))
            if copiedResolverNote == label {
                copiedResolverNote = nil
            }
        }
    }

    private static func resolverIP(_ resolver: DnsResolverPreset) -> String? {
        switch resolver.id {
        case "cloudflare": return "1.1.1.1"
        case "google": return "8.8.8.8"
        case "quad9": return "9.9.9.9"
        case "opendns": return "208.67.222.222"
        case "adguard": return "94.140.14.14"
        default: return nil
        }
    }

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
