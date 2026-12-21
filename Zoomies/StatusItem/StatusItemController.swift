import AppKit
import ZoomiesCore

@MainActor
protocol StatusItemActions: AnyObject {
    func selectRunner(id: String)
    func selectSource(_ source: SpeedSourceKind)
    func setShowPercent(_ show: Bool)
    func openZoomiesFolder()
    func openSettings()
    func toggleLaunchAtLogin()
    func showAbout()
    func quit()
    func menuVisibilityChanged(isOpen: Bool)
}

@MainActor
protocol StatusItemDataSource: AnyObject {
    var settings: AppSettings { get }
    var runnerCatalog: RunnerCatalog { get }
    var customMetrics: MetricsSnapshot { get }
    var lastCPULoad: Double? { get }
    var launchAtLoginEnabled: Bool { get }
    var battery: BatteryInfo? { get }
    func systemSnapshot() -> SystemMetricsSnapshot
}

/// Owns the `NSStatusItem`: shows frames, the percent text, and builds the menu on demand.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate, FrameSink {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private unowned let actions: any StatusItemActions
    private unowned let data: any StatusItemDataSource

    private let content = StatusContentView(frame: .zero)
    private var showPercent = true
    private var lastPercent: Int?
    private var lastSourceName = ""
    private var cpuItem: NSMenuItem?
    private var menuIsOpen = false
    private var appearanceObservation: NSKeyValueObservation?

    init(actions: any StatusItemActions, data: any StatusItemDataSource) {
        self.actions = actions
        self.data = data
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        statusItem.autosaveName = "Zoomies"
        menu.delegate = self
        statusItem.menu = menu
        if let button = statusItem.button {
            content.frame = button.bounds
            content.autoresizingMask = [.width, .height]
            button.addSubview(content)
            button.setAccessibilityLabel("Zoomies")
            // The icon colour follows the menu bar's appearance, which belongs to the button's window and
            // can differ from the system theme (for example a dark menu bar over a dark wallpaper in
            // light mode). KVO delivers every change, including when the menu is opened.
            appearanceObservation = button.observe(\.effectiveAppearance, options: [.initial, .new]) {
                [weak self] button, _ in
                MainActor.assumeIsolated { self?.content.applyAppearance(button.effectiveAppearance) }
            }
        }
    }

    // MARK: Display

    func setRunner(_ runner: LoadedRunner) {
        content.setRunner(frames: runner.frames, width: runner.width, isTemplate: runner.isTemplate)
        applyLength()
    }

    func setShowPercent(_ show: Bool) {
        guard show != showPercent else { return }
        showPercent = show
        lastPercent = nil
        content.setShowsText(show)
        applyLength()
    }

    /// Fixed width: icon plus the widest text, so neighbouring items never shift.
    private func applyLength() {
        statusItem.length = content.contentWidth
    }

    /// Per-frame update: swap the pre-decoded image, nothing else.
    func showFrame(_ index: Int) {
        content.showFrame(index)
    }

    /// Updates the text and the VoiceOver label. Only touches the button when the shown value changes.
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

    /// Live CPU value while the menu is open.
    func updateMenuCPU(_ load: Double) {
        guard menuIsOpen, let cpuItem else { return }
        cpuItem.title = Self.cpuTitle(load)
    }

    // MARK: Menu

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        actions.menuVisibilityChanged(isOpen: true)
    }

    func menuDidClose(_ menu: NSMenu) {
        menuIsOpen = false
        cpuItem = nil
        actions.menuVisibilityChanged(isOpen: false)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        addSystemSection(to: menu)
        menu.addItem(.separator())
        addCustomMetricsSection(to: menu)
        menu.addItem(.separator())
        menu.addItem(runnerMenuItem())
        menu.addItem(sourceMenuItem())
        let percent = item(String(localized: "Show Percentage"), #selector(togglePercent))
        percent.state = data.settings.showPercent ? .on : .off
        menu.addItem(percent)
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Open Zoomies Folder"), #selector(openFolder)))
        menu.addItem(item(String(localized: "Settings…"), #selector(openSettings), key: ","))
        let login = item(String(localized: "Launch at Login"), #selector(toggleLogin))
        login.state = data.launchAtLoginEnabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "About Zoomies"), #selector(about)))
        menu.addItem(item(String(localized: "Quit Zoomies"), #selector(quit), key: "q"))
    }

    private static func cpuTitle(_ load: Double?) -> String {
        guard let load else { return String(localized: "CPU –") }
        let text = FrameTiming.clampUnit(load).formatted(.percent.precision(.fractionLength(0)))
        return String(localized: "CPU \(text)")
    }

    private func addSystemSection(to menu: NSMenu) {
        let cpu = disabled(Self.cpuTitle(data.lastCPULoad))
        cpuItem = cpu
        menu.addItem(cpu)

        let system = data.systemSnapshot()
        if system.memoryTotal > 0 {
            let used = Int64(clamping: system.memoryUsed).formatted(.byteCount(style: .memory))
            let total = Int64(clamping: system.memoryTotal).formatted(.byteCount(style: .memory))
            menu.addItem(disabled(String(localized: "Memory \(used) of \(total)")))
        }
        if let free = system.diskFree {
            let text = free.formatted(.byteCount(style: .file))
            menu.addItem(disabled(String(localized: "Disk \(text) free")))
        }
        // Hidden entirely on Macs without a battery.
        if let battery = data.battery {
            let text = (Double(battery.percent) / 100).formatted(.percent.precision(.fractionLength(0)))
            let title: String
            switch battery.state {
            case .charging: title = String(localized: "Battery \(text) (charging)")
            case .charged: title = String(localized: "Battery \(text) (charged)")
            case .onBattery: title = String(localized: "Battery \(text) (on battery)")
            case .pluggedIn: title = String(localized: "Battery \(text) (plugged in)")
            }
            menu.addItem(disabled(title))
        }
    }

    private func addCustomMetricsSection(to menu: NSMenu) {
        menu.addItem(.sectionHeader(title: String(localized: "My Metrics")))
        let snapshot = data.customMetrics
        let now = Date()
        for metric in snapshot.metrics {
            menu.addItem(metricItem(metric, now: now))
        }
        if snapshot.metrics.isEmpty && snapshot.issues.isEmpty {
            menu.addItem(disabled(String(localized: "No custom metrics")))
        }
        if !snapshot.issues.isEmpty {
            let errors = NSMenuItem(
                title: String(localized: "\(snapshot.issues.count) errors"), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for issue in snapshot.issues {
                let reason = Localized.reason(for: issue.error)
                submenu.addItem(disabled(String(localized: "\(issue.file): \(reason)")))
            }
            errors.submenu = submenu
            menu.addItem(errors)
        }
    }

    private func metricItem(_ metric: CustomMetric, now: Date) -> NSMenuItem {
        let value = metric.displayValue()
        let stale = metric.isStale(at: now)
        let text =
            stale
            ? String(localized: "\(metric.title) — \(value) (stale)")
            : String(localized: "\(metric.title) — \(value)")
        let color: NSColor
        if stale {
            color = .secondaryLabelColor
        } else {
            switch metric.level {
            case .normal: color = .systemGreen
            case .warning: color = .systemOrange
            case .critical: color = .systemRed
            }
        }
        let title = NSMutableAttributedString(
            string: "● ", attributes: [.foregroundColor: color, .font: NSFont.menuFont(ofSize: 0)])
        title.append(
            NSAttributedString(
                string: text,
                attributes: [
                    .foregroundColor: stale ? NSColor.secondaryLabelColor : NSColor.labelColor,
                    .font: NSFont.menuFont(ofSize: 0),
                ]))
        let menuItem = disabled(text)
        menuItem.attributedTitle = title
        return menuItem
    }

    private func runnerMenuItem() -> NSMenuItem {
        let parent = NSMenuItem(title: String(localized: "Runner"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for entry in data.runnerCatalog.entries {
            let name = Localized.runnerName(entry)
            let runnerItem = NSMenuItem(title: name, action: #selector(selectRunner(_:)), keyEquivalent: "")
            runnerItem.target = self
            runnerItem.representedObject = entry.id
            if case .invalid(let issues) = entry.status {
                runnerItem.action = nil
                runnerItem.isEnabled = false
                runnerItem.toolTip = issues.map(Localized.reason(for:)).joined(separator: "\n")
            } else if entry.id == data.settings.runnerID {
                runnerItem.state = .on
            }
            submenu.addItem(runnerItem)
        }
        parent.submenu = submenu
        return parent
    }

    private func sourceMenuItem() -> NSMenuItem {
        let parent = NSMenuItem(title: String(localized: "Speed Source"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        let current = data.settings.speedSource
        var options: [(SpeedSourceKind, String)] = [
            (.cpu, String(localized: "CPU")), (.memory, String(localized: "Memory")),
        ]
        for metric in data.customMetrics.metrics where metric.max != nil {
            options.append((.custom(id: metric.id), metric.title))
        }
        for (source, title) in options {
            let sourceItem = NSMenuItem(title: title, action: #selector(selectSource(_:)), keyEquivalent: "")
            sourceItem.target = self
            sourceItem.representedObject = source.rawValue
            sourceItem.state = source == current ? .on : .off
            submenu.addItem(sourceItem)
        }
        parent.submenu = submenu
        return parent
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = self
        return menuItem
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        menuItem.isEnabled = false
        return menuItem
    }

    // MARK: Actions

    @objc private func selectRunner(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { actions.selectRunner(id: id) }
    }

    @objc private func selectSource(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let source = SpeedSourceKind(rawValue: raw) {
            actions.selectSource(source)
        }
    }

    @objc private func togglePercent() { actions.setShowPercent(!data.settings.showPercent) }
    @objc private func openFolder() { actions.openZoomiesFolder() }
    @objc private func openSettings() { actions.openSettings() }
    @objc private func toggleLogin() { actions.toggleLaunchAtLogin() }
    @objc private func about() { actions.showAbout() }
    @objc private func quit() { actions.quit() }
}
