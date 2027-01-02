import Darwin
import Foundation
import ZoomiesCore

struct TopProcess: Equatable {
    var name: String
    var fraction: Double
}

@MainActor
final class ProcessProbe {
    private var tracker = TopProcessTracker()
    private var result: [TopProcess] = []
    private let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    func read() -> [TopProcess] {
        let now = ProcessInfo.processInfo.systemUptime
        guard tracker.needsSample(at: now) else { return result }
        tracker.update(samples(), at: now, processors: ProcessInfo.processInfo.activeProcessorCount)
        result = tracker.top.compactMap { usage in
            Self.name(of: usage.pid).map { TopProcess(name: $0, fraction: usage.fraction) }
        }
        return result
    }

    private func samples() -> [ProcessCPUSample] {
        let expected = proc_listallpids(nil, 0)
        guard expected > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(expected) + 64)
        let found = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard found > 0 else { return [] }
        return pids.prefix(Int(found)).compactMap { pid in pid > 0 ? sample(pid) : nil }
    }

    private func sample(_ pid: pid_t) -> ProcessCPUSample? {
        var usage = rusage_info_v2()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard status == 0 else { return nil }
        let ticks = usage.ri_user_time &+ usage.ri_system_time
        return ProcessCPUSample(
            pid: pid, startTime: usage.ri_proc_start_abstime,
            cpuNanoseconds: ticks &* UInt64(timebase.numer) / UInt64(timebase.denom))
    }

    private static func name(of pid: pid_t) -> String? {
        var name = [UInt8](repeating: 0, count: 2 * Int(MAXCOMLEN) + 1)
        let nameLength = proc_name(pid, &name, UInt32(name.count))
        var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let pathLength = proc_pidpath(pid, &path, UInt32(path.count))
        return ProcessDisplayName.choose(
            name: String(decoding: name.prefix(Int(max(nameLength, 0))), as: UTF8.self),
            path: pathLength > 0 ? String(decoding: path.prefix(Int(pathLength)), as: UTF8.self) : nil)
    }
}
