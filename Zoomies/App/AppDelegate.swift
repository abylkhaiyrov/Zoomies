import AppKit
import ZoomiesCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let paths: AppPaths
    private let settingsStore: SettingsStore
    private let metricsService: any MetricsProviding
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
    private var networkProbe: NetworkProbe?
    private var processProbe: ProcessProbe?
    private var networkHistory = LoadHistory()
    private var sourceResetPending = false
    private var sourceResetShown = false
    private let externalIP = ExternalIPService()
    private var samplingCPU = false
    private lazy var limits = LimitsService(paths: paths)

    override init() {
        let environment = AppEnvironment.make()
        paths = environment.paths
        settingsStore = environment.settingsStore
        metricsService = environment.metricsService
        customStore = environment.customStore
        runnerStore = environment.runnerStore
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        paths.createUserDirectories()
        #if DEBUG
        DemoMode.prepare()
        #endif

        let controller = StatusItemController(actions: self, data: self)
        statusItemController = controller
        engine.sink = controller
        engine.setRange(settingsStore.settings.speedRange)
        controller.setShowPercent(settingsStore.settings.showPercent)

        stateObserver.onPauseReasonsChange = { [weak self] reasons in self?.setPauseReasons(reasons) }
        stateObserver.onLowPowerChange = { [weak self] enabled in self?.engine.setLowPowerMode(enabled) }
        stateObserver.onReduceMotionChange = { [weak self] enabled in self?.engine.setReduceMotion(enabled) }
        stateObserver.start()
        engine.setLowPowerMode(stateObserver.isLowPowerMode)
        engine.setReduceMotion(stateObserver.reducesMotion)
        batteryMonitor.start()

        settingsStore.addObserver { [weak self] settings in self?.settingsChanged(settings) }

        externalIP.onFailure = { reason in
            Log.network.info("external IP request failed: \(reason, privacy: .public)")
        }
        externalIP.onChange = { [weak self] in if self?.menuOpen == true { self?.statusItemController?.refreshMenu() } }
        engine.onPoll = { [weak self] in self?.poll() }
        engine.onResume = { [weak self] in self?.resumeSampling() }

        let catalogs = runnerStore.catalogs
        let snapshots = customStore.snapshots
        tasks = [
            Task { [weak self] in for await catalog in catalogs { self?.handle(catalog) } },
            Task { [weak self] in for await snapshot in snapshots { self?.handle(snapshot) } },
        ]
        limits.onChange = { [weak self] in self?.limitsChanged() }
        #if DEBUG
        let readsLimits = !DemoMode.isEnabled
        #else
        let readsLimits = true
        #endif
        if readsLimits { configureLimits(settingsStore.settings) }
        runnerStore.start()
        customStore.start()
        updateSourceName()
        updatePolling()
        #if DEBUG
        DemoCapture.run(controller)
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        tasks.forEach { $0.cancel() }
        stateObserver.stop()
        batteryMonitor.stop()
    }

    private func poll() {
        let source = settingsStore.settings.speedSource
        if source == .cpu || menuOpen, let load = metricsService.sampleCPU() {
            inputs.cpu = load
        }
        if source == .memory, let load = metricsService.sampleMemoryLoad() {
            inputs.memory = load
        }
        if case .limit = source { updateLimitInputs() }
        refreshLoad()
        if menuOpen { statusItemController?.refreshMenu() }
    }

    private func configureLimits(_ settings: AppSettings) {
        limits.configure(
            codex: settings.showCodexLimits ? settings.codexHomes : nil,
            claude: settings.showClaudeLimits ? settings.claudeHomes : nil)
    }

    private func updateLimitInputs() {
        let now = Date()
        inputs.limits = Dictionary(
            limitAccounts.compactMap { account in account.load(at: now).map { (account.id, $0) } },
            uniquingKeysWith: max)
    }

    private func limitsChanged() {
        updateLimitInputs()
        resetMissingLimitSource()
        updateSourceName()
        refreshLoad()
        settingsWindow.refresh()
        if menuOpen { statusItemController?.refreshMenuLimits() }
    }

    private func resetMissingLimitSource() {
        guard
            let replacement = SpeedSourceResolver.replacement(
                for: settingsStore.settings.speedSource, limitIDs: limitAccounts.map(\.id))
        else { return }
        Log.settings.notice("speed source limit is gone, switching to cpu")
        settingsStore.update { $0.speedSource = replacement }
    }

    private func resumeSampling() {
        if samplingCPU { metricsService.resetCPUBaseline() }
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
        if let replacement = SpeedSourceResolver.replacement(
            for: settingsStore.settings.speedSource, metrics: snapshot.metrics)
        {
            Log.settings.notice("speed source metric is gone, switching to cpu")
            sourceResetPending = true
            settingsStore.update { $0.speedSource = replacement }
        }
        updateSourceName()
        refreshLoad()
        settingsWindow.refresh()
        if menuOpen { statusItemController?.refreshMenuMetrics() }
    }

    private func settingsChanged(_ settings: AppSettings) {
        if !settings.showExternalIP { externalIP.reset() }
        engine.setRange(settings.speedRange)
        #if DEBUG
        if !DemoMode.isEnabled { configureLimits(settings) }
        #else
        configureLimits(settings)
        #endif
        updateLimitInputs()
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
        sourceName = Localized.sourceName(
            settingsStore.settings.speedSource, metrics: custom.metrics, limits: limitAccounts)
    }

    private func updatePolling() {
        let source = settingsStore.settings.speedSource
        let needsCPU = source == .cpu || menuOpen
        if needsCPU && !samplingCPU { metricsService.resetCPUBaseline() }
        samplingCPU = needsCPU
        let interval: Double
        if needsCPU {
            interval = 1
        } else if source == .memory {
            interval = 2
        } else if case .limit = source {
            interval = 5
        } else {
            interval = 0
        }
        engine.setPollInterval(interval)
    }

    private func setPauseReasons(_ reasons: PauseReasons) {
        if reasons.isPaused {
            Log.engine.notice("paused: \(reasons.description, privacy: .public)")
        } else {
            Log.engine.notice("resumed")
        }
        engine.setPaused(reasons.isPaused)
        limits.isPaused = reasons.isPaused
    }

    private func applyRunner() {
        guard !catalog.entries.isEmpty else { return }
        let wanted = settingsStore.settings.runnerID
        let fallback = AppSettings.defaultRunnerID
        let exists = catalog.entries.contains { $0.id == wanted }
        if !exists && wanted != fallback {
            Log.runners.notice("runner \(wanted, privacy: .public) is missing, using \(fallback, privacy: .public)")
            settingsStore.update { $0.runnerID = fallback }
            return
        }
        guard let entry = catalog.ready(id: wanted) ?? catalog.ready(id: fallback),
            entry != loadedEntry
        else { return }
        guard let runner = RunnerImageLoader.load(entry) else { return }
        loadedEntry = entry
        Log.runners.info(
            "showing runner \(entry.id, privacy: .public), \(runner.twoX.run.count) frames, \(runner.twoX.idle.count) idle"
        )
        statusItemController?.setRunner(runner)
        engine.setRunner(
            runFrames: runner.twoX.run.count, idleFrames: runner.twoX.idle.count, speedFactor: runner.speedFactor)
    }

    private func setLimits(_ provider: LimitProvider, shown: Bool) {
        if shown && settings.needsLimitsConsent(provider)
            && !LimitConsentAlert.confirm(provider, program: limitProgram(provider))
        {
            return
        }
        settingsStore.update { $0.setLimits(provider, shown: shown) }
    }
}

