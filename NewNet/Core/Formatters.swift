import Foundation

public enum SpeedFormatter {
    public static func mbpsString(_ mbps: Double) -> String {
        guard mbps.isFinite, mbps >= 0 else { return "—" }
        if mbps >= 100 {
            return String(format: "%.0f Mbps", mbps)
        } else if mbps >= 10 {
            return String(format: "%.1f Mbps", mbps)
        } else {
            return String(format: "%.2f Mbps", mbps)
        }
    }

    public static func mbpsNumber(_ mbps: Double) -> String {
        guard mbps.isFinite, mbps >= 0 else { return "0" }
        if mbps >= 100 {
            return String(format: "%.0f", mbps)
        } else if mbps >= 10 {
            return String(format: "%.1f", mbps)
        } else {
            return String(format: "%.2f", mbps)
        }
    }

    public static func liveRate(bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond > 0 else { return "0 B/s" }
        let kib = 1024.0
        let mib = kib * 1024.0
        let gib = mib * 1024.0
        if bytesPerSecond >= gib {
            return String(format: "%.2f GB/s", bytesPerSecond / gib)
        } else if bytesPerSecond >= mib {
            return String(format: "%.2f MB/s", bytesPerSecond / mib)
        } else if bytesPerSecond >= kib {
            return String(format: "%.1f KB/s", bytesPerSecond / kib)
        } else {
            return String(format: "%.0f B/s", bytesPerSecond)
        }
    }

    public static func compactRate(bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond > 0 else { return "0 KB/s" }
        let mbps = (bytesPerSecond * 8.0) / 1_000_000.0
        if mbps >= 100 {
            return String(format: "%.0f Mbps", mbps)
        } else if mbps >= 1 {
            return String(format: "%.1f Mbps", mbps)
        }
        return liveRate(bytesPerSecond: bytesPerSecond)
    }
}

public enum ByteFormatter {
    public static func format(_ bytes: Int64) -> String {
        let value = Double(max(bytes, 0))
        let kb = 1_000.0
        let mb = kb * 1_000.0
        let gb = mb * 1_000.0
        let tb = gb * 1_000.0
        if value >= tb {
            return String(format: "%.2f TB", value / tb)
        } else if value >= gb {
            return String(format: "%.2f GB", value / gb)
        } else if value >= mb {
            return String(format: "%.1f MB", value / mb)
        } else if value >= kb {
            return String(format: "%.0f KB", value / kb)
        } else {
            return "\(max(bytes, 0)) B"
        }
    }

    public static func formatBinary(_ bytes: Int64) -> String {
        let value = Double(max(bytes, 0))
        let kib = 1024.0
        let mib = kib * 1024.0
        let gib = mib * 1024.0
        if value >= gib {
            return String(format: "%.1f GiB", value / gib)
        } else if value >= mib {
            return String(format: "%.1f MiB", value / mib)
        } else if value >= kib {
            return String(format: "%.0f KiB", value / kib)
        } else {
            return "\(max(bytes, 0)) B"
        }
    }
}

public enum LatencyFormatter {
    public static func milliseconds(_ ms: Double?) -> String {
        guard let ms, ms.isFinite, ms >= 0 else { return "—" }
        if ms >= 100 {
            return String(format: "%.0f ms", ms)
        } else if ms >= 10 {
            return String(format: "%.1f ms", ms)
        } else {
            return String(format: "%.2f ms", ms)
        }
    }

    public static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds.rounded(.up)), 0)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    public static func relativeTime(_ date: Date) -> String {
        let elapsed = Date().timeIntervalSince(date)
        if abs(elapsed) < 5 {
            return "Just now"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
