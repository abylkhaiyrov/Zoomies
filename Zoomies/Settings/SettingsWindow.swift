import AppKit
import SwiftUI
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
}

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
    private(set) var launchAvailable = true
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
        launchAvailable = host.launchAtLoginAvailable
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

    var runnerID: String {
        get { settings.runnerID }
        set { host.selectRunner(id: newValue); refresh() }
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
        set { host.setShowPercent(newValue); refresh() }
    }

    var showExternalIP: Bool {
        get { settings.showExternalIP }
        set { host.setShowExternalIP(newValue); refresh() }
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
        set { host.setLaunchAtLogin(newValue); refresh() }
    }

    var languageChoice: AppLanguage {
        get { language }
        set { host.setLanguage(newValue); refresh() }
    }

    func resetRange() {
        host.setSpeedRange(SpeedRange())
        refresh()
    }
}

struct SettingsView: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Picker("Runner", selection: $model.runnerID) {
                    ForEach(model.runners) { Text($0.title).tag($0.id) }
                }
                Picker("Speed Source", selection: $model.sourceID) {
                    ForEach(model.sources) { Text($0.title).tag($0.id) }
                }
                Toggle("Show Percentage", isOn: $model.showPercent)
            }
            Section("Speed") {
                intervalSlider("Slowest frame (idle)", value: $model.slowInterval, range: 0.05...1.0)
                intervalSlider("Fastest frame (full load)", value: $model.fastInterval, range: 0.01...0.2)
                Button("Reset to Defaults") { model.resetRange() }
            }
            Section {
                Toggle("Show External IP", isOn: $model.showExternalIP)
            } footer: {
                Text(
                    "Asks one web service for your address while the panel is open, at most every 5 minutes. Off by default."
                )
            }
            Section {
                Toggle("Launch at Login", isOn: $model.launchesAtLogin)
                    .disabled(!model.launchAvailable)
                if !model.launchAvailable {
                    Text("Move Zoomies to the Applications folder")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Picker("Language", selection: $model.languageChoice) {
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

    private func intervalSlider(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>)
        -> some View
    {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range)
                    .frame(width: 130)
                Text("\(Int((value.wrappedValue * 1000).rounded())) ms")
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
            }
        }
    }
}
