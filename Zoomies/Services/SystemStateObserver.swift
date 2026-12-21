import AppKit
import Foundation
import ZoomiesCore

/// Tracks sleep, display sleep, screen lock and Low Power Mode, all via system notifications.
@MainActor
final class SystemStateObserver {
    private(set) var reasons = PauseReasons()
    private(set) var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Called whenever the set of pause reasons changes, including when it becomes empty (resume).
    var onPauseReasonsChange: (@MainActor (PauseReasons) -> Void)?
    var onLowPowerChange: (@MainActor (Bool) -> Void)?

    private var tokens: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification, .systemSleep, active: true)
        observe(workspace, NSWorkspace.didWakeNotification, .systemSleep, active: false)
        observe(workspace, NSWorkspace.screensDidSleepNotification, .displaySleep, active: true)
        observe(workspace, NSWorkspace.screensDidWakeNotification, .displaySleep, active: false)
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked"), .screenLocked, active: true)
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked"), .screenLocked, active: false)

        let token = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshLowPower() }
        }
        tokens.append((NotificationCenter.default, token))
    }

    func stop() {
        for entry in tokens { entry.center.removeObserver(entry.token) }
        tokens.removeAll()
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ reason: PauseReasons, active: Bool
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.reasons.update(reason, active: active) else { return }
                self.onPauseReasonsChange?(self.reasons)
            }
        }
        tokens.append((center, token))
    }

    private func refreshLowPower() {
        let enabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard enabled != isLowPowerMode else { return }
        isLowPowerMode = enabled
        onLowPowerChange?(enabled)
    }
}
