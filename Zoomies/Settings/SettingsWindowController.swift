import AppKit
import SwiftUI
import ZoomiesCore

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

struct SettingsView: View {
    @Bindable var model: SettingsModel
    @State private var previewLoad: Double?

    var body: some View {
        Form {
            Section("Runner") {
                RunnerPicker(model: model, previewLoad: previewLoad)
                Picker("Speed Source", selection: $model.sourceID) {
                    ForEach(model.sources) { Text($0.title).tag($0.id) }
                }
                Toggle("Show Percentage", isOn: $model.showPercent)
            }
            speedSection
            generalSection
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .frame(maxHeight: 640)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var speedSection: some View {
        Section {
            intervalSlider(
                "Slowest frame (idle)", value: $model.slowInterval, range: 0.05...1.0, load: TempoCurve.idleExitLoad)
            intervalSlider("Fastest frame (full load)", value: $model.fastInterval, range: 0.01...0.2, load: 1)
        } header: {
            HStack {
                Text("Speed")
                Spacer()
                Button("Reset to Defaults", action: model.resetRange)
                    .controlSize(.small)
                    .disabled(model.settings.speedRange == SpeedRange())
            }
        }
    }

    private var generalSection: some View {
        Section {
            Picker("Language", selection: $model.languageChoice) {
                Text("System").tag(AppLanguage.system)
                Text(verbatim: "English").tag(AppLanguage.en)
                Text(verbatim: "Русский").tag(AppLanguage.ru)
                Text(verbatim: "Español").tag(AppLanguage.es)
                Text(verbatim: "简体中文").tag(AppLanguage.zhHans)
            }
            Toggle(isOn: $model.launchesAtLogin) {
                Text("Launch at Login")
                if !model.launchAvailable {
                    Text("Move Zoomies to the Applications folder")
                }
            }
            .disabled(!model.launchAvailable)
            Toggle("Show External IP", isOn: $model.showExternalIP)
        } header: {
            Text("General")
        } footer: {
            Text(
                "Asks one web service for your address while the panel is open, at most every 5 minutes. Off by default."
            )
        }
    }

    private func intervalSlider(
        _ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>, load: Double
    ) -> some View {
        let milliseconds = Text("\(Int((value.wrappedValue * 1000).rounded())) ms")
        return LabeledContent(title) {
            HStack(spacing: 8) {
                Slider(value: value, in: range) { editing in
                    previewLoad = editing ? load : nil
                }
                .frame(width: 158)
                .accessibilityLabel(Text(title))
                .accessibilityValue(milliseconds)
                milliseconds
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .frame(width: 66, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
    }
}
