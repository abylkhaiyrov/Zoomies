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
            memory: DemoData.memory, storage: DemoData.storage,
            battery: BatteryPanel(info: DemoData.batteryInfo, details: DemoData.batteryDetails),
            network: CommandLine.arguments.contains("--no-network") ? nil : DemoData.network, externalIP: nil,
            networkHistory: DemoData.networkHistory())
    }
}

enum DemoData {
    static let cpu = CPUBreakdown(user: 0.24, system: 0.09, idle: 0.67)

    static let memory = MemoryStats(
        used: 11 * gibibyte, total: 16 * gibibyte, app: 6 * gibibyte + gibibyte / 4, wired: 2 * gibibyte + gibibyte / 4,
        compressed: 2 * gibibyte + gibibyte / 8, pressure: .normal)

    static let storage = StorageStats(used: 318_000_000_000, total: 494_384_795_648)

    static let batteryInfo = BatteryInfo(percent: 82, state: .onBattery)

    static let batteryDetails = BatteryDetails(
        maximumCapacity: 0.92, cycleCount: 187, temperatureCelsius: 31, externalConnected: false)

    static let network = NetworkStats(
        interface: "en0", displayName: "Wi-Fi", kind: .wifi, address: "192.168.1.10",
        rate: NetworkRate(download: 1_450_000, upload: 210_000))

    static let metrics = MetricsSnapshot(
        metrics: [
            CustomMetric(
                id: "build-queue", title: "Build queue", value: .number(4), max: 10, unit: "jobs", level: .normal),
            CustomMetric(id: "backup", title: "Backup", value: .text("3 h ago"), level: .warning),
        ], issues: [])

    private static let gibibyte: UInt64 = 1_073_741_824

    static func networkHistory() -> [LoadHistory.Point] {
        (0..<60).map { second in
            let phase = Double(second) / 7
            let burst = second > 40 ? 900_000.0 : 0
            return LoadHistory.Point(age: Double(59 - second), value: 260_000 + 340_000 * abs(sin(phase)) + burst)
        }
    }

    static func cpuHistory() -> LoadHistory {
        var history = LoadHistory()
        let now = ProcessInfo.processInfo.systemUptime
        for second in 0..<60 {
            let phase = Double(second) / 9
            let value = 0.30 + 0.12 * sin(phase) + 0.08 * sin(phase * 2.7 + 1) + (second > 44 ? 0.04 : 0)
            history.append(min(max(value, 0.05), 0.95), at: now - Double(59 - second))
        }
        return history
    }
}

@MainActor
final class DemoMetricsService: MetricsProviding {
    private let launched = ProcessInfo.processInfo.systemUptime

    var cpuBreakdown: CPUBreakdown? { DemoData.cpu }
    var cpuHistory: LoadHistory { DemoData.cpuHistory() }

    func resetCPUBaseline() {}

    func sampleCPU() -> Double? {
        guard CommandLine.arguments.contains("--ramp") else { return DemoData.cpu.busy }
        let phase = (ProcessInfo.processInfo.systemUptime - launched).truncatingRemainder(dividingBy: 10) / 10
        let wave = phase < 0.5 ? phase * 2 : (1 - phase) * 2
        return 0.05 + 0.95 * wave
    }
    func sampleMemoryLoad() -> Double? { DemoData.memory.fraction }
}

final class DemoCustomMetricsStore: CustomMetricsProviding {
    let snapshots: AsyncStream<MetricsSnapshot>
    private let continuation: AsyncStream<MetricsSnapshot>.Continuation

    init() {
        (snapshots, continuation) = AsyncStream.makeStream(
            of: MetricsSnapshot.self, bufferingPolicy: .bufferingNewest(1))
    }

    func start() {
        continuation.yield(CommandLine.arguments.contains("--no-metrics") ? .empty : DemoData.metrics)
    }
}
#endif
