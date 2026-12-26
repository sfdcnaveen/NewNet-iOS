import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// Foreground-only Keep Awake manager using `UIApplication.shared.isIdleTimerDisabled`.
/// Zero background hacks or private APIs.
@MainActor
@Observable
public final class KeepAwakeManager {
    public private(set) var activePreset: KeepAwakePreset = .off
    public private(set) var remainingSeconds: TimeInterval?

    public var isActive: Bool { activePreset != .off }

    private let store: SharedStore
    private var expiresAt: Date?
    private var countdownTask: Task<Void, Never>?

    public init(store: SharedStore) {
        self.store = store
    }

    public func setPreset(_ preset: KeepAwakePreset) {
        countdownTask?.cancel()
        countdownTask = nil
        activePreset = preset

        guard preset != .off else {
            expiresAt = nil
            remainingSeconds = nil
            applyIdleTimer(disabled: false)
            store.setKeepAwakeState(active: false, label: "Off")
            return
        }

        applyIdleTimer(disabled: true)
        if let duration = preset.durationSeconds {
            let expiry = Date().addingTimeInterval(duration)
            expiresAt = expiry
            remainingSeconds = duration
            store.setKeepAwakeState(active: true, label: preset.label)
            startCountdown()
        } else {
            expiresAt = nil
            remainingSeconds = nil
            store.setKeepAwakeState(active: true, label: "Always")
        }
    }

    public func handleSceneDidBecomeActive() {
        guard isActive else { return }
        if let expiresAt {
            let remaining = expiresAt.timeIntervalSinceNow
            if remaining <= 0 {
                setPreset(.off)
            } else {
                remainingSeconds = remaining
                applyIdleTimer(disabled: true)
            }
        } else {
            applyIdleTimer(disabled: true)
        }
    }

    private func startCountdown() {
        countdownTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { break }
                guard let expiresAt = self.expiresAt else { break }
                let remaining = expiresAt.timeIntervalSinceNow
                if remaining <= 0 {
                    self.setPreset(.off)
                    break
                }
                self.remainingSeconds = remaining
            }
        }
    }

    private func applyIdleTimer(disabled: Bool) {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}
