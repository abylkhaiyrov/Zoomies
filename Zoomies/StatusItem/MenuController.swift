import AppKit
import ZoomiesCore

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    private unowned let actions: any StatusItemActions
    private unowned let data: any StatusItemDataSource

    private var cpuView: PanelSectionView?
    private var memoryView: PanelSectionView?
    private var storageView: PanelSectionView?
    private var batteryView: PanelSectionView?
    private var networkView: PanelSectionView?
    private var metricsView: PanelSectionView?
    private var isOpen = false

    init(actions: any StatusItemActions, data: any StatusItemDataSource) {
        self.actions = actions
        self.data = data
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
    }

    func menuWillOpen(_ menu: NSMenu) {
        isOpen = true
        actions.menuVisibilityChanged(isOpen: true)
    }

    func menuDidClose(_ menu: NSMenu) {
        isOpen = false
        cpuView = nil
        memoryView = nil
        storageView = nil
        batteryView = nil
        networkView = nil
        metricsView = nil
        actions.menuVisibilityChanged(isOpen: false)
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isOpen else { return }
                self.menu.removeAllItems()
            }
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let snapshot = data.panelSnapshot()

        cpuView = addSection(PanelContentBuilder.cpu(snapshot), #selector(openActivityMonitor))
        memoryView = addSection(PanelContentBuilder.memory(snapshot), #selector(openActivityMonitor))
        storageView = addSection(PanelContentBuilder.storage(snapshot), #selector(openActivityMonitor))
        batteryView = PanelContentBuilder.battery(snapshot).map { addSection($0, #selector(openActivityMonitor)) }
        networkView = addSection(PanelContentBuilder.network(snapshot), #selector(openActivityMonitor))
        metricsView = addSection(
            PanelContentBuilder.metrics(data.customMetrics, now: Date(), sourceReset: data.speedSourceWasReset),
            #selector(openFolder))
        metricsView?.onButton = { [weak self] in
            self?.menu.cancelTracking()
            self?.actions.showMetricsHelp()
        }
        addMetricErrors()
        menu.addItem(.separator())
        addActions()
    }

    func refresh() {
        guard isOpen else { return }
        let snapshot = data.panelSnapshot()
        cpuView?.update(PanelContentBuilder.cpu(snapshot))
        memoryView?.update(PanelContentBuilder.memory(snapshot))
        storageView?.update(PanelContentBuilder.storage(snapshot))
        if let content = PanelContentBuilder.battery(snapshot) { batteryView?.update(content) }
        networkView?.update(PanelContentBuilder.network(snapshot))
        refreshMetrics()
    }

    func refreshMetrics() {
        guard isOpen else { return }
        metricsView?.update(
            PanelContentBuilder.metrics(data.customMetrics, now: Date(), sourceReset: data.speedSourceWasReset))
    }

    private func addSection(_ content: PanelContent, _ action: Selector) -> PanelSectionView {
        let view = PanelSectionView(content: content, actionable: true)
        let item = NSMenuItem(title: content.title, action: action, keyEquivalent: "")
        item.target = self
        item.view = view
        item.toolTip = content.title
        menu.addItem(item)
        return view
    }

    private func addMetricErrors() {
        let issues = data.customMetrics.issues
        guard !issues.isEmpty else { return }
        let errors = NSMenuItem(title: String(localized: "\(issues.count) errors"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for issue in issues {
            let reason = Localized.reason(for: issue.error)
            let item = NSMenuItem(title: String(localized: "\(issue.file): \(reason)"), action: nil, keyEquivalent: "")
            item.isEnabled = false
            submenu.addItem(item)
        }
        errors.submenu = submenu
        menu.addItem(errors)
    }

    private func addActions() {
        menu.addItem(runnerMenuItem())
        menu.addItem(sourceMenuItem())
        let percent = item(String(localized: "Show Percentage"), #selector(togglePercent))
        percent.state = data.settings.showPercent ? .on : .off
        menu.addItem(percent)
        menu.addItem(item(String(localized: "Settings…"), #selector(openSettings), key: ","))
        menu.addItem(item(String(localized: "Open Zoomies Folder"), #selector(openFolder)))
        menu.addItem(item(String(localized: "Open Activity Monitor"), #selector(openActivityMonitor)))
        let login = item(String(localized: "Launch at Login"), #selector(toggleLogin))
        login.state = data.launchAtLoginEnabled ? .on : .off
        login.isEnabled = data.launchAtLoginAvailable
        menu.addItem(login)
        if !data.launchAtLoginAvailable {
            let hint = NSMenuItem(
                title: String(localized: "Move Zoomies to the Applications folder"), action: nil, keyEquivalent: "")
            hint.isEnabled = false
            hint.indentationLevel = 1
            menu.addItem(hint)
        }
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "About Zoomies"), #selector(about)))
        menu.addItem(item(String(localized: "Report a Problem"), #selector(reportProblem)))
        menu.addItem(item(String(localized: "Quit Zoomies"), #selector(quit), key: "q"))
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
                runnerItem.toolTip = Localized.reason(for: issues)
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
