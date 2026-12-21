import AppKit
import ZoomiesCore

/// The single place where modules are created and connected. Data flows one way:
/// sources → services → animation engine → status item.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let paths: AppPaths
    private let settingsStore = SettingsStore()
    private let metricsService: any MetricsProviding = MetricsService()
    private let customStore: any CustomMetricsProviding
    private let runnerStore: any RunnerProviding
    private let stateObserver = SystemStateObserver()
    private let batteryMonitor = BatteryMonitor()
    private let loginItem = LoginItemService()
    private let engine = AnimationEngine()
    private var statusItemController: StatusItemController?
    private lazy var settingsWindow = SettingsWindowController(host: self)

    private var inputs = SpeedInputs()
    private var catalog = RunnerCatalog()
    private var custom = MetricsSnapshot.empty
    private var loadedEntry: RunnerEntry?
    private var menuOpen = false
    private var sourceName = ""
    private var tasks: [Task<Void, Never>] = []

    override init() {
        let paths = AppPaths()
        self.paths = paths
        customStore = CustomMetricsStore(paths: paths)
        runnerStore = RunnerStore(paths: paths)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        paths.createUserDirectories()

        let controller = StatusItemController(actions: self, data: self)
        statusItemController = controller
        engine.sink = controller
        engine.setRange(settingsStore.settings.speedRange)
        controller.setShowPercent(settingsStore.settings.showPercent)

        stateObserver.onPauseReasonsChange = { [weak self] reasons in self?.setPauseReasons(reasons) }
        stateObserver.onLowPowerChange = { [weak self] enabled in self?.engine.setLowPowerMode(enabled) }
        stateObserver.start()
        engine.setLowPowerMode(stateObserver.isLowPowerMode)
        batteryMonitor.start()

        settingsStore.addObserver { [weak self] settings in self?.settingsChanged(settings) }

        let readings = metricsService.readings
        let catalogs = runnerStore.catalogs
        let snapshots = customStore.snapshots
        tasks = [
            Task { [weak self] in for await reading in readings { self?.handle(reading) } },
            Task { [weak self] in for await catalog in catalogs { self?.handle(catalog) } },
            Task { [weak self] in for await snapshot in snapshots { self?.handle(snapshot) } },
        ]
        runnerStore.start()
        customStore.start()
        updateSourceName()
        updatePolling()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tasks.forEach { $0.cancel() }
        stateObserver.stop()
        batteryMonitor.stop()
    }

    // MARK: Data flow

    private func handle(_ reading: SpeedReading) {
        switch reading.kind {
        case .cpu:
            inputs.cpu = reading.value
            statusItemController?.updateMenuCPU(reading.value)
        case .memory:
            inputs.memory = reading.value
        }
        refreshLoad()
    }

    private func handle(_ catalog: RunnerCatalog) {
        self.catalog = catalog
        let ready = catalog.entries.filter { $0.descriptor != nil }.count
        Log.runners.info("catalog: \(ready) ready, \(catalog.entries.count - ready) invalid")
        applyRunner()
        settingsWindow.refresh()
    }

    private func handle(_ snapshot: MetricsSnapshot) {
        custom = snapshot
        Log.metrics.info("custom metrics: \(snapshot.metrics.count) loaded, \(snapshot.issues.count) errors")
        inputs.custom = Dictionary(uniqueKeysWithValues: snapshot.metrics.map { ($0.id, $0) })
        updateSourceName()
        refreshLoad()
        settingsWindow.refresh()
    }

    private func settingsChanged(_ settings: AppSettings) {
        engine.setRange(settings.speedRange)
        statusItemController?.setShowPercent(settings.showPercent)
        applyRunner()
        updateSourceName()
        updatePolling()
        refreshLoad()
        settingsWindow.refresh()
    }

    private func refreshLoad() {
        let load = SpeedSource.load(for: settingsStore.settings.speedSource, inputs: inputs)
        engine.setLoad(load ?? 0)
        statusItemController?.setLoad(load, sourceName: sourceName)
    }

    private func updateSourceName() {
        sourceName = Localized.sourceName(settingsStore.settings.speedSource, metrics: custom.metrics)
    }

    /// CPU and memory are polled only when something needs them: the speed source, or the open menu.
    private func updatePolling() {
        var kinds: Set<SystemMetricKind> = []
        switch settingsStore.settings.speedSource {
        case .cpu: kinds.insert(.cpu)
        case .memory: kinds.insert(.memory)
        case .custom: break
        }
        if menuOpen { kinds.insert(.cpu) }
        metricsService.setPolling(kinds)
    }

    /// Pauses or resumes the frame timer and the poll timer, and logs why (visible in Console.app,
    /// subsystem `com.abylkhaiyrov.zoomies`, category `engine`).
    private func setPauseReasons(_ reasons: PauseReasons) {
        if reasons.isPaused {
            Log.engine.notice("paused: \(reasons.description, privacy: .public)")
        } else {
            Log.engine.notice("resumed")
        }
        engine.setPaused(reasons.isPaused)
        metricsService.setSuspended(reasons.isPaused)
    }

    private func applyRunner() {
        guard !catalog.entries.isEmpty else { return }
        let wanted = settingsStore.settings.runnerID
        let fallback = AppSettings.defaultRunnerID
        let exists = catalog.entries.contains { $0.id == wanted }
        if !exists && wanted != fallback {
            // The chosen runner is gone: go back to the default one.
            Log.runners.notice("runner \(wanted, privacy: .public) is missing, using \(fallback, privacy: .public)")
            settingsStore.update { $0.runnerID = fallback }
            return
        }
        guard let entry = catalog.ready(id: wanted) ?? catalog.ready(id: fallback),
            entry != loadedEntry
        else { return }
        guard let runner = RunnerImageLoader.load(entry) else { return }
        loadedEntry = entry
        Log.runners.info("showing runner \(entry.id, privacy: .public), \(runner.frames.count) frames")
        statusItemController?.setRunner(runner)
        engine.setRunner(frameCount: runner.frames.count, speedFactor: runner.speedFactor)
    }

    // MARK: Alerts

    private func showError(_ message: String, detail: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = detail
        alert.runModal()
    }

    private func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}

