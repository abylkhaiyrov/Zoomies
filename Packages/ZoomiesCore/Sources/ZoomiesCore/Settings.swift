/// Persisted user settings, independent of where they are stored.
public struct AppSettings: Sendable, Equatable {
    public static let currentVersion = 1
    public static let defaultRunnerID = "cat"

    public var runnerID: String
    public var speedSource: SpeedSourceKind
    public var showPercent: Bool
    public var speedRange: SpeedRange

    public init(
        runnerID: String = defaultRunnerID, speedSource: SpeedSourceKind = .cpu,
        showPercent: Bool = true, speedRange: SpeedRange = SpeedRange()
    ) {
        self.runnerID = runnerID
        self.speedSource = speedSource
        self.showPercent = showPercent
        self.speedRange = speedRange
    }

    /// Builds settings from raw stored values; anything missing or unknown becomes the default.
    public init(
        runnerID: String?, speedSource: String?, showPercent: Bool?, slowInterval: Double?,
        fastInterval: Double?
    ) {
        let runner = runnerID.flatMap { RunnerValidator.isValidID($0) ? $0 : nil }
        self.init(
            runnerID: runner ?? Self.defaultRunnerID,
            speedSource: speedSource.flatMap(SpeedSourceKind.init(rawValue:)) ?? .cpu,
            showPercent: showPercent ?? true,
            speedRange: SpeedRange(
                slowInterval: slowInterval ?? SpeedRange.defaultSlow,
                fastInterval: fastInterval ?? SpeedRange.defaultFast))
    }
}

public enum SettingsMigration {
    /// Version to write after migrating. Version 0 (no key) is the pre-release layout, which is
    /// compatible with version 1, so only the version key needs to be set.
    public static func needsMigration(storedVersion: Int) -> Bool {
        storedVersion != AppSettings.currentVersion
    }
}

public enum PathContainment {
    /// `true` when `path` is `root` itself or lies inside it. Both paths must already be
    /// standardized with symlinks resolved.
    public static func isContained(path: String, in root: String) -> Bool {
        let base = root.hasSuffix("/") ? root : root + "/"
        return path == root || path.hasPrefix(base)
    }
}