extension AppDelegate: StatusItemActions, StatusItemDataSource {
    var settings: AppSettings { settingsStore.settings }
    var runnerCatalog: RunnerCatalog { catalog }
    var customMetrics: MetricsSnapshot { custom }
    var speedSourceWasReset: Bool { sourceResetPending }
    var limitAccounts: [LimitAccount] {
        #if DEBUG
        if DemoMode.isEnabled { return DemoData.limits() }
        #endif
        return limits.accounts
    }
    var launchAtLoginAvailable: Bool {
        #if DEBUG
        if DemoMode.isEnabled { return true }
        #endif
        return LoginItemEligibility.isEligible(bundlePath: Bundle.main.bundleURL.path, homeDirectory: NSHomeDirectory())
    }

    var launchAtLoginEnabled: Bool {
        #if DEBUG
        if DemoMode.isEnabled { return false }
        #endif
        return loginItem.isEnabled
    }

    func panelSnapshot() -> PanelSnapshot {
        #if DEBUG
        if DemoMode.isEnabled { return DemoMode.panelSnapshot() }
        #endif
        if networkProbe == nil { networkProbe = NetworkProbe() }
        let network = networkProbe?.read()
        if processProbe == nil { processProbe = ProcessProbe() }
        let uptime = ProcessInfo.processInfo.systemUptime
        if let download = network?.rate?.download { networkHistory.append(download, at: uptime) }
        return PanelSnapshot(
            cpu: metricsService.cpuBreakdown,
            cpuHistory: metricsService.cpuHistory.points(at: ProcessInfo.processInfo.systemUptime),
            processes: processProbe?.read() ?? [],
            memory: MemoryProbe.read(includePressure: true), storage: StorageProbe.read(),
            battery: batteryMonitor.info.map { BatteryPanel(info: $0, details: BatteryProbe.read()) },
            network: network,
            externalIP: settingsStore.settings.showExternalIP ? externalIP.state : nil,
            networkHistory: networkHistory.points(at: uptime))
    }

