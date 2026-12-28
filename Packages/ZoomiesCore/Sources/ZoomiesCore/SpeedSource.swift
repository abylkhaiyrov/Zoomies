public enum SpeedSourceKind: Sendable, Equatable, Hashable {
    case cpu
    case memory
    case custom(id: String)
    case limit(id: String)

    public var rawValue: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memory"
        case .custom(let id): "custom:" + id
        case .limit(let id): "limit:" + id
        }
    }

    public init?(rawValue: String) {
        switch rawValue {
        case "cpu":
            self = .cpu
        case "memory":
            self = .memory
        default:
            let parts = rawValue.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2, MetricValidation.isValidID(parts[1]) else { return nil }
            switch parts[0] {
            case "custom": self = .custom(id: parts[1])
            case "limit": self = .limit(id: parts[1])
            default: return nil
            }
        }
    }
}

public struct SpeedInputs: Sendable, Equatable {
    public var cpu: Double?
    public var memory: Double?
    public var custom: [String: CustomMetric]

    public var limits: [String: Double]

    public init(
        cpu: Double? = nil, memory: Double? = nil, custom: [String: CustomMetric] = [:], limits: [String: Double] = [:]
    ) {
        self.cpu = cpu
        self.memory = memory
        self.custom = custom
        self.limits = limits
    }
}

public enum SpeedSource {

    public static func load(for source: SpeedSourceKind, inputs: SpeedInputs) -> Double? {
        let raw: Double?
        switch source {
        case .cpu: raw = inputs.cpu
        case .memory: raw = inputs.memory
        case .custom(let id): raw = inputs.custom[id]?.loadFraction
        case .limit(let id): raw = inputs.limits[id]
        }
        return raw.map(FrameTiming.clampUnit)
    }
}

public enum SpeedSourceResolver {

    public static func replacement(for source: SpeedSourceKind, metrics: [CustomMetric]) -> SpeedSourceKind? {
        guard case .custom(let id) = source else { return nil }
        let usable = metrics.contains { $0.id == id && $0.max != nil }
        return usable ? nil : .cpu
    }

    public static func replacement(for source: SpeedSourceKind, limitIDs: [String]) -> SpeedSourceKind? {
        guard case .limit(let id) = source else { return nil }
        return limitIDs.contains(id) ? nil : .cpu
    }
}
