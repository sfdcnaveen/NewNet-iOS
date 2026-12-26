import Foundation
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Shared App Group storage backing both NewNet and NewNetWidgets.
/// Falls back cleanly to `.standard` if the App Group container is not yet provisioned.
@Observable
public final class SharedStore: @unchecked Sendable {
    public static let appGroupID = "group.com.newnet.ios"
    public static let maxHistoryCount = 20

    private enum Keys {
        static let speedTestHistory = "newnet.speedTestHistory.v1"
        static let ipHistory = "newnet.ipHistory.v1"
        static let eventLog = "newnet.eventLog.v1"
        static let savedEndpoints = "newnet.savedEndpoints.v1"
        static let dataCycle = "newnet.dataCycle.v1"
        static let connectionSnapshot = "newnet.connectionSnapshot.v1"
        static let appearance = "newnet.appearance.v1"
        static let accentTheme = "newnet.accentTheme.v1"
        static let keepAwakeActive = "newnet.keepAwakeActive.v1"
        static let keepAwakeLabel = "newnet.keepAwakeLabel.v1"
        static let widgetSnapshot = "newnet.widgetSnapshot.v1"
    }

    public let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public var speedTestHistory: [SpeedTestResult] = []
    public var ipHistory: [IpHistoryEntry] = []
    public var eventLog: [NetworkEventEntry] = []
    public var savedEndpoints: [SavedEndpoint] = []
    public var dataCycle: DataUsageCycle = DataUsageCycle()
    public var connectionSnapshot: ConnectionSnapshot = ConnectionSnapshot()
    public var appearance: AppAppearance = .system
    public var accentTheme: AccentTheme = .red
    public var keepAwakeActive: Bool = false
    public var keepAwakeLabel: String = "Off"
    public var lastLiveDownBps: Double = 0
    public var lastLiveUpBps: Double = 0
    public var lastLiveUpdatedAt: Date?

    public init(defaults: UserDefaults? = nil) {
        if let defaults {
            self.defaults = defaults
        } else if let groupDefaults = UserDefaults(suiteName: Self.appGroupID) {
            self.defaults = groupDefaults
        } else {
            self.defaults = .standard
        }
        loadAll()
    }

    public func loadAll() {
        speedTestHistory = decode([SpeedTestResult].self, forKey: Keys.speedTestHistory) ?? []
        ipHistory = decode([IpHistoryEntry].self, forKey: Keys.ipHistory) ?? []
        eventLog = decode([NetworkEventEntry].self, forKey: Keys.eventLog) ?? []
        savedEndpoints = decode([SavedEndpoint].self, forKey: Keys.savedEndpoints) ?? SavedEndpoint.defaults
        dataCycle = decode(DataUsageCycle.self, forKey: Keys.dataCycle) ?? DataUsageCycle(
            currentPeriodKey: DataUsageCycle.periodKey(startDay: 1)
        )
        connectionSnapshot = decode(ConnectionSnapshot.self, forKey: Keys.connectionSnapshot) ?? ConnectionSnapshot()

        if let raw = defaults.string(forKey: Keys.appearance),
           let parsed = AppAppearance(rawValue: raw) {
            appearance = parsed
        }
        if let raw = defaults.string(forKey: Keys.accentTheme),
           let parsed = AccentTheme(rawValue: raw) {
            accentTheme = parsed
        }
        keepAwakeActive = defaults.bool(forKey: Keys.keepAwakeActive)
        keepAwakeLabel = defaults.string(forKey: Keys.keepAwakeLabel) ?? "Off"
    }

    // MARK: - Speed Test History

    public func recordSpeedTest(_ result: SpeedTestResult) {
        speedTestHistory.insert(result, at: 0)
        if speedTestHistory.count > Self.maxHistoryCount {
            speedTestHistory = Array(speedTestHistory.prefix(Self.maxHistoryCount))
        }
        encode(speedTestHistory, forKey: Keys.speedTestHistory)
        writeWidgetSnapshotAndReload()
    }

    public func clearSpeedTestHistory() {
        speedTestHistory = []
        defaults.removeObject(forKey: Keys.speedTestHistory)
        writeWidgetSnapshotAndReload()
    }

