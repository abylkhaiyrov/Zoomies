import Foundation

public struct LoadHistory: Sendable, Equatable {
    public struct Point: Sendable, Equatable {
        public var age: Double
        public var value: Double

        public init(age: Double, value: Double) {
            self.age = age
            self.value = value
        }
    }

    public static let window = 60.0

    private var times: [Double]
    private var values: [Double]
    private var head = 0
    private var count = 0
    public let capacity: Int

    public init(capacity: Int = 60) {
        self.capacity = max(capacity, 1)
        times = Array(repeating: 0, count: self.capacity)
        values = Array(repeating: 0, count: self.capacity)
    }

    public mutating func append(_ value: Double, at time: Double) {
        let index = (head + count) % capacity
        times[index] = time
        values[index] = value
        if count < capacity {
            count += 1
        } else {
            head = (head + 1) % capacity
        }
    }

    public func points(at now: Double) -> [Point] {
        (0..<count).compactMap { offset in
            let index = (head + offset) % capacity
            let age = now - times[index]
            guard age >= 0, age <= Self.window else { return nil }
            return Point(age: age, value: values[index])
        }
    }

    public mutating func removeAll() {
        head = 0
        count = 0
    }
}

public struct NetworkCounters: Sendable, Equatable {
    public var received: UInt64
    public var sent: UInt64

    public init(received: UInt64, sent: UInt64) {
        self.received = received
        self.sent = sent
    }
}

public struct NetworkRate: Sendable, Equatable {
    public var download: Double
    public var upload: Double

    public init(download: Double, upload: Double) {
        self.download = download
        self.upload = upload
    }

    public static func between(_ previous: NetworkCounters, _ current: NetworkCounters, elapsed: Double) -> NetworkRate?
    {
        guard elapsed > 0 else { return nil }
        let received = Double(current.received &- previous.received)
        let sent = Double(current.sent &- previous.sent)
        return NetworkRate(download: received / elapsed, upload: sent / elapsed)
    }
}

public struct InterfaceInfo: Sendable, Equatable {
    public var name: String
    public var ipv4: String?
    public var isUp: Bool
    public var isLoopback: Bool
    public var counters: NetworkCounters

    public init(name: String, ipv4: String?, isUp: Bool, isLoopback: Bool, counters: NetworkCounters) {
        self.name = name
        self.ipv4 = ipv4
        self.isUp = isUp
        self.isLoopback = isLoopback
        self.counters = counters
    }
}

public enum PrimaryInterface {
    public static func choose(from interfaces: [InterfaceInfo]) -> InterfaceInfo? {
        let candidates = interfaces.filter { interface in
            guard interface.isUp, !interface.isLoopback, let address = interface.ipv4 else { return false }
            return !address.hasPrefix("169.254.")
        }
        return candidates.min { lhs, rhs in
            let left = (rank(lhs.name), lhs.name)
            let right = (rank(rhs.name), rhs.name)
            return left < right
        }
    }

    private static func rank(_ name: String) -> Int {
        if name == "en0" { return 0 }
        if name.hasPrefix("en") { return 1 }
        if name.hasPrefix("bridge") || name.hasPrefix("pdp_ip") { return 3 }
        return 2
    }
}

public enum UsageLevel: Sendable, Equatable {
    case normal, warning, critical

    public static func forUsage(_ fraction: Double) -> UsageLevel {
        if fraction >= 0.95 { return .critical }
        if fraction >= 0.80 { return .warning }
        return .normal
    }

    public static func forCharge(_ fraction: Double) -> UsageLevel {
        if fraction <= 0.10 { return .critical }
        if fraction <= 0.20 { return .warning }
        return .normal
    }
}

public enum MemoryPressure: Sendable, Equatable {
    case normal, warning, critical

    public init(sysctlLevel: Int) {
        switch sysctlLevel {
        case 2: self = .warning
        case 4: self = .critical
        default: self = .normal
        }
    }
}

public enum BatteryHealth {
    public static func maximumCapacityFraction(current: Int?, design: Int?) -> Double? {
        guard let current, let design, design > 0, current > 0 else { return nil }
        return min(Double(current) / Double(design), 1)
    }
}

public enum RateGraph {
    public static let minimumPeak = 102_400.0

    public static func normalized(_ points: [LoadHistory.Point], minimumPeak: Double = RateGraph.minimumPeak)
        -> [LoadHistory.Point]
    {
        let peak = max(points.map(\.value).max() ?? 0, minimumPeak)
        return points.map { LoadHistory.Point(age: $0.age, value: max($0.value, 0) / peak) }
    }
}
