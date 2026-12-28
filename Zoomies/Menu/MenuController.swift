import AppKit
import ZoomiesCore

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    private unowned let actions: any StatusItemActions
    private unowned let data: any StatusItemDataSource

    private var systemItems: [(item: NSMenuItem, content: (PanelSnapshot) -> PanelContent?)] = []
    private var metricsItem: NSMenuItem?
    private var limitsItem: NSMenuItem?
    private let errorsItem = NSMenuItem()
    private let sourceItem = NSMenuItem()
    private var metricIssues: [MetricsIssue] = []
    private var sourceChoices: [SpeedSourceChoice] = []
    private weak var highlightedSection: PanelSectionView?
    private var isOpen = false

    init(actions: any StatusItemActions, data: any StatusItemDataSource) {
        self.actions = actions
        self.data = data
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    #if DEBUG
    func demoOpenSettings() { actions.openSettings() }
    #endif

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
        actions.menuVisibilityChanged(isOpen: true)
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
        systemItems.removeAll()
        highlightedSection = nil
        metricsItem = nil
        limitsItem = nil
        actions.menuVisibilityChanged(isOpen: false)
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isOpen else { return }
                self.menu.removeAllItems()
            }
        }
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        highlightedSection?.setHighlighted(false)
        highlightedSection = item?.view as? PanelSectionView
        highlightedSection?.setHighlighted(true)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let sections: [(PanelSnapshot) -> PanelContent?] = [
            PanelContentBuilder.cpu, PanelContentBuilder.memory, PanelContentBuilder.storage,
            PanelContentBuilder.battery, PanelContentBuilder.network,
        ]
        systemItems = sections.map { content in
            let section = item("", #selector(openActivityMonitor))
            menu.addItem(section)
            return (section, content)
        }
        refreshSystemItems()
        for (section, _) in systemItems.dropFirst() {
            (section.view as? PanelSectionView)?.showsSeparator = true
        }

        let limits = item("", #selector(openSettings))
        menu.addItem(limits)
        limitsItem = limits
        refreshLimits()

        let metrics = item("", #selector(openFolder))
        menu.addItem(metrics)
        let view = updateSection(metrics, content: metricsContent())
        view.showsSeparator = true
        view.onButton = { [weak self] in
            self?.menu.cancelTracking()
            self?.actions.showMetricsHelp()
        }
        metricsItem = metrics
        updateMetricErrors()
        menu.addItem(errorsItem)
        menu.addItem(.separator())
        addActions()
    }

    func refresh() {
        guard isOpen else { return }
        refreshSystemItems()
        refreshLimits()
        if let metricsItem {
            updateSection(metricsItem, content: metricsContent())
        }
    }

    private func refreshSystemItems() {
        let snapshot = data.panelSnapshot()
        for (item, build) in systemItems {
            guard let content = build(snapshot) else {
                item.isHidden = true
                continue
            }
            updateSection(item, content: content)
            item.isHidden = false
        }
    }

    private func refreshLimits() {
        guard let limitsItem else { return }
        guard let content = PanelContentBuilder.limits(data.limitAccounts, now: Date()) else {
            limitsItem.isHidden = true
            return
        }
        updateSection(limitsItem, content: content).showsSeparator = true
        limitsItem.isHidden = false
    }

    func refreshAllLimits() {
        guard isOpen else { return }
        refreshLimits()
        updateSourceMenu(speedChoices())
    }

    private func speedChoices() -> [SpeedSourceChoice] {
        Localized.speedSources(metrics: data.customMetrics.metrics, limits: data.limitAccounts)
    }

    private func metricsContent() -> PanelContent {
        PanelContentBuilder.metrics(data.customMetrics, now: Date(), sourceReset: data.speedSourceWasReset)
    }

    func refreshMetrics() {
        guard isOpen, let metricsItem else { return }
        updateSection(metricsItem, content: metricsContent())
        if metricIssues != data.customMetrics.issues {
            updateMetricErrors()
        }
        let choices = speedChoices()
        if choices != sourceChoices {
            updateSourceMenu(choices)
        }
    }

    @discardableResult
    private func updateSection(_ item: NSMenuItem, content: PanelContent) -> PanelSectionView {
        let view: PanelSectionView
        if let existing = item.view as? PanelSectionView {
            view = existing
            let previousHeight = view.frame.height
            view.update(content)
            if previousHeight != view.frame.height {
                item.view = nil
                item.view = view
            }
        } else {
            view = PanelSectionView(content: content)
            item.view = view
        }
        let summary = view.accessibilityLabel() ?? content.title
        if item.title != summary { item.title = summary }
        return view
    }

    private func updateMetricErrors() {
        metricIssues = data.customMetrics.issues
        errorsItem.isHidden = metricIssues.isEmpty
        guard !metricIssues.isEmpty else {
            errorsItem.submenu = nil
            return
        }
        errorsItem.title = String(localized: "\(metricIssues.count) errors")
        let submenu = NSMenu()
        for issue in metricIssues {
            let reason = Localized.reason(for: issue.error)
            let item = NSMenuItem(title: String(localized: "\(issue.file): \(reason)"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            submenu.addItem(item)
        }
        errorsItem.submenu = submenu
    }

    private func addActions() {
        menu.addItem(runnerMenuItem())
        updateSourceMenu(speedChoices())
        menu.addItem(sourceItem)
        let percent = item(String(localized: "Show Percentage"), #selector(togglePercent))
        percent.state = data.settings.showPercent ? .on : .off
        menu.addItem(percent)
        menu.addItem(
            item(
                String(localized: "Open Activity Monitor"), #selector(openActivityMonitor), symbol: "waveform.path.ecg")
        )
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Settings…"), #selector(openSettings), key: ",", symbol: "gearshape"))
        menu.addItem(moreMenuItem())
        menu.addItem(item(String(localized: "Quit Zoomies"), #selector(quit), key: "q", symbol: "power"))
    }

    private func moreMenuItem() -> NSMenuItem {
        let parent = NSMenuItem(title: String(localized: "More"), action: nil, keyEquivalent: "")
        parent.image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: nil)
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        submenu.addItem(item(String(localized: "Open Zoomies Folder"), #selector(openFolder), symbol: "folder"))
        let login = item(String(localized: "Launch at Login"), #selector(toggleLogin))
        login.state = data.launchAtLoginEnabled ? .on : .off
        login.isEnabled = data.launchAtLoginAvailable
        submenu.addItem(login)
        if !data.launchAtLoginAvailable {
            let hint = NSMenuItem(
                title: String(localized: "Move Zoomies to the Applications folder"), action: nil, keyEquivalent: "")
            hint.isEnabled = false
            hint.indentationLevel = 1
            submenu.addItem(hint)
        }
        submenu.addItem(.separator())
        submenu.addItem(item(String(localized: "About Zoomies"), #selector(about), symbol: "info.circle"))
        submenu.addItem(item(String(localized: "Report a Problem"), #selector(reportProblem), symbol: "bubble.left"))
        parent.submenu = submenu
        return parent
    }

    private func runnerMenuItem() -> NSMenuItem {
        let parent = NSMenuItem(title: String(localized: "Runner"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for entry in data.runnerCatalog.entries {
            let name = Localized.runnerName(entry)
            let runnerItem = NSMenuItem(title: name, action: #selector(selectRunner(_:)), keyEquivalent: "")
            runnerItem.target = self
            runnerItem.representedObject = entry.id
            if entry.origin == .bundled {
                runnerItem.image = RunnerImageLoader.preview(for: entry)
            }
            if case .invalid(let issues) = entry.status {
                runnerItem.action = nil
                runnerItem.isEnabled = false
                runnerItem.toolTip = Localized.reason(for: issues)
            } else if entry.id == data.settings.runnerID {
                runnerItem.state = .on
                parent.image = runnerItem.image ?? RunnerImageLoader.preview(for: entry)
                parent.title = selectionTitle(parent.title, name: name)
            }
            submenu.addItem(runnerItem)
        }
        parent.submenu = submenu
        return parent
    }

    private func updateSourceMenu(_ choices: [SpeedSourceChoice]) {
        sourceChoices = choices
        let title = String(localized: "Speed Source")
        let submenu = NSMenu()
        let current = data.settings.speedSource
        sourceItem.title = title
        sourceItem.image = NSImage(systemSymbolName: "speedometer", accessibilityDescription: nil)
        for choice in choices {
            if choice.source == current {
                sourceItem.title = selectionTitle(title, name: choice.title)
            }
            let option = item(choice.title, #selector(selectSource(_:)))
            option.representedObject = choice.id
            option.state = choice.source == current ? .on : .off
            submenu.addItem(option)
        }
        sourceItem.submenu = submenu
    }

    private func selectionTitle(_ title: String, name: String) -> String {
        let shortName = name.count > 24 ? String(name.prefix(23)) + "…" : name
        return String(localized: "\(title): \(shortName)")
    }

    private func item(_ title: String, _ action: Selector, key: String = "", symbol: String? = nil) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if let symbol {
            menuItem.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        menuItem.target = self
        return menuItem
    }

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
    @objc private func openActivityMonitor() { actions.openActivityMonitor() }
    @objc private func openSettings() { actions.openSettings() }
    @objc private func toggleLogin() { actions.toggleLaunchAtLogin() }
    @objc private func about() { actions.showAbout() }
    @objc private func reportProblem() { actions.reportProblem() }
    @objc private func quit() { actions.quit() }
}