    // MARK: - Connection & IP History

    public func saveConnectionSnapshot(_ snapshot: ConnectionSnapshot) {
        let previousIP = connectionSnapshot.publicIP
        connectionSnapshot = snapshot
        encode(snapshot, forKey: Keys.connectionSnapshot)

        if let ip = snapshot.publicIP, !ip.isEmpty, ip != previousIP {
            recordIPEntry(
                IpHistoryEntry(
                    publicIP: ip,
                    transport: snapshot.transport.rawValue,
                    colo: snapshot.colo
                )
            )
        }
        writeWidgetSnapshotAndReload()
    }

    public func recordIPEntry(_ entry: IpHistoryEntry) {
        if let first = ipHistory.first, first.publicIP == entry.publicIP, first.transport == entry.transport {
            return
        }
        ipHistory.insert(entry, at: 0)
        if ipHistory.count > Self.maxHistoryCount {
            ipHistory = Array(ipHistory.prefix(Self.maxHistoryCount))
        }
        encode(ipHistory, forKey: Keys.ipHistory)
    }

    public func clearIPHistory() {
        ipHistory = []
        defaults.removeObject(forKey: Keys.ipHistory)
    }

    // MARK: - Network Event Log

    public func recordEvent(title: String, detail: String) {
        let entry = NetworkEventEntry(title: title, detail: detail)
        eventLog.insert(entry, at: 0)
        if eventLog.count > Self.maxHistoryCount {
            eventLog = Array(eventLog.prefix(Self.maxHistoryCount))
        }
        encode(eventLog, forKey: Keys.eventLog)
    }

    public func clearEventLog() {
        eventLog = []
        defaults.removeObject(forKey: Keys.eventLog)
    }

    // MARK: - Saved Endpoints

    public func addEndpoint(label: String, urlString: String) {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else { return }
        let normalized = trimmedURL.hasPrefix("https://") || trimmedURL.hasPrefix("http://")
            ? trimmedURL
            : "https://\(trimmedURL)"
        let item = SavedEndpoint(
            label: trimmedLabel.isEmpty ? normalized : trimmedLabel,
            urlString: normalized
        )
        savedEndpoints.insert(item, at: 0)
        encode(savedEndpoints, forKey: Keys.savedEndpoints)
    }

    public func updateEndpointStatus(id: UUID, statusCode: Int?, latencyMs: Double?) {
        guard let index = savedEndpoints.firstIndex(where: { $0.id == id }) else { return }
        savedEndpoints[index].lastStatusCode = statusCode
        savedEndpoints[index].lastLatencyMs = latencyMs
        savedEndpoints[index].lastCheckedAt = Date()
        encode(savedEndpoints, forKey: Keys.savedEndpoints)
    }

    public func removeEndpoints(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where savedEndpoints.indices.contains(index) {
            savedEndpoints.remove(at: index)
        }
        encode(savedEndpoints, forKey: Keys.savedEndpoints)
    }

    public func removeEndpoint(id: UUID) {
        savedEndpoints.removeAll { $0.id == id }
        encode(savedEndpoints, forKey: Keys.savedEndpoints)
    }

    // MARK: - Data Usage Cycle

    public func saveDataCycle(_ cycle: DataUsageCycle, reloadWidgets: Bool = true) {
        dataCycle = cycle
        encode(cycle, forKey: Keys.dataCycle)
        if reloadWidgets {
            writeWidgetSnapshotAndReload()
        }
    }

    public func resetDataCycleCounters() {
        dataCycle.wifiCycleBytes = 0
        dataCycle.cellularCycleBytes = 0
        dataCycle.manualOffsetBytes = 0
        dataCycle.currentPeriodKey = DataUsageCycle.periodKey(startDay: dataCycle.cycleStartDay)
        saveDataCycle(dataCycle, reloadWidgets: true)
    }

    // MARK: - Appearance & Keep Awake

    public func setAppearance(_ newValue: AppAppearance) {
        appearance = newValue
        defaults.set(newValue.rawValue, forKey: Keys.appearance)
    }