    func selectRunner(id: String) { settingsStore.update { $0.runnerID = id } }
    func selectSource(_ source: SpeedSourceKind) { settingsStore.update { $0.speedSource = source } }
    func setShowPercent(_ show: Bool) { settingsStore.update { $0.showPercent = show } }
    func setSpeedRange(_ range: SpeedRange) { settingsStore.update { $0.speedRange = range } }
    func setShowExternalIP(_ show: Bool) { settingsStore.update { $0.showExternalIP = show } }

    func setShowCodexLimits(_ show: Bool) { setLimits(.codex, shown: show) }

    func setShowClaudeLimits(_ show: Bool) { setLimits(.claude, shown: show) }

    func limitProgram(_ provider: LimitProvider) -> String? {
        #if DEBUG
        if DemoMode.isEnabled { return "/opt/homebrew/bin/\(provider.rawValue)" }
        #endif
        switch provider {
        case .codex: return CodexLimitsReader.executable()?.path
        case .claude: return ClaudeUsageReader.executable()?.path
        }
    }

    func addLimitFolder(_ provider: LimitProvider) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.showsHiddenFiles = true
        panel.message =
            switch provider {
            case .codex: String(localized: "Choose another Codex settings folder (CODEX_HOME)")
            case .claude: String(localized: "Choose another Claude Code settings folder (CLAUDE_CONFIG_DIR)")
            }
        NSApp.activate()
        guard panel.runModal() == .OK, let path = panel.url?.path else { return }
        settingsStore.update { settings in
            switch provider {
            case .codex: if !settings.codexHomes.contains(path) { settings.codexHomes.append(path) }
            case .claude: if !settings.claudeHomes.contains(path) { settings.claudeHomes.append(path) }
            }
        }
    }

    func removeLimitFolder(_ path: String) {
        settingsStore.update {
            $0.codexHomes.removeAll { $0 == path }
            $0.claudeHomes.removeAll { $0 == path }
        }
    }

    func openZoomiesFolder() { NSWorkspace.shared.open(paths.root) }

    func showMetricsHelp() {
        NSWorkspace.shared.open(paths.metrics)
        if let url = URL(string: "https://github.com/abylkhaiyrov/Zoomies/blob/main/docs/metrics-format.md") {
            NSWorkspace.shared.open(url)
        }
    }

    func openActivityMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    func reportProblem() {
        if let url = URL(string: "https://github.com/abylkhaiyrov/Zoomies/issues") { NSWorkspace.shared.open(url) }
    }

    func openSettings() { settingsWindow.show() }
    func toggleLaunchAtLogin() { setLaunchAtLogin(!loginItem.isEnabled) }

    func showAbout() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    func quit() { NSApp.terminate(nil) }

    func menuVisibilityChanged(isOpen: Bool) {
        menuOpen = isOpen
        if isOpen {
            sourceResetShown = sourceResetPending
            if settingsStore.settings.showExternalIP { externalIP.refreshIfNeeded() }
            limits.refreshForMenu()
        } else {
            if sourceResetShown {
                sourceResetPending = false
                sourceResetShown = false
            }
            networkProbe = nil
            processProbe = nil
            networkHistory.removeAll()
        }
        updatePolling()
    }
}

extension AppDelegate: SettingsHost {
    var language: AppLanguage { settingsStore.language }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard launchAtLoginAvailable else {
            settingsWindow.refresh()
            return
        }
        do {
            try loginItem.setEnabled(enabled)
        } catch {
            Log.settings.error("login item: \(error.localizedDescription, privacy: .public)")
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
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Relauncher.relaunch()
    }
}
