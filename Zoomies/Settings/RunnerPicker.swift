import SwiftUI
import ZoomiesCore

struct RunnerPicker: View {
    @Bindable var model: SettingsModel
    let previewLoad: Double?

    var body: some View {
        if model.runners.isEmpty {
            Text("Cannot load this runner")
                .foregroundStyle(.secondary)
        } else if model.runners.count > 3 {
            HStack {
                if let entry = model.runners.first(where: { $0.id == model.runnerID }) {
                    RunnerThumbnail(entry: entry, model: model, selected: true, previewLoad: previewLoad)
                        .id(entry.id)
                }
                Spacer()
                Picker("Runner", selection: $model.runnerID) {
                    ForEach(model.runners) { Text(Localized.runnerName($0)).tag($0.id) }
                }
                .labelsHidden()
            }
        } else {
            HStack(spacing: 8) {
                ForEach(model.runners) { entry in
                    let selected = entry.id == model.runnerID
                    let name = Localized.runnerName(entry)
                    Button {
                        model.runnerID = entry.id
                    } label: {
                        VStack(spacing: 5) {
                            RunnerThumbnail(entry: entry, model: model, selected: selected, previewLoad: previewLoad)
                            Text(name)
                                .fontWeight(selected ? .semibold : .regular)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(RunnerButtonStyle(selected: selected))
                    .accessibilityLabel(name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help(name)
                }
            }
        }
    }
}

private struct RunnerButtonStyle: ButtonStyle {
    let selected: Bool
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .background(Color.primary.opacity(hovered ? 0.05 : 0), in: shape)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: shape)
            .background(Color.primary.opacity(configuration.isPressed ? 0.08 : 0), in: shape)
            .overlay {
                if selected {
                    shape.strokeBorder(Color.accentColor, lineWidth: 1.5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            .onHover { hovered = $0 }
    }
}

private struct RunnerThumbnail: View {
    private struct Preview: Equatable {
        let entry: RunnerEntry
        let load: Double?
    }

    let entry: RunnerEntry
    let model: SettingsModel
    let selected: Bool
    let previewLoad: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var still: NSImage?
    @State private var frame: CGImage?
    @State private var frames: [CGImage] = []

    private var preview: Preview? {
        guard selected && !reduceMotion else { return nil }
        return Preview(entry: entry, load: previewLoad)
    }

    var body: some View {
        Group {
            if let frame {
                Image(decorative: frame, scale: 1)
                    .renderingMode(entry.descriptor?.template == true ? .template : .original)
                    .interpolation(.none)
            } else if let still {
                Image(nsImage: still)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 36)
        .accessibilityHidden(true)
        .onChange(of: entry, initial: true) {
            still = RunnerImageLoader.preview(for: entry)
            frames = []
        }
        .task(id: preview) {
            frame = nil
            guard let preview else {
                frames = []
                return
            }
            if frames.isEmpty {
                frames = RunnerImageLoader.runFrames(for: entry) ?? []
            } else if preview.load == nil {
                return
            }
            await playPreview(frames: frames, load: preview.load)
        }
    }

    private func playPreview(frames: [CGImage], load: Double?) async {
        guard let descriptor = entry.descriptor, !frames.isEmpty else { return }
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let start = ProcessInfo.processInfo.systemUptime
        var previous = start
        var playback = RunnerPlayback(mode: .running)
        while !Task.isCancelled {
            let now = ProcessInfo.processInfo.systemUptime
            if load == nil, now - start >= 1.5 {
                frame = nil
                return
            }
            playback.advance(
                by: now - previous, load: load ?? 0.5, range: model.settings.speedRange,
                speedFactor: descriptor.speedFactor, hasIdleFrames: false)
            previous = now
            frame = frames[playback.runFrame(count: frames.count)]
            let interval = playback.interval(frameCount: frames.count, lowPowerMode: lowPower)
            do {
                try await Task.sleep(for: .seconds(interval))
            } catch {
                return
            }
        }
    }
}
