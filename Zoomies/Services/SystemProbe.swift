import Darwin
import Foundation
import IOKit
import ZoomiesCore

struct MemoryStats: Equatable {
    var used: UInt64
    var total: UInt64
    var app: UInt64
    var wired: UInt64
    var compressed: UInt64
    var pressure: MemoryPressure

    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

enum MemoryProbe {
    private static let host = mach_host_self()

    static func read(includePressure: Bool) -> MemoryStats? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = UInt64(getpagesize())
        let app = (UInt64(info.internal_page_count) &- UInt64(info.purgeable_count)) &* page
        let wired = UInt64(info.wire_count) &* page
        let compressed = UInt64(info.compressor_page_count) &* page
        return MemoryStats(
            used: app &+ wired &+ compressed, total: ProcessInfo.processInfo.physicalMemory, app: app,
            wired: wired, compressed: compressed, pressure: includePressure ? pressure() : .normal)
    }

    private static func pressure() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else {
            return .normal
        }
        return MemoryPressure(sysctlLevel: Int(level))
    }
}

struct StorageStats: Equatable {
    var used: Int64
    var total: Int64

    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

enum StorageProbe {
    static func read() -> StorageStats? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
            let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacityForImportantUsage,
            total > 0
        else { return nil }
        return StorageStats(used: max(Int64(total) - available, 0), total: Int64(total))
    }
}

struct BatteryDetails: Equatable {
    var maximumCapacity: Double?
    var cycleCount: Int?
    var temperatureCelsius: Double?
    var externalConnected: Bool?
}

enum BatteryProbe {
    static func read() -> BatteryDetails? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var unmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &unmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
            let properties = unmanaged?.takeRetainedValue() as? [String: Any]
        else { return nil }
        let design = properties["DesignCapacity"] as? Int
        let current = (properties["NominalChargeCapacity"] as? Int) ?? (properties["AppleRawMaxCapacity"] as? Int)
        return BatteryDetails(
            maximumCapacity: BatteryHealth.maximumCapacityFraction(current: current, design: design),
            cycleCount: properties["CycleCount"] as? Int,
            temperatureCelsius: (properties["Temperature"] as? Int).map { Double($0) / 100 },
            externalConnected: properties["ExternalConnected"] as? Bool)
    }
}

struct NetworkStats: Equatable {
    var interface: String
    var address: String
    var rate: NetworkRate?
}

@MainActor
final class NetworkProbe {
    private var previous: (name: String, counters: NetworkCounters, time: Double)?

    func read() -> NetworkStats? {
        guard let primary = PrimaryInterface.choose(from: Self.interfaces()), let address = primary.ipv4 else {
            previous = nil
            return nil
        }
        let now = ProcessInfo.processInfo.systemUptime
        var rate: NetworkRate?
        if let previous, previous.name == primary.name {
            rate = NetworkRate.between(previous.counters, primary.counters, elapsed: now - previous.time)
        }
        previous = (primary.name, primary.counters, now)
        return NetworkStats(interface: primary.name, address: address, rate: rate)
    }

    private static func interfaces() -> [InterfaceInfo] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        struct Partial {
            var ipv4: String?
            var isUp = false
            var isLoopback = false
            var counters: NetworkCounters?
        }
        var byName: [String: Partial] = [:]
        var order: [String] = []

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let address = entry.ifa_addr else { continue }
            let name = String(cString: entry.ifa_name)
            if byName[name] == nil { order.append(name) }
            var partial = byName[name] ?? Partial()
            let flags = Int32(entry.ifa_flags)
            partial.isUp = flags & IFF_UP != 0 && flags & IFF_RUNNING != 0
            partial.isLoopback = flags & IFF_LOOPBACK != 0
            switch Int32(address.pointee.sa_family) {
            case AF_LINK:
                if let data = entry.ifa_data {
                    let stats = data.assumingMemoryBound(to: if_data.self).pointee
                    partial.counters = NetworkCounters(received: stats.ifi_ibytes, sent: stats.ifi_obytes)
                }
            case AF_INET:
                var inet = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                if inet_ntop(AF_INET, &inet, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
                    partial.ipv4 = String(
                        decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                }
            default:
                break
            }
            byName[name] = partial
        }
        return order.compactMap { name in
            guard let partial = byName[name], let counters = partial.counters else { return nil }
            return InterfaceInfo(
                name: name, ipv4: partial.ipv4, isUp: partial.isUp, isLoopback: partial.isLoopback,
                counters: counters)
        }
    }
}
