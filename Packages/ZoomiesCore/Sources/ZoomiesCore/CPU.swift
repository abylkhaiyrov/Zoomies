public struct CPUTicks: Sendable, Equatable {
    public var user: UInt32
    public var system: UInt32
    public var idle: UInt32
    public var nice: UInt32

    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public struct CPUBreakdown: Sendable, Equatable {
    public var user: Double
    public var system: Double
    public var idle: Double

    public init(user: Double, system: Double, idle: Double) {
        self.user = user
        self.system = system
        self.idle = idle
    }

    public var busy: Double { user + system }
}

public enum CPUMath {
    public static func breakdown(from previous: CPUTicks, to current: CPUTicks) -> CPUBreakdown? {
        let user = UInt64(current.user &- previous.user) + UInt64(current.nice &- previous.nice)
        let system = UInt64(current.system &- previous.system)
        let idle = UInt64(current.idle &- previous.idle)
        let total = user + system + idle
        guard total > 0 else { return nil }
        let scale = Double(total)
        return CPUBreakdown(user: Double(user) / scale, system: Double(system) / scale, idle: Double(idle) / scale)
    }

    public static func load(from previous: CPUTicks, to current: CPUTicks) -> Double? {
        let user = UInt64(current.user &- previous.user)
        let system = UInt64(current.system &- previous.system)
        let nice = UInt64(current.nice &- previous.nice)
        let idle = UInt64(current.idle &- previous.idle)
        let busy = user + system + nice
        let total = busy + idle
        guard total > 0 else { return nil }
        return Double(busy) / Double(total)
    }
}

public protocol CPUSampling: Sendable {
    func readTicks() -> CPUTicks?
}

public struct CPULoadTracker: Sendable {
    private var baseline: CPUTicks?

    public init() {}

    public mutating func reset() {
        baseline = nil
    }

    public mutating func update(_ ticks: CPUTicks) -> Double? {
        defer { baseline = ticks }
        guard let baseline else { return nil }
        return CPUMath.load(from: baseline, to: ticks)
    }

    public mutating func updateBreakdown(_ ticks: CPUTicks) -> CPUBreakdown? {
        defer { baseline = ticks }
        guard let baseline else { return nil }
        return CPUMath.breakdown(from: baseline, to: ticks)
    }
}
