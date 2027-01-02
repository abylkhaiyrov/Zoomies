import Foundation

public struct ProcessCPUSample: Sendable, Equatable {
    public var pid: Int32
    public var startTime: UInt64
    public var cpuNanoseconds: UInt64

    public init(pid: Int32, startTime: UInt64, cpuNanoseconds: UInt64) {
        self.pid = pid
        self.startTime = startTime
        self.cpuNanoseconds = cpuNanoseconds
    }
}

public struct ProcessCPUUsage: Sendable, Equatable {
    public var pid: Int32
    public var fraction: Double

    public init(pid: Int32, fraction: Double) {
        self.pid = pid
        self.fraction = fraction
    }
}

public struct TopProcessTracker: Sendable {
    public static let limit = 3
    public static let minimumInterval = 0.5

    private var previous: [Int32: ProcessCPUSample] = [:]
    private var sampledAt: Double?
    public private(set) var top: [ProcessCPUUsage] = []

    public init() {}

    public func needsSample(at time: Double) -> Bool {
        guard let sampledAt else { return true }
        return time - sampledAt >= Self.minimumInterval
    }

    public mutating func update(_ samples: [ProcessCPUSample], at time: Double, processors: Int) {
        if let sampledAt, time > sampledAt {
            let capacity = (time - sampledAt) * 1e9 * Double(max(processors, 1))
            top = samples.compactMap { sample -> ProcessCPUUsage? in
                guard let before = previous[sample.pid], before.startTime == sample.startTime,
                    sample.cpuNanoseconds > before.cpuNanoseconds
                else { return nil }
                let used = Double(sample.cpuNanoseconds - before.cpuNanoseconds)
                return ProcessCPUUsage(pid: sample.pid, fraction: min(used / capacity, 1))
            }
            .sorted { ($1.fraction, $0.pid) < ($0.fraction, $1.pid) }
            .prefix(Self.limit)
            .map { $0 }
        }
        previous = Dictionary(samples.map { ($0.pid, $0) }, uniquingKeysWith: { _, last in last })
        sampledAt = time
    }
}

public enum ProcessDisplayName {
    public static func choose(name: String, path: String?) -> String? {
        let file = path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        if !file.isEmpty, file.hasPrefix(name) { return file }
        return name.isEmpty ? nil : name
    }
}
