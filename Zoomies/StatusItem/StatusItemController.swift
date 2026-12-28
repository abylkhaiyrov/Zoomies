import AppKit
import ZoomiesCore

@MainActor
protocol StatusItemActions: AnyObject {
    func selectRunner(id: String)
    func selectSource(_ source: SpeedSourceKind)
    func setShowPercent(_ show: Bool)
    func openZoomiesFolder()
    func showMetricsHelp()
    func openActivityMonitor()
    func openSettings()
    func toggleLaunchAtLogin()
    func showAbout()
    func reportProblem()
    func quit()
    func menuVisibilityChanged(isOpen: Bool)
}

@MainActor
protocol StatusItemDataSource: AnyObject {
    var settings: AppSettings { get }
    var runnerCatalog: RunnerCatalog { get }
    var customMetrics: MetricsSnapshot { get }
    var limitAccounts: [LimitAccount] { get }
    var launchAtLoginEnabled: Bool { get }
    var launchAtLoginAvailable: Bool { get }
    var speedSourceWasReset: Bool { get }
    func panelSnapshot() -> PanelSnapshot
}

@MainActor
final class StatusItemController: FrameSink {
    private let statusItem: NSStatusItem
    private let menuController: MenuController
    private let content = StatusContentView(frame: .zero)
    private var showPercent = true
    private var lastPercent: Int?
    private var lastSourceName = ""
    private var appearanceObservation: NSKeyValueObservation?

    init(actions: any StatusItemActions, data: any StatusItemDataSource) {
        menuController = MenuController(actions: actions, data: data)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "Zoomies"
        statusItem.menu = menuController.menu
        if let button = statusItem.button {
            content.frame = button.bounds
            content.autoresizingMask = [.width, .height]
            button.addSubview(content)
            button.setAccessibilityLabel("Zoomies")

            appearanceObservation = button.observe(\.effectiveAppearance, options: [.initial, .new]) {
                [weak self] button, _ in
                MainActor.assumeIsolated { self?.content.applyAppearance(button.effectiveAppearance) }
            }
        }
    }

    func setRunner(_ runner: LoadedRunner) {
        content.setRunner(runner)
        applyLength()
    }

    func setShowPercent(_ show: Bool) {
        guard show != showPercent else { return }
        showPercent = show
        lastPercent = nil
        content.setShowsText(show)
        applyLength()
    }

    private func applyLength() {
        statusItem.length = content.contentWidth
    }

    func showFrame(_ frame: RunnerFrame) {
        content.showFrame(frame)
    }

    func setLoad(_ load: Double?, sourceName: String) {
        let percent = load.map { Int((FrameTiming.clampUnit($0) * 100).rounded()) }
        guard percent != lastPercent || sourceName != lastSourceName else { return }
        lastPercent = percent
        lastSourceName = sourceName
        guard let button = statusItem.button else { return }
        if showPercent { content.setPercent(percent) }
        if let percent {
            button.setAccessibilityLabel(String(localized: "Zoomies, \(sourceName) \(percent)%"))
        } else {
            button.setAccessibilityLabel("Zoomies")
        }
    }

    func refreshMenu() {
        menuController.refresh()
    }

    func refreshMenuLimits() {
        menuController.refreshAllLimits()
    }

    func refreshMenuMetrics() {
        menuController.refreshMetrics()
    }

    #if DEBUG
    var demoButton: NSStatusBarButton? { statusItem.button }
    var demoMenu: NSMenu { menuController.menu }
    func demoOpenSettings() { menuController.demoOpenSettings() }
    #endif
}