// MARK: - Menu

extension AppDelegate: StatusItemActions, StatusItemDataSource {
    var settings: AppSettings { settingsStore.settings }
    var runnerCatalog: RunnerCatalog { catalog }
    var customMetrics: MetricsSnapshot { custom }
    var lastCPULoad: Double? { inputs.cpu }
    var launchAtLoginEnabled: Bool { loginItem.isEnabled }
    var battery: BatteryInfo? { batteryMonitor.info }

    func systemSnapshot() -> SystemMetricsSnapshot { metricsService.snapshot() }

    func selectRunner(id: String) { settingsStore.update { $0.runnerID = id } }
    func selectSource(_ source: SpeedSourceKind) { settingsStore.update { $0.speedSource = source } }
    func setShowPercent(_ show: Bool) { settingsStore.update { $0.showPercent = show } }
    func setSpeedRange(_ range: SpeedRange) { settingsStore.update { $0.speedRange = range } }

    func openZoomiesFolder() { NSWorkspace.shared.open(paths.root) }
    func openSettings() { settingsWindow.show() }
    func toggleLaunchAtLogin() { setLaunchAtLogin(!loginItem.isEnabled) }

    func showAbout() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    func quit() { NSApp.terminate(nil) }

    func menuVisibilityChanged(isOpen: Bool) {
        menuOpen = isOpen
        updatePolling()
    }
}

// MARK: - Settings window

extension AppDelegate: SettingsHost {
    var language: AppLanguage { settingsStore.language }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try loginItem.setEnabled(enabled)
        } catch {
            Log.settings.error("login item: \(error.localizedDescription, privacy: .public)")
            showError(String(localized: "Could not change Launch at Login"), detail: error.localizedDescription)
        }
        settingsWindow.refresh()
    }

    func setLanguage(_ language: AppLanguage) {
        guard language != settingsStore.language else { return }
        settingsStore.setLanguage(language)
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = String(localized: "Restart Zoomies to change the language?")
        alert.informativeText = String(localized: "The new language is used after Zoomies restarts.")
        alert.addButton(withTitle: String(localized: "Restart Now"))
        alert.addButton(withTitle: String(localized: "Later"))
        if alert.runModal() == .alertFirstButtonReturn { relaunch() }
    }
}
