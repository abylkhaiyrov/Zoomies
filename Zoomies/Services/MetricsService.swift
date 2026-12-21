import Darwin
import Dispatch
import Foundation
import ZoomiesCore

enum SystemMetricKind: Sendable, Hashable {
    case cpu, memory
}

/// A load value (0…1) produced by polling.
struct SpeedReading: Sendable, Equatable {
    var kind: SystemMetricKind
    var value: Double
}

/// Memory and disk numbers, read only when the menu opens.
struct SystemMetricsSnapshot: Sendable, Equatable {
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var diskFree: Int64?
}

protocol MetricsProviding: AnyObject, Sendable {
    var readings: AsyncStream<SpeedReading> { get }
    /// Which metrics to poll. An empty set stops the timer.
    func setPolling(_ kinds: Set<SystemMetricKind>)
    func setSuspended(_ suspended: Bool)
    func snapshot() -> SystemMetricsSnapshot
}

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

enum HostMemory {
    /// "Memory Used" as Activity Monitor shows it: app + wired + compressed.
    static func usedBytes() -> UInt64? {
        let host = mach_host_self()
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages =
            UInt64(info.internal_page_count) &- UInt64(info.purgeable_count)
            &+ UInt64(info.wire_count) &+ UInt64(info.compressor_page_count)
        return pages &* UInt64(getpagesize())
    }

    static var totalBytes: UInt64 { ProcessInfo.processInfo.physicalMemory }
}

/// Polls CPU and/or memory on a utility queue and publishes results as an `AsyncStream`.
///
/// The only periodic work in the app besides frame animation: one timer, 1 s for CPU, 2 s when only
/// memory is polled. All mutable state is confined to `queue`.
final class MetricsService: MetricsProviding, @unchecked Sendable {
    let readings: AsyncStream<SpeedReading>
    private let continuation: AsyncStream<SpeedReading>.Continuation
    private let queue = DispatchQueue(label: "com.abylkhaiyrov.zoomies.metrics", qos: .utility)
    private let sampler: any CPUSampling
    private let timer: PeriodicTimer
    private var tracker = CPULoadTracker()
    private var kinds: Set<SystemMetricKind> = []
    private var suspended = false

    init(sampler: any CPUSampling = HostCPUSampler()) {
        (readings, continuation) = AsyncStream.makeStream(
            of: SpeedReading.self, bufferingPolicy: .bufferingNewest(8))
        self.sampler = sampler
        timer = PeriodicTimer(queue: queue)
        timer.setHandler { [weak self] in self?.tick() }
    }

    func setPolling(_ kinds: Set<SystemMetricKind>) {
        queue.async { [self] in
            self.kinds = kinds
            apply()
        }
    }

    func setSuspended(_ suspended: Bool) {
        queue.async { [self] in
            self.suspended = suspended
            apply()
        }
    }

    func snapshot() -> SystemMetricsSnapshot {
        let free = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey
        ]).volumeAvailableCapacityForImportantUsage
        return SystemMetricsSnapshot(
            memoryUsed: HostMemory.usedBytes() ?? 0, memoryTotal: HostMemory.totalBytes,
            diskFree: free)
    }

    // MARK: Queue-confined

    private func apply() {
        guard !suspended, !kinds.isEmpty else {
            timer.stop()
            return
        }
        // After a pause, or when CPU polling starts, the first CPU sample is only a baseline.
        tracker.reset()
        if kinds.contains(.cpu), let ticks = sampler.readTicks() { _ = tracker.update(ticks) }
        timer.start(interval: kinds.contains(.cpu) ? 1 : 2)
    }

    private func tick() {
        if kinds.contains(.cpu), let ticks = sampler.readTicks(), let load = tracker.update(ticks) {
            continuation.yield(SpeedReading(kind: .cpu, value: load))
        }
        if kinds.contains(.memory), let used = HostMemory.usedBytes() {
            let total = Double(HostMemory.totalBytes)
            if total > 0 {
                continuation.yield(
                    SpeedReading(kind: .memory, value: FrameTiming.clampUnit(Double(used) / total)))
            }
        }
    }
}
