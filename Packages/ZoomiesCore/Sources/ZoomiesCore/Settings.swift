public struct AppSettings: Sendable, Equatable {
    public static let currentVersion = 2
    public static let defaultRunnerID = "cat"

    public var runnerID: String
    public var speedSource: SpeedSourceKind
    public var showPercent: Bool
    public var speedRange: SpeedRange
    public var showExternalIP: Bool
    public var showCodexLimits: Bool
    public var codexHomes: [String]
    public var showClaudeLimits: Bool
    public var claudeHomes: [String]
    public var codexLimitsConfirmed: Bool
    public var claudeLimitsConfirmed: Bool

    public init(
        runnerID: String = defaultRunnerID, speedSource: SpeedSourceKind = .cpu,
        showPercent: Bool = true, speedRange: SpeedRange = SpeedRange(), showExternalIP: Bool = false,
        showCodexLimits: Bool = false, codexHomes: [String] = [],
        showClaudeLimits: Bool = false, claudeHomes: [String] = [],
        codexLimitsConfirmed: Bool = false, claudeLimitsConfirmed: Bool = false
    ) {
        self.runnerID = runnerID
        self.speedSource = speedSource
        self.showPercent = showPercent
        self.speedRange = speedRange
        self.showExternalIP = showExternalIP
        self.showCodexLimits = showCodexLimits
        self.codexHomes = codexHomes
        self.showClaudeLimits = showClaudeLimits
        self.claudeHomes = claudeHomes
        self.codexLimitsConfirmed = codexLimitsConfirmed
        self.claudeLimitsConfirmed = claudeLimitsConfirmed
    }

    public init(
        runnerID: String?, speedSource: String?, showPercent: Bool?, slowInterval: Double?,
        fastInterval: Double?, showExternalIP: Bool? = nil, showCodexLimits: Bool? = nil, codexHomes: [String]? = nil,
        showClaudeLimits: Bool? = nil, claudeHomes: [String]? = nil, codexLimitsConfirmed: Bool? = nil,
        claudeLimitsConfirmed: Bool? = nil
    ) {
        let runner = runnerID.flatMap { RunnerValidator.isValidID($0) ? $0 : nil }
        self.init(
            runnerID: runner ?? Self.defaultRunnerID,
            speedSource: speedSource.flatMap(SpeedSourceKind.init(rawValue:)) ?? .cpu,
            showPercent: showPercent ?? true,
            speedRange: SpeedRange(
                slowInterval: slowInterval ?? SpeedRange.defaultSlow,
                fastInterval: fastInterval ?? SpeedRange.defaultFast),
            showExternalIP: showExternalIP ?? false, showCodexLimits: showCodexLimits ?? false,
            codexHomes: codexHomes ?? [], showClaudeLimits: showClaudeLimits ?? false,
            claudeHomes: claudeHomes ?? [], codexLimitsConfirmed: codexLimitsConfirmed ?? false,
            claudeLimitsConfirmed: claudeLimitsConfirmed ?? false)
    }

    public func needsLimitsConsent(_ provider: LimitProvider) -> Bool {
        switch provider {
        case .codex: !codexLimitsConfirmed
        case .claude: !claudeLimitsConfirmed
        }
    }

    public mutating func setLimits(_ provider: LimitProvider, shown: Bool) {
        switch provider {
        case .codex:
            showCodexLimits = shown
            codexLimitsConfirmed = codexLimitsConfirmed || shown
        case .claude:
            showClaudeLimits = shown
            claudeLimitsConfirmed = claudeLimitsConfirmed || shown
        }
    }
}

public enum SettingsMigration {

    public static func needsMigration(storedVersion: Int) -> Bool {
        storedVersion != AppSettings.currentVersion
    }

    public static func intervals(storedVersion: Int, slow: Double?, fast: Double?) -> (slow: Double?, fast: Double?) {
        guard storedVersion < 2, let slow, let fast else { return (slow, fast) }
        let isLegacy = abs(slow - SpeedRange.legacySlow) < 1e-9 && abs(fast - SpeedRange.legacyFast) < 1e-9
        return isLegacy ? (nil, nil) : (slow, fast)
    }
}

public enum PathContainment {

    public static func isContained(path: String, in root: String) -> Bool {
        let base = root.hasSuffix("/") ? root : root + "/"
        return path == root || path.hasPrefix(base)
    }
}
