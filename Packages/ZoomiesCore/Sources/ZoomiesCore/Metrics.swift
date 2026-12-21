import Foundation

public enum MetricLimits {
    public static let maxFileBytes = 64 * 1024
    public static let maxMetrics = 20
    public static let maxIDLength = 32
    public static let maxTitleLength = 40
    public static let maxUnitLength = 8
    public static let supportedSchemaVersion = 1
}

public enum MetricLevel: String, Sendable, Equatable, Decodable {
    case normal, warning, critical
}

public enum MetricValue: Sendable, Equatable, Decodable {
    case number(Double)
    case text(String)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            guard number.isFinite else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "value must be finite")
            }
            self = .number(number)
        } else if let text = try? container.decode(String.self) {
            self = .text(text)
        } else {
            throw DecodingError.typeMismatch(
                MetricValue.self,
                .init(codingPath: decoder.codingPath, debugDescription: "number or string"))
        }
    }
}

public struct CustomMetric: Sendable, Equatable {
    public var id: String
    public var title: String
    public var value: MetricValue
    public var max: Double?
    public var unit: String?
    public var level: MetricLevel
    public var updatedAt: Date?
    public var ttl: Int?

    public init(
        id: String, title: String, value: MetricValue, max: Double? = nil, unit: String? = nil,
        level: MetricLevel = .normal, updatedAt: Date? = nil, ttl: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.value = value
        self.max = max
        self.unit = unit
        self.level = level
        self.updatedAt = updatedAt
        self.ttl = ttl
    }

    /// Expired when both `updatedAt` and `ttl` are set and `updatedAt + ttl` is in the past.
    public func isStale(at now: Date) -> Bool {
        guard let updatedAt, let ttl else { return false }
        return now > updatedAt.addingTimeInterval(TimeInterval(ttl))
    }

    /// `value / max` clamped to 0…1. `nil` unless the value is a number and `max` is set.
    public var loadFraction: Double? {
        guard case .number(let number) = value, let max, max > 0 else { return nil }
        return FrameTiming.clampUnit(number / max)
    }

    /// Value and unit as shown in the menu, formatted with the given locale.
    public func displayValue(locale: Locale = .current) -> String {
        let text: String
        switch value {
        case .text(let string):
            text = string
        case .number(let number):
            text = number.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        }
        guard let unit, !unit.isEmpty else { return text }
        let glued = unit.first.map { $0 == "%" || $0 == "°" } ?? false
        return glued ? text + unit : text + " " + unit
    }
}

public enum MetricsFileError: Error, Sendable, Equatable {
    case tooLarge
    case unreadable
    case invalidJSON
    case unsupportedSchema(Int)
    case invalidField(String)
    case tooManyMetrics
    case duplicateID(String)
}

public enum MetricValidation {
    public static func isValidID(_ id: String) -> Bool {
        guard !id.isEmpty, id.utf8.count <= MetricLimits.maxIDLength else { return false }
        return id.utf8.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2D }
    }
}

/// Parser for one metrics JSON file (schema version 1).
public enum MetricsFileParser {
    private struct Header: Decodable {
        var schemaVersion: Int
    }

    private struct File: Decodable {
        var schemaVersion: Int
        var metrics: [Raw]
    }

    private struct Raw: Decodable {
        var id: String
        var title: String
        var value: MetricValue
        var max: Double?
        var unit: String?
        var level: MetricLevel?
        var updatedAt: String?
        var ttl: Int?
    }

