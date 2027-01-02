import SwiftUI
import ZoomiesCore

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
            codexSection
            claudeSection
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

    private var codexSection: some View {
        Section {
            Toggle("Show Codex Limits", isOn: $model.showCodexLimits)
            programRow(model.codexProgram)
            if model.showCodexLimits {
                folderRows(model.settings.codexHomes)
                Button("Add Codex Folder…") { model.addLimitFolder(.codex) }
            }
        } header: {
            Text("Codex Limits")
        } footer: {
            Text("Reads limits through the Codex app on this Mac, which contacts OpenAI. Off by default.")
        }
    }

    private var claudeSection: some View {
        Section {
            Toggle("Show Claude Limits", isOn: $model.showClaudeLimits)
            programRow(model.claudeProgram)
            if model.showClaudeLimits {
                folderRows(model.settings.claudeHomes)
                Button("Add Claude Folder…") { model.addLimitFolder(.claude) }
            }
        } header: {
            Text("Claude Code Limits")
        } footer: {
            Text("Reads limits through Claude Code on this Mac, which contacts Anthropic. Off by default.")
        }
    }

    private func programRow(_ path: String?) -> some View {
        LabeledContent("Program") {
            if let path {
                Text(verbatim: path)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(path)
            } else {
                Text("Not found")
            }
        }
    }

    private func folderRows(_ paths: [String]) -> some View {
        ForEach(paths, id: \.self) { path in
            LabeledContent {
                Button("Remove") { model.removeLimitFolder(path) }
            } label: {
                Text(verbatim: (path as NSString).abbreviatingWithTildeInPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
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
