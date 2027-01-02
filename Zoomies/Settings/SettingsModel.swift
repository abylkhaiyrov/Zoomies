import Foundation
import Observation
import ZoomiesCore

@MainActor
protocol SettingsHost: AnyObject {
    var settings: AppSettings { get }
    var runnerCatalog: RunnerCatalog { get }
    var customMetrics: MetricsSnapshot { get }
    var launchAtLoginEnabled: Bool { get }
    var launchAtLoginAvailable: Bool { get }
    var language: AppLanguage { get }
    func selectRunner(id: String)
    func selectSource(_ source: SpeedSourceKind)
    func setShowPercent(_ show: Bool)
    func setSpeedRange(_ range: SpeedRange)
    func setShowExternalIP(_ show: Bool)
    func setLaunchAtLogin(_ enabled: Bool)
    func setLanguage(_ language: AppLanguage)
    var limitAccounts: [LimitAccount] { get }
    func setShowCodexLimits(_ show: Bool)
    func setShowClaudeLimits(_ show: Bool)
    func limitProgram(_ provider: LimitProvider) -> String?
    func addLimitFolder(_ provider: LimitProvider)
    func removeLimitFolder(_ path: String)
}

@MainActor
@Observable
final class SettingsModel {
    @ObservationIgnored private unowned let host: any SettingsHost
    private(set) var settings: AppSettings
    private(set) var runners: [RunnerEntry] = []
    private(set) var sources: [SpeedSourceChoice] = []
    private(set) var launchAtLogin = false
    private(set) var launchAvailable = true
    private(set) var language: AppLanguage
    private(set) var codexProgram: String?
    private(set) var claudeProgram: String?

    init(host: any SettingsHost) {
        self.host = host
        settings = host.settings
        language = host.language
        refresh()
    }

    func refresh() {
        settings = host.settings
        language = host.language
        launchAtLogin = host.launchAtLoginEnabled
        launchAvailable = host.launchAtLoginAvailable
        codexProgram = host.limitProgram(.codex)
        claudeProgram = host.limitProgram(.claude)
        runners = host.runnerCatalog.entries.filter { $0.descriptor != nil }
        sources = Localized.speedSources(metrics: host.customMetrics.metrics, limits: host.limitAccounts)
    }

    var runnerID: String {
        get { settings.runnerID }
        set {
            host.selectRunner(id: newValue)
            refresh()
        }
    }

    var sourceID: String {
        get { settings.speedSource.rawValue }
        set {
            if let source = SpeedSourceKind(rawValue: newValue) { host.selectSource(source) }
            refresh()
        }
    }

    var showPercent: Bool {
        get { settings.showPercent }
        set {
            host.setShowPercent(newValue)
            refresh()
        }
    }

    var showExternalIP: Bool {
        get { settings.showExternalIP }
        set {
            host.setShowExternalIP(newValue)
            refresh()
        }
    }

    var slowInterval: Double {
        get { settings.speedRange.slowInterval }
        set {
            host.setSpeedRange(SpeedRange(slowInterval: newValue, fastInterval: settings.speedRange.fastInterval))
            refresh()
        }
    }

    var fastInterval: Double {
        get { settings.speedRange.fastInterval }
        set {
            host.setSpeedRange(SpeedRange(slowInterval: settings.speedRange.slowInterval, fastInterval: newValue))
            refresh()
        }
    }

    var launchesAtLogin: Bool {
        get { launchAtLogin }
        set {
            host.setLaunchAtLogin(newValue)
            refresh()
        }
    }

    var languageChoice: AppLanguage {
        get { language }
        set {
            host.setLanguage(newValue)
            refresh()
        }
    }

    var showCodexLimits: Bool {
        get { settings.showCodexLimits }
        set {
            host.setShowCodexLimits(newValue)
            refresh()
        }
    }

    var showClaudeLimits: Bool {
        get { settings.showClaudeLimits }
        set {
            host.setShowClaudeLimits(newValue)
            refresh()
        }
    }

    func addLimitFolder(_ provider: LimitProvider) {
        host.addLimitFolder(provider)
        refresh()
    }

    func removeLimitFolder(_ path: String) {
        host.removeLimitFolder(path)
        refresh()
    }

    func resetRange() {
        host.setSpeedRange(SpeedRange())
        refresh()
    }
}
