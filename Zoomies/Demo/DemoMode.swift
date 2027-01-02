#if DEBUG
import AppKit
import ZoomiesCore

@MainActor
enum DemoMode {
    nonisolated static var isEnabled: Bool { CommandLine.arguments.contains("--demo") }

    static func option(_ name: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    static var isDark: Bool { option("--appearance") != "light" }

    static var appearance: NSAppearance? { NSAppearance(named: isDark ? .darkAqua : .aqua) }

    static func prepare() {
        guard isEnabled else { return }
        NSApp.appearance = appearance
    }

    static func environment() -> AppEnvironment {
        let root = FileManager.default.temporaryDirectory.appending(path: "ZoomiesDemo", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: root)
        let suite = "com.abylkhaiyrov.zoomies.demo"
        guard let defaults = UserDefaults(suiteName: suite) else { fatalError("demo defaults are unavailable") }
        defaults.removePersistentDomain(forName: suite)
        if let runner = option("--runner") { defaults.set(runner, forKey: "runnerID") }
        let paths = AppPaths(root: root)
        return AppEnvironment(
            paths: paths, settingsStore: SettingsStore(defaults: defaults), metricsService: DemoMetricsService(),
            customStore: DemoCustomMetricsStore(), runnerStore: RunnerStore(paths: paths))
    }

    static func panelSnapshot() -> PanelSnapshot {
        PanelSnapshot(
            cpu: DemoData.cpu, cpuHistory: DemoData.cpuHistory().points(at: ProcessInfo.processInfo.systemUptime),
            processes: DemoData.processes, memory: DemoData.memory, storage: DemoData.storage,
            battery: BatteryPanel(info: DemoData.batteryInfo, details: DemoData.batteryDetails),
            network: CommandLine.arguments.contains("--no-network") ? nil : DemoData.network, externalIP: nil,
            networkHistory: DemoData.networkHistory())
    }
}
#endif
