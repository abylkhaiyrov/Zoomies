#if DEBUG
import Foundation
import ZoomiesCore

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
