import Foundation

@MainActor
struct AppEnvironment {
    var paths: AppPaths
    var settingsStore: SettingsStore
    var metricsService: any MetricsProviding
    var customStore: any CustomMetricsProviding
    var runnerStore: any RunnerProviding

    static func live() -> AppEnvironment {
        let paths = AppPaths()
        return AppEnvironment(
            paths: paths, settingsStore: SettingsStore(), metricsService: MetricsService(),
            customStore: CustomMetricsStore(paths: paths), runnerStore: RunnerStore(paths: paths))
    }

    static func make() -> AppEnvironment {
        #if DEBUG
        if DemoMode.isEnabled { return DemoMode.environment() }
        #endif
        return live()
    }
}
