import AppKit
import SwiftUI
import ZoomiesCore

@MainActor
protocol SettingsHost: AnyObject {
    var settings: AppSettings { get }
    var runnerCatalog: RunnerCatalog { get }
    var customMetrics: MetricsSnapshot { get }
    var launchAtLoginEnabled: Bool { get }
    var language: AppLanguage { get }
    func selectRunner(id: String)
    func selectSource(_ source: SpeedSourceKind)
    func setShowPercent(_ show: Bool)
    func setSpeedRange(_ range: SpeedRange)
    func setLaunchAtLogin(_ enabled: Bool)
    func setLanguage(_ language: AppLanguage)
}

/// Creates the settings window on demand and releases the window and its SwiftUI content on close.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private unowned let host: any SettingsHost
    private var window: NSWindow?
    private var model: SettingsModel?

    init(host: any SettingsHost) {
        self.host = host
    }

    func show() {
        if let window {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = SettingsModel(host: host)
        let hosting = NSHostingController(rootView: SettingsView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "Zoomies Settings")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        self.model = model
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Called when runners, metrics or settings change behind the window's back.
    func refresh() {
        model?.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window?.delegate = nil
        window = nil
        model = nil
    }
}

@MainActor
@Observable
final class SettingsModel {
    struct Choice: Identifiable, Hashable {
        var id: String
        var title: String
    }

    @ObservationIgnored private unowned let host: any SettingsHost
    private(set) var settings: AppSettings
    private(set) var runners: [Choice] = []
    private(set) var sources: [Choice] = []
    private(set) var launchAtLogin = false
    private(set) var language: AppLanguage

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
        runners = host.runnerCatalog.entries.filter { $0.descriptor != nil }.map {
            Choice(id: $0.id, title: Localized.runnerName($0))
        }
        var options = [
            Choice(id: SpeedSourceKind.cpu.rawValue, title: String(localized: "CPU")),
            Choice(id: SpeedSourceKind.memory.rawValue, title: String(localized: "Memory")),
        ]
        for metric in host.customMetrics.metrics where metric.max != nil {
            options.append(Choice(id: SpeedSourceKind.custom(id: metric.id).rawValue, title: metric.title))
        }
        sources = options
    }

    func selectRunner(_ id: String) { host.selectRunner(id: id); refresh() }

    func selectSource(_ raw: String) {
        if let source = SpeedSourceKind(rawValue: raw) { host.selectSource(source) }
        refresh()
    }

    func setShowPercent(_ show: Bool) { host.setShowPercent(show); refresh() }

    func setSlow(_ value: Double) {
        host.setSpeedRange(SpeedRange(slowInterval: value, fastInterval: settings.speedRange.fastInterval))
        refresh()
    }

    func setFast(_ value: Double) {
        host.setSpeedRange(SpeedRange(slowInterval: settings.speedRange.slowInterval, fastInterval: value))
        refresh()
    }

    func resetRange() {
        host.setSpeedRange(SpeedRange())
        refresh()
    }

    func setLaunchAtLogin(_ enabled: Bool) { host.setLaunchAtLogin(enabled); refresh() }

    func setLanguage(_ language: AppLanguage) { host.setLanguage(language); refresh() }
}

struct SettingsView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Picker("Runner", selection: Binding(get: { model.settings.runnerID }, set: model.selectRunner)) {
                    ForEach(model.runners) { Text($0.title).tag($0.id) }
                }
                Picker(
                    "Speed Source",
                    selection: Binding(get: { model.settings.speedSource.rawValue }, set: model.selectSource)
                ) {
                    ForEach(model.sources) { Text($0.title).tag($0.id) }
                }
                Toggle(
                    "Show Percentage",
                    isOn: Binding(get: { model.settings.showPercent }, set: model.setShowPercent))
            }
            Section("Speed") {
                intervalSlider(
                    "Slowest frame (idle)", value: model.settings.speedRange.slowInterval,
                    range: 0.05...1.0, set: model.setSlow)
                intervalSlider(
                    "Fastest frame (full load)", value: model.settings.speedRange.fastInterval,
                    range: 0.01...0.2, set: model.setFast)
                Button("Reset to Defaults", action: model.resetRange)
            }
            Section {
                Toggle(
                    "Launch at Login",
                    isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                Picker("Language", selection: Binding(get: { model.language }, set: model.setLanguage)) {
                    Text("System").tag(AppLanguage.system)
                    Text(verbatim: "English").tag(AppLanguage.en)
                    Text(verbatim: "Русский").tag(AppLanguage.ru)
                    Text(verbatim: "Español").tag(AppLanguage.es)
                    Text(verbatim: "简体中文").tag(AppLanguage.zhHans)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func intervalSlider(
        _ title: LocalizedStringKey, value: Double, range: ClosedRange<Double>,
        set: @escaping @MainActor @Sendable (Double) -> Void
    ) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: Binding(get: { value }, set: set), in: range)
                    .frame(width: 130)
                Text("\(Int((value * 1000).rounded())) ms")
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
            }
        }
    }
}
