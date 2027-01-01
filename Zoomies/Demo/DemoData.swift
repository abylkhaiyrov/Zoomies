#if DEBUG
import Foundation
import ZoomiesCore

enum DemoData {
    static let cpu = CPUBreakdown(user: 0.24, system: 0.09, idle: 0.67)

    static let processes = [
        TopProcess(name: "Xcode", fraction: 0.17), TopProcess(name: "WindowServer Helper", fraction: 0.06),
        TopProcess(name: "Safari", fraction: 0.03),
    ]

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

    static func limits(now: Date = Date()) -> [LimitAccount] {
        guard !CommandLine.arguments.contains("--no-limits") else { return [] }
        func window(_ minutes: Int, _ used: Double, _ resetsIn: Double) -> LimitWindow {
            LimitWindow(minutes: minutes, usedPercent: used, resetsAt: now.addingTimeInterval(resetsIn))
        }
        return [
            LimitAccount(
                id: "codex", provider: .codex, name: "Codex", plan: "plus",
                windows: [window(300, 34, 9_000), window(10_080, 61, 290_000)], updatedAt: now),
            LimitAccount(
                id: "claude", provider: .claude, name: "Claude",
                windows: [window(300, 86, 4_200), window(10_080, 42, 180_000)], updatedAt: now),
        ]
    }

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
#endif
