import Foundation
import ZoomiesCore

enum AppLanguage: String, CaseIterable, Sendable {
    case system, en, ru, es, zhHans = "zh-Hans"
}

@MainActor
final class SettingsStore {
    private enum Key {
        static let version = "settingsVersion"
        static let runner = "runnerID"
        static let source = "speedSource"
        static let showPercent = "showPercent"
        static let externalIP = "showExternalIP"
        static let slow = "slowInterval"
        static let fast = "fastInterval"
        static let language = "language"
        static let codexLimits = "showCodexLimits"
        static let codexHomes = "codexHomes"
        static let claudeLimits = "showClaudeLimits"
        static let claudeHomes = "claudeHomes"
        static let codexConfirmed = "codexLimitsConfirmed"
        static let claudeConfirmed = "claudeLimitsConfirmed"
        static let appleLanguages = "AppleLanguages"
    }

    private let defaults: UserDefaults
    private(set) var settings: AppSettings
    private var observers: [UUID: @MainActor (AppSettings) -> Void] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let intervals = SettingsMigration.intervals(
            storedVersion: defaults.integer(forKey: Key.version), slow: defaults.object(forKey: Key.slow) as? Double,
            fast: defaults.object(forKey: Key.fast) as? Double)
        settings = AppSettings(
            runnerID: defaults.string(forKey: Key.runner),
            speedSource: defaults.string(forKey: Key.source),
            showPercent: defaults.object(forKey: Key.showPercent) as? Bool,
            slowInterval: intervals.slow,
            fastInterval: intervals.fast,
            showExternalIP: defaults.object(forKey: Key.externalIP) as? Bool,
            showCodexLimits: defaults.object(forKey: Key.codexLimits) as? Bool,
            codexHomes: defaults.stringArray(forKey: Key.codexHomes),
            showClaudeLimits: defaults.object(forKey: Key.claudeLimits) as? Bool,
            claudeHomes: defaults.stringArray(forKey: Key.claudeHomes),
            codexLimitsConfirmed: defaults.object(forKey: Key.codexConfirmed) as? Bool,
            claudeLimitsConfirmed: defaults.object(forKey: Key.claudeConfirmed) as? Bool)
        if SettingsMigration.needsMigration(storedVersion: defaults.integer(forKey: Key.version)) {
            Log.settings.info("migrating settings to version \(AppSettings.currentVersion)")
            persist()
        }
    }

    var language: AppLanguage {
        defaults.string(forKey: Key.language).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    func setLanguage(_ language: AppLanguage) {
        defaults.set(language.rawValue, forKey: Key.language)
        if language == .system {
            defaults.removeObject(forKey: Key.appleLanguages)
        } else {
            defaults.set([language.rawValue], forKey: Key.appleLanguages)
        }
    }

    func update(_ change: (inout AppSettings) -> Void) {
        var copy = settings
        change(&copy)
        guard copy != settings else { return }
        settings = copy
        persist()
        for observer in observers.values { observer(copy) }
    }

    @discardableResult
    func addObserver(_ handler: @escaping @MainActor (AppSettings) -> Void) -> UUID {
        let id = UUID()
        observers[id] = handler
        return id
    }

    private func persist() {
        defaults.set(AppSettings.currentVersion, forKey: Key.version)
        defaults.set(settings.runnerID, forKey: Key.runner)
        defaults.set(settings.speedSource.rawValue, forKey: Key.source)
        defaults.set(settings.showPercent, forKey: Key.showPercent)
        defaults.set(settings.showExternalIP, forKey: Key.externalIP)
        defaults.set(settings.speedRange.slowInterval, forKey: Key.slow)
        defaults.set(settings.speedRange.fastInterval, forKey: Key.fast)
        defaults.set(settings.showCodexLimits, forKey: Key.codexLimits)
        defaults.set(settings.codexHomes, forKey: Key.codexHomes)
        defaults.set(settings.showClaudeLimits, forKey: Key.claudeLimits)
        defaults.set(settings.claudeHomes, forKey: Key.claudeHomes)
        defaults.set(settings.codexLimitsConfirmed, forKey: Key.codexConfirmed)
        defaults.set(settings.claudeLimitsConfirmed, forKey: Key.claudeConfirmed)
    }
}
