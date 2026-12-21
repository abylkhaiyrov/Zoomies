import AppKit
import Foundation

/// Tracks sleep, display sleep, screen lock and Low Power Mode, all via system notifications.
@MainActor
final class SystemStateObserver {
    private(set) var isPaused = false
    private(set) var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    var onPausedChange: (@MainActor (Bool) -> Void)?
    var onLowPowerChange: (@MainActor (Bool) -> Void)?

    private var systemAsleep = false
    private var displayAsleep = false
    private var screenLocked = false
    private var tokens: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { $0.systemAsleep = true }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.systemAsleep = false }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.displayAsleep = true }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.displayAsleep = false }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.screenLocked = true }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.screenLocked = false }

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
        _ center: NotificationCenter, _ name: Notification.Name,
        update: @escaping @MainActor (SystemStateObserver) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                update(self)
                self.refreshPaused()
            }
        }
        tokens.append((center, token))
    }

    private func refreshPaused() {
        let paused = systemAsleep || displayAsleep || screenLocked
        guard paused != isPaused else { return }
        isPaused = paused
        onPausedChange?(paused)
    }

    private func refreshLowPower() {
        let enabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard enabled != isLowPowerMode else { return }
        isLowPowerMode = enabled
        onLowPowerChange?(enabled)
    }
}