    public static func parse(_ data: Data) -> Result<[CustomMetric], MetricsFileError> {
        if data.count > MetricLimits.maxFileBytes { return .failure(.tooLarge) }
        let decoder = JSONDecoder()
        let header: Header
        do {
            header = try decoder.decode(Header.self, from: data)
        } catch let error as DecodingError {
            if case .dataCorrupted(let context) = error, context.codingPath.isEmpty {
                return .failure(.invalidJSON)
            }
            return .failure(.invalidField(path(of: error)))
        } catch {
            return .failure(.invalidJSON)
        }
        guard header.schemaVersion == MetricLimits.supportedSchemaVersion else {
            return .failure(.unsupportedSchema(header.schemaVersion))
        }
        let file: File
        do {
            file = try decoder.decode(File.self, from: data)
        } catch let error as DecodingError {
            return .failure(.invalidField(path(of: error)))
        } catch {
            return .failure(.invalidJSON)
        }
        if file.metrics.count > MetricLimits.maxMetrics { return .failure(.tooManyMetrics) }

        var seen = Set<String>()
        var result: [CustomMetric] = []
        for (index, raw) in file.metrics.enumerated() {
            let prefix = "metrics.\(index)."
            guard MetricValidation.isValidID(raw.id) else { return .failure(.invalidField(prefix + "id")) }
            guard seen.insert(raw.id).inserted else { return .failure(.duplicateID(raw.id)) }
            guard !raw.title.isEmpty, raw.title.count <= MetricLimits.maxTitleLength else {
                return .failure(.invalidField(prefix + "title"))
            }
            if let unit = raw.unit, unit.count > MetricLimits.maxUnitLength {
                return .failure(.invalidField(prefix + "unit"))
            }
            if let max = raw.max, !(max.isFinite && max > 0) {
                return .failure(.invalidField(prefix + "max"))
            }
            if let ttl = raw.ttl, ttl < 0 { return .failure(.invalidField(prefix + "ttl")) }
            var date: Date?
            if let text = raw.updatedAt {
                guard let parsed = parseDate(text) else {
                    return .failure(.invalidField(prefix + "updatedAt"))
                }
                date = parsed
            }
            result.append(
                CustomMetric(
                    id: raw.id, title: raw.title, value: raw.value, max: raw.max, unit: raw.unit,
                    level: raw.level ?? .normal, updatedAt: date, ttl: raw.ttl))
        }
        return .success(result)
    }

    public static func parseDate(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    private static func path(of error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case .typeMismatch(_, let value), .valueNotFound(_, let value), .dataCorrupted(let value):
            context = value
        case .keyNotFound(let key, let value):
            context = .init(codingPath: value.codingPath + [key], debugDescription: "")
        @unknown default:
            return "$"
        }
        let keys = context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }
        return keys.isEmpty ? "$" : keys.joined(separator: ".")
    }
}

/// One file's contribution to the merged metric list.
public struct MetricsFileEntry: Sendable, Equatable {
    public var name: String
    /// Metrics to show: freshly parsed, or the previous values if the file is currently broken.
    public var metrics: [CustomMetric]
    public var error: MetricsFileError?

    public init(name: String, metrics: [CustomMetric], error: MetricsFileError? = nil) {
        self.name = name
        self.metrics = metrics
        self.error = error
    }
}

public struct MetricsIssue: Sendable, Equatable {
    public var file: String
    public var error: MetricsFileError
}

public struct MetricsSnapshot: Sendable, Equatable {
    public var metrics: [CustomMetric]
    public var issues: [MetricsIssue]

    public static let empty = MetricsSnapshot(metrics: [], issues: [])
}

public enum MetricsAggregator {
    /// Merges metrics from all files. Files are processed in name order; the first definition of an id
    /// wins, and metrics beyond the global limit are dropped with an issue.
    public static func merge(_ entries: [MetricsFileEntry]) -> MetricsSnapshot {
        var metrics: [CustomMetric] = []
        var issues: [MetricsIssue] = []
        var ids = Set<String>()
        var overflowed = Set<String>()
        for entry in entries.sorted(by: { $0.name < $1.name }) {
            if let error = entry.error { issues.append(MetricsIssue(file: entry.name, error: error)) }
            for metric in entry.metrics {
                guard ids.insert(metric.id).inserted else {
                    issues.append(MetricsIssue(file: entry.name, error: .duplicateID(metric.id)))
                    continue
                }
                if metrics.count >= MetricLimits.maxMetrics {
                    if overflowed.insert(entry.name).inserted {
                        issues.append(MetricsIssue(file: entry.name, error: .tooManyMetrics))
                    }
                    continue
                }
                metrics.append(metric)
            }
        }
        return MetricsSnapshot(metrics: metrics, issues: issues)
    }
}