    public func setAccentTheme(_ newValue: AccentTheme) {
        accentTheme = newValue
        defaults.set(newValue.rawValue, forKey: Keys.accentTheme)
    }

    public func setKeepAwakeState(active: Bool, label: String) {
        keepAwakeActive = active
        keepAwakeLabel = label
        defaults.set(active, forKey: Keys.keepAwakeActive)
        defaults.set(label, forKey: Keys.keepAwakeLabel)
        writeWidgetSnapshotAndReload()
    }

    public func recordLiveTrafficSnapshot(downBps: Double, upBps: Double, reloadWidgets: Bool = false) {
        lastLiveDownBps = max(downBps, 0)
        lastLiveUpBps = max(upBps, 0)
        lastLiveUpdatedAt = Date()
        if reloadWidgets {
            writeWidgetSnapshotAndReload()
        }
    }

    // MARK: - Widget Snapshot

    public func makeWidgetSnapshot() -> WidgetSnapshot {
        WidgetSnapshot(
            connection: connectionSnapshot,
            lastSpeedTest: speedTestHistory.first,
            dataCycle: dataCycle,
            keepAwakeActive: keepAwakeActive,
            keepAwakeLabel: keepAwakeLabel,
            lastLiveDownBps: lastLiveDownBps,
            lastLiveUpBps: lastLiveUpBps,
            lastLiveUpdatedAt: lastLiveUpdatedAt,
            isWidgetSpeedTestRunning: false,
            widgetSpeedTestError: nil,
            updatedAt: Date()
        )
    }

    public static func loadWidgetSnapshot() -> WidgetSnapshot {
        let store = UserDefaults(suiteName: appGroupID) ?? .standard
        if let data = store.data(forKey: Keys.widgetSnapshot),
           let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) {
            return snapshot
        }
        return WidgetSnapshot()
    }

    public static func saveWidgetSnapshot(_ snapshot: WidgetSnapshot) {
        let store = UserDefaults(suiteName: appGroupID) ?? .standard
        if let data = try? JSONEncoder().encode(snapshot) {
            store.set(data, forKey: Keys.widgetSnapshot)
        }
    }

    public static func recordWidgetSpeedTest(_ result: SpeedTestResult) {
        let defaults = UserDefaults(suiteName: appGroupID) ?? .standard
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()

        var history: [SpeedTestResult] = []
        if let data = defaults.data(forKey: Keys.speedTestHistory),
           let decoded = try? decoder.decode([SpeedTestResult].self, from: data) {
            history = decoded
        }
        history.insert(result, at: 0)
        if history.count > maxHistoryCount {
            history = Array(history.prefix(maxHistoryCount))
        }
        if let data = try? encoder.encode(history) {
            defaults.set(data, forKey: Keys.speedTestHistory)
        }

        var snapshot = loadWidgetSnapshot()
        snapshot.lastSpeedTest = result
        snapshot.isWidgetSpeedTestRunning = false
        snapshot.widgetSpeedTestError = nil
        snapshot.updatedAt = Date()
        saveWidgetSnapshot(snapshot)
    }

    public static func recordWidgetConnection(_ snapshotConnection: ConnectionSnapshot) {
        let defaults = UserDefaults(suiteName: appGroupID) ?? .standard
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(snapshotConnection) {
            defaults.set(data, forKey: Keys.connectionSnapshot)
        }
        var snapshot = loadWidgetSnapshot()
        snapshot.connection = snapshotConnection
        snapshot.updatedAt = Date()
        saveWidgetSnapshot(snapshot)
    }

    public func writeWidgetSnapshotAndReload() {
        let snapshot = makeWidgetSnapshot()
        encode(snapshot, forKey: Keys.widgetSnapshot)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    public func clearAllHistories() {
        speedTestHistory = []
        ipHistory = []
        eventLog = []
        defaults.removeObject(forKey: Keys.speedTestHistory)
        defaults.removeObject(forKey: Keys.ipHistory)
        defaults.removeObject(forKey: Keys.eventLog)
        writeWidgetSnapshotAndReload()
    }

    // MARK: - Helpers

    private func encode<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(type, from: data)
    }
}
