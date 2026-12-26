import Darwin
import Foundation
import Observation

/// Foreground-only interface byte delta sampler using `getifaddrs`.
/// Tracks live RX/TX bytes per second and maintains a reboot-safe Wi-Fi/Cellular cycle counter.
@MainActor
@Observable
public final class LiveSpeedSampler {
    public private(set) var isSampling: Bool = false
    public private(set) var downloadBytesPerSecond: Double = 0
    public private(set) var uploadBytesPerSecond: Double = 0
    public private(set) var totalBytesPerSecond: Double = 0
    public private(set) var recentSamples: [ThroughputSample] = []

    private let store: SharedStore
    private var timerTask: Task<Void, Never>?
    private var previousCounters: InterfaceCounters?
    private var previousTimestamp: ContinuousClock.Instant?
    private var elapsedSeconds: Double = 0
    private var tickCount: Int = 0

    private struct InterfaceCounters: Sendable {
        let wifiRx: UInt64
        let wifiTx: UInt64
        let cellRx: UInt64
        let cellTx: UInt64

        var wifiTotal: UInt64 { wifiRx &+ wifiTx }
        var cellTotal: UInt64 { cellRx &+ cellTx }
        var allRx: UInt64 { wifiRx &+ cellRx }
        var allTx: UInt64 { wifiTx &+ cellTx }
    }

    public init(store: SharedStore) {
        self.store = store
    }

    public func start() {
        guard !isSampling else { return }
        isSampling = true
        previousCounters = Self.readCounters()
        previousTimestamp = .now

        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { break }
                self?.tick()
            }
        }
    }

    public func stop() {
        isSampling = false
        timerTask?.cancel()
        timerTask = nil
        downloadBytesPerSecond = 0
        uploadBytesPerSecond = 0
        totalBytesPerSecond = 0
    }

    private func tick() {
        let now = ContinuousClock.now
        let current = Self.readCounters()
        defer {
            previousCounters = current
            previousTimestamp = now
        }

        guard let prev = previousCounters, let prevTime = previousTimestamp else { return }
        let dtDuration = prevTime.duration(to: now)
        let dt = max(
            Double(dtDuration.components.seconds) + Double(dtDuration.components.attoseconds) / 1e18,
            0.25
        )

        let deltaRx = current.allRx >= prev.allRx ? current.allRx - prev.allRx : 0
        let deltaTx = current.allTx >= prev.allTx ? current.allTx - prev.allTx : 0

        let rxRate = Double(deltaRx) / dt
        let txRate = Double(deltaTx) / dt

        downloadBytesPerSecond = rxRate
        uploadBytesPerSecond = txRate
        totalBytesPerSecond = rxRate + txRate
        tickCount += 1
        store.recordLiveTrafficSnapshot(
            downBps: rxRate,
            upBps: txRate,
            reloadWidgets: tickCount % 15 == 0
        )

        elapsedSeconds += dt
        let totalMbps = (totalBytesPerSecond * 8.0) / 1_000_000.0
        recentSamples.append(
            ThroughputSample(
                elapsedSeconds: elapsedSeconds,
                megabitsPerSecond: totalMbps,
                isUpload: false
            )
        )
        if recentSamples.count > 40 {
            recentSamples.removeFirst(recentSamples.count - 40)
        }

        // Update reboot-safe cycle accumulator without dumping entire since-boot counters on first baseline.
        var cycle = store.dataCycle
        let activeKey = DataUsageCycle.periodKey(startDay: cycle.cycleStartDay)
        let currentWifi = Int64(clamping: current.wifiTotal)
        let currentCell = Int64(clamping: current.cellTotal)

        if cycle.currentPeriodKey != activeKey {
            cycle.currentPeriodKey = activeKey
            cycle.wifiCycleBytes = 0
            cycle.cellularCycleBytes = 0
            cycle.manualOffsetBytes = 0
            cycle.lastRawWifiBytes = currentWifi
            cycle.lastRawCellularBytes = currentCell
            store.saveDataCycle(cycle, reloadWidgets: false)
            return
        }

        // Baseline seeding if counters have never been recorded yet.
        if cycle.lastRawWifiBytes == 0 && cycle.lastRawCellularBytes == 0 {
            cycle.lastRawWifiBytes = currentWifi
            cycle.lastRawCellularBytes = currentCell
            store.saveDataCycle(cycle, reloadWidgets: false)
            return
        }

        let wifiDelta = currentWifi >= cycle.lastRawWifiBytes ? currentWifi - cycle.lastRawWifiBytes : currentWifi
        let cellDelta = currentCell >= cycle.lastRawCellularBytes ? currentCell - cycle.lastRawCellularBytes : currentCell

        if wifiDelta > 0 || cellDelta > 0 {
            cycle.wifiCycleBytes += wifiDelta
            cycle.cellularCycleBytes += cellDelta
            cycle.lastRawWifiBytes = currentWifi
            cycle.lastRawCellularBytes = currentCell
            store.saveDataCycle(cycle, reloadWidgets: false)
        }
    }

    nonisolated private static func readCounters() -> InterfaceCounters {
        var ifaddrPointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPointer) == 0, let firstAddr = ifaddrPointer else {
            return InterfaceCounters(wifiRx: 0, wifiTx: 0, cellRx: 0, cellTx: 0)
        }
        defer { freeifaddrs(ifaddrPointer) }

        var wifiRx: UInt64 = 0
        var wifiTx: UInt64 = 0
        var cellRx: UInt64 = 0
        var cellTx: UInt64 = 0

        var pointer: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let addr = pointer {
            defer { pointer = addr.pointee.ifa_next }
            guard let sa = addr.pointee.ifa_addr, sa.pointee.sa_family == sa_family_t(AF_LINK),
                  let rawData = addr.pointee.ifa_data else {
                continue
            }
            let name = String(cString: addr.pointee.ifa_name)
            let data = rawData.assumingMemoryBound(to: if_data.self).pointee
            let rx = UInt64(data.ifi_ibytes)
            let tx = UInt64(data.ifi_obytes)

            if name == "en0" {
                wifiRx &+= rx
                wifiTx &+= tx
            } else if name.hasPrefix("pdp_ip") {
                cellRx &+= rx
                cellTx &+= tx
            }
        }

        return InterfaceCounters(wifiRx: wifiRx, wifiTx: wifiTx, cellRx: cellRx, cellTx: cellTx)
    }
}
