import Foundation

public enum LimitProvider: String, Sendable, Equatable, CaseIterable {
    case codex, claude
}

public struct LimitWindow: Sendable, Equatable {
    public var minutes: Int
    public var usedPercent: Double
    public var resetsAt: Date?

    public init(minutes: Int, usedPercent: Double, resetsAt: Date? = nil) {
        self.minutes = minutes
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
    }

    public func hasReset(at now: Date) -> Bool {
        guard let resetsAt else { return false }
        return now >= resetsAt
    }

    public func usedFraction(at now: Date) -> Double? {
        hasReset(at: now) ? nil : FrameTiming.clampUnit(usedPercent / 100)
    }
}

public enum LimitProblem: Error, Sendable, Equatable {
    case toolMissing
    case unavailable
}

public struct LimitAccount: Sendable, Equatable, Identifiable {
    public static let staleAfter = 1800.0

    public var id: String
    public var provider: LimitProvider
    public var name: String
    public var plan: String?
    public var windows: [LimitWindow]
    public var updatedAt: Date?
    public var problem: LimitProblem?

    public init(
        id: String, provider: LimitProvider, name: String, plan: String? = nil, windows: [LimitWindow] = [],
        updatedAt: Date? = nil, problem: LimitProblem? = nil
    ) {
        self.id = id
        self.provider = provider
        self.name = name
        self.plan = plan
        self.windows = windows
        self.updatedAt = updatedAt
        self.problem = problem
    }

    public func isStale(at now: Date) -> Bool {
        guard let updatedAt else { return false }
        return now.timeIntervalSince(updatedAt) > Self.staleAfter
    }

    public func load(at now: Date) -> Double? {
        windows.compactMap { $0.usedFraction(at: now) }.max()
    }
}

public struct LimitReading: Sendable, Equatable {
    public var plan: String?
    public var windows: [LimitWindow]

    public init(plan: String? = nil, windows: [LimitWindow]) {
        self.plan = plan
        self.windows = windows
    }
}

public enum LimitAccountName {
    public static let maxLength = 20

    public static func slug(_ text: String) -> String {
        let allowed = text.lowercased().unicodeScalars.map { scalar -> Character in
            switch scalar {
            case "a"..."z", "0"..."9": Character(scalar)
            default: "-"
            }
        }
        let parts = String(allowed).split(separator: "-")
        return String(parts.joined(separator: "-").prefix(maxLength))
    }
}

public enum CodexLimitsParser {
    private struct Response: Decodable {
        var id: Int?
        var result: Result?
    }

    private struct Result: Decodable {
        var rateLimits: Snapshot
    }

    private struct Snapshot: Decodable {
        var primary: Window?
        var secondary: Window?
        var planType: String?
    }

    private struct Window: Decodable {
        var usedPercent: Double
        var windowDurationMins: Int?
        var resetsAt: Double?
    }

    public static func parse(line: Data, requestID: Int) -> LimitReading? {
        guard let response = try? JSONDecoder().decode(Response.self, from: line), response.id == requestID,
            let snapshot = response.result?.rateLimits
        else { return nil }
        let windows = [snapshot.primary, snapshot.secondary].compactMap { window -> LimitWindow? in
            guard let window, let minutes = window.windowDurationMins, minutes > 0 else { return nil }
            return LimitWindow(
                minutes: minutes, usedPercent: window.usedPercent,
                resetsAt: window.resetsAt.map(Date.init(timeIntervalSince1970:)))
        }
        return LimitReading(plan: snapshot.planType, windows: windows)
    }
}

public enum ClaudeUsageParser {
    private static let lines = [("Current session:", 300), ("Current week (all models):", 10_080)]
    private static let dateFormats = ["MMM d 'at' h:mma", "MMM d 'at' ha", "h:mma", "ha"]

    public static func parse(_ text: String, now: Date) -> [LimitWindow] {
        let rows = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.compactMap { prefix, minutes in
            guard let row = rows.first(where: { $0.hasPrefix(prefix) }),
                let match = row.firstMatch(of: /([0-9]+(?:\.[0-9]+)?)% used/),
                let used = Double(match.1)
            else { return nil }
            return LimitWindow(minutes: minutes, usedPercent: used, resetsAt: resetDate(in: row, now: now))
        }
    }

    private static func resetDate(in row: String, now: Date) -> Date? {
        guard let match = row.firstMatch(of: /resets (.+?) \(([^)]+)\)/),
            let zone = TimeZone(identifier: String(match.2))
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        for format in dateFormats {
            formatter.dateFormat = format
            guard let parsed = formatter.date(from: String(match.1)) else { continue }
            let dated = format.hasPrefix("MMM")
            let fields: Set<Calendar.Component> = dated ? [.month, .day, .hour, .minute] : [.hour, .minute]
            var parts = calendar.dateComponents(fields, from: parsed)
            let today = calendar.dateComponents([.year, .month, .day], from: now)
            parts.year = today.year
            if !dated {
                parts.month = today.month
                parts.day = today.day
            }
            guard let date = calendar.date(from: parts) else { return nil }
            guard date < now.addingTimeInterval(-86_400 * (dated ? 1 : 0)) else { return date }
            return calendar.date(byAdding: dated ? .year : .day, value: 1, to: date)
        }
        return nil
    }
}
