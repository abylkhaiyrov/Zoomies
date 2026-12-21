import Foundation
import ZoomiesCore

enum AppLanguage: String, CaseIterable, Sendable {
    case system, en, ru, es, zhHans = "zh-Hans"
}

/// Reads and writes settings in `UserDefaults`, with a schema version and sanitizing of bad values.
@MainActor
final class SettingsStore {
    private enum Key {
        static let version = "settingsVersion"
        static let runner = "runnerID"
        static let source = "speedSource"
        static let showPercent = "showPercent"
        static let slow = "slowInterval"
        static let fast = "fastInterval"
        static let language = "language"
        static let appleLanguages = "AppleLanguages"
    }

    private let defaults: UserDefaults
    private(set) var settings: AppSettings
    private var observers: [UUID: @MainActor (AppSettings) -> Void] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = AppSettings(
            runnerID: defaults.string(forKey: Key.runner),
            speedSource: defaults.string(forKey: Key.source),
            showPercent: defaults.object(forKey: Key.showPercent) as? Bool,
            slowInterval: defaults.object(forKey: Key.slow) as? Double,
            fastInterval: defaults.object(forKey: Key.fast) as? Double)
        if SettingsMigration.needsMigration(storedVersion: defaults.integer(forKey: Key.version)) {
            Log.settings.info("migrating settings to version \(AppSettings.currentVersion)")
            persist()
        }
    }

    var language: AppLanguage {
        defaults.string(forKey: Key.language).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    /// Takes effect after a restart.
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

    /// Calls `handler` after every change. Returns a token for `removeObserver`.
    @discardableResult
    func addObserver(_ handler: @escaping @MainActor (AppSettings) -> Void) -> UUID {
        let id = UUID()
        observers[id] = handler
        return id
    }

    func removeObserver(_ id: UUID) {
        observers[id] = nil
    }

    private func persist() {
        defaults.set(AppSettings.currentVersion, forKey: Key.version)
        defaults.set(settings.runnerID, forKey: Key.runner)
        defaults.set(settings.speedSource.rawValue, forKey: Key.source)
        defaults.set(settings.showPercent, forKey: Key.showPercent)
        defaults.set(settings.speedRange.slowInterval, forKey: Key.slow)
        defaults.set(settings.speedRange.fastInterval, forKey: Key.fast)
    }
}
