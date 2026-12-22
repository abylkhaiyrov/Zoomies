import Darwin
import Foundation
import IOKit
import SystemConfiguration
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

enum ConnectionKind: Equatable {
    case wifi, ethernet, other
}

struct NetworkStats: Equatable {
    var interface: String
    var displayName: String
    var kind: ConnectionKind
    var address: String
    var rate: NetworkRate?
}

@MainActor
final class NetworkProbe {
    private var previous: (name: String, counters: NetworkCounters, time: Double)?
    private var displayNames: [String: (name: String, kind: ConnectionKind)]?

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
        if displayNames == nil { displayNames = Self.localizedNames() }
        let known = displayNames?[primary.name]
        return NetworkStats(
            interface: primary.name, displayName: known?.name ?? primary.name, kind: known?.kind ?? .other,
            address: address, rate: rate)
    }

    private static func localizedNames() -> [String: (name: String, kind: ConnectionKind)] {
        var names: [String: (name: String, kind: ConnectionKind)] = [:]
        for interface in SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? [] {
            guard let bsd = SCNetworkInterfaceGetBSDName(interface) as String?,
                let name = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String?
            else { continue }
            let type = SCNetworkInterfaceGetInterfaceType(interface)
            let kind: ConnectionKind
            if type == kSCNetworkInterfaceTypeIEEE80211 {
                kind = .wifi
            } else if type == kSCNetworkInterfaceTypeEthernet {
                kind = .ethernet
            } else {
                kind = .other
            }
            names[bsd] = (name, kind)
        }
        return names
    }

    private static func interfaces() -> [InterfaceInfo] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return [] }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &length, nil, 0) == 0 else { return [] }

        struct Partial {
            var name = ""
            var isUp = false
            var isLoopback = false
            var counters: NetworkCounters?
            var ipv4: String?
        }
        var byIndex: [UInt16: Partial] = [:]
        var order: [UInt16] = []

        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + 4 <= length {
                let size = Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard size >= 4, offset + size <= length else { break }
                defer { offset += size }
                let type = Int32(raw[offset + 3])
                if type == RTM_IFINFO2, size >= MemoryLayout<if_msghdr2>.size {
                    let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    guard if_indextoname(UInt32(header.ifm_index), &name) != nil else { continue }
                    let flags = header.ifm_flags
                    var partial = byIndex[header.ifm_index] ?? Partial()
                    if byIndex[header.ifm_index] == nil { order.append(header.ifm_index) }
                    partial.name = String(
                        decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    partial.isUp = flags & IFF_UP != 0 && flags & IFF_RUNNING != 0
                    partial.isLoopback = flags & IFF_LOOPBACK != 0
                    partial.counters = NetworkCounters(
                        received: header.ifm_data.ifi_ibytes, sent: header.ifm_data.ifi_obytes)
                    byIndex[header.ifm_index] = partial
                } else if type == RTM_NEWADDR, size >= MemoryLayout<ifa_msghdr>.size {
                    let header = raw.loadUnaligned(fromByteOffset: offset, as: ifa_msghdr.self)
                    guard var partial = byIndex[header.ifam_index], partial.ipv4 == nil,
                        let address = interfaceAddress(
                            raw, from: offset + MemoryLayout<ifa_msghdr>.size, end: offset + size,
                            mask: header.ifam_addrs)
                    else { continue }
                    partial.ipv4 = address
                    byIndex[header.ifam_index] = partial
                }
            }
        }
        return order.compactMap { index in
            guard let partial = byIndex[index], let counters = partial.counters else { return nil }
            return InterfaceInfo(
                name: partial.name, ipv4: partial.ipv4, isUp: partial.isUp, isLoopback: partial.isLoopback,
                counters: counters)
        }
    }

    private static func interfaceAddress(_ raw: UnsafeRawBufferPointer, from start: Int, end: Int, mask: Int32)
        -> String?
    {
        var position = start
        for bit in 0..<Int(RTAX_MAX) where mask & (1 << Int32(bit)) != 0 {
            guard position + 2 <= end else { return nil }
            let length = Int(raw[position])
            let family = Int32(raw[position + 1])
            if bit == Int(RTAX_IFA), family == AF_INET, position + 8 <= end {
                return "\(raw[position + 4]).\(raw[position + 5]).\(raw[position + 6]).\(raw[position + 7])"
            }
            position += length == 0 ? 4 : (length + 3) & ~3
        }
        return nil
    }
}
