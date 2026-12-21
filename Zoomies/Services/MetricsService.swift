import Darwin
import Foundation
import ZoomiesCore

struct HostCPUSampler: CPUSampling {
    private let host = mach_host_self()

    func readTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return CPUTicks(user: ticks.0, system: ticks.1, idle: ticks.2, nice: ticks.3)
    }
}

@MainActor
protocol MetricsProviding: AnyObject {
    var cpuBreakdown: CPUBreakdown? { get }
    var cpuHistory: LoadHistory { get }
    func resetCPUBaseline()
    func sampleCPU() -> Double?
    func sampleMemoryLoad() -> Double?
}

@MainActor
final class MetricsService: MetricsProviding {
    private let sampler: any CPUSampling
    private var tracker = CPULoadTracker()
    private(set) var cpuBreakdown: CPUBreakdown?
    private(set) var cpuHistory = LoadHistory()

    init(sampler: any CPUSampling = HostCPUSampler()) {
        self.sampler = sampler
    }

    func resetCPUBaseline() {
        tracker.reset()
        cpuBreakdown = nil
        if let ticks = sampler.readTicks() { _ = tracker.updateBreakdown(ticks) }
    }

    func sampleCPU() -> Double? {
        guard let ticks = sampler.readTicks(), let breakdown = tracker.updateBreakdown(ticks) else { return nil }
        cpuBreakdown = breakdown
        cpuHistory.append(breakdown.busy, at: ProcessInfo.processInfo.systemUptime)
        return breakdown.busy
    }

    func sampleMemoryLoad() -> Double? {
        MemoryProbe.read(includePressure: false).map { FrameTiming.clampUnit($0.fraction) }
    }
}
