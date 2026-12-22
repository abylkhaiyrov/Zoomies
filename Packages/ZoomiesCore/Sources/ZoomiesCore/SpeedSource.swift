public enum SpeedSourceKind: Sendable, Equatable, Hashable {
    case cpu
    case memory
    case custom(id: String)

    public var rawValue: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memory"
        case .custom(let id): "custom:" + id
        }
    }

    public init?(rawValue: String) {
        switch rawValue {
        case "cpu":
            self = .cpu
        case "memory":
            self = .memory
        default:
            guard rawValue.hasPrefix("custom:") else { return nil }
            let id = String(rawValue.dropFirst("custom:".count))
            guard MetricValidation.isValidID(id) else { return nil }
            self = .custom(id: id)
        }
    }
}

public struct SpeedInputs: Sendable, Equatable {
    public var cpu: Double?
    public var memory: Double?
    public var custom: [String: CustomMetric]

    public init(cpu: Double? = nil, memory: Double? = nil, custom: [String: CustomMetric] = [:]) {
        self.cpu = cpu
        self.memory = memory
        self.custom = custom
    }
}

public enum SpeedSource {

    public static func load(for source: SpeedSourceKind, inputs: SpeedInputs) -> Double? {
        let raw: Double?
        switch source {
        case .cpu: raw = inputs.cpu
        case .memory: raw = inputs.memory
        case .custom(let id): raw = inputs.custom[id]?.loadFraction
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
}
