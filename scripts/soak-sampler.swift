import Darwin
import Foundation

func usage(_ pid: pid_t) -> rusage_info_v4? {
    var info = rusage_info_v4()
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    return result == 0 ? info : nil
}

var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)

func seconds(_ ticks: UInt64) -> Double {
    Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1e9
}

let arguments = CommandLine.arguments
guard arguments.count == 5, let pid = pid_t(arguments[1]), let interval = Double(arguments[2]),
    let duration = Double(arguments[3]), interval > 0
else {
    FileHandle.standardError.write(Data("usage: soak-sampler <pid> <interval-seconds> <duration-seconds> <csv>\n".utf8))
    exit(2)
}

let path = arguments[4]
FileManager.default.createFile(
    atPath: path,
    contents: Data("timestamp,elapsed_s,cpu_percent,wakeups_per_s,pkg_idle_wakeups_per_s,footprint_mb\n".utf8))
guard let handle = FileHandle(forWritingAtPath: path) else { exit(1) }
handle.seekToEndOfFile()

let formatter = ISO8601DateFormatter()
let start = Date()
var previous: (info: rusage_info_v4, time: Date)?

func record() -> Bool {
    guard let info = usage(pid) else {
        handle.write(
            Data("\(formatter.string(from: Date())),\(Int(Date().timeIntervalSince(start))),,,,process exited\n".utf8))
        return false
    }
    let now = Date()
    var cpu = ""
    var wakeups = ""
    var packageIdle = ""
    if let previous {
        let wall = now.timeIntervalSince(previous.time)
        let busy = seconds(
            (info.ri_user_time + info.ri_system_time) - (previous.info.ri_user_time + previous.info.ri_system_time))
        cpu = String(format: "%.3f", busy / wall * 100)
        wakeups = String(format: "%.2f", Double(info.ri_interrupt_wkups - previous.info.ri_interrupt_wkups) / wall)
        packageIdle = String(format: "%.2f", Double(info.ri_pkg_idle_wkups - previous.info.ri_pkg_idle_wkups) / wall)
    }
    let footprint = String(format: "%.2f", Double(info.ri_phys_footprint) / 1_048_576)
    let line =
        "\(formatter.string(from: now)),\(Int(now.timeIntervalSince(start))),\(cpu),\(wakeups),\(packageIdle),\(footprint)\n"
    handle.write(Data(line.utf8))
    previous = (info, now)
    return true
}

guard record() else { exit(1) }
while Date().timeIntervalSince(start) + interval <= duration + 1 {
    Thread.sleep(forTimeInterval: interval)
    guard record() else { exit(1) }
}
