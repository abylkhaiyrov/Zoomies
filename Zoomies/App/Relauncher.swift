import AppKit
import ZoomiesCore

@MainActor
enum Relauncher {
    static func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: RelaunchCommand.executable)
        process.arguments = RelaunchCommand.arguments(
            pid: ProcessInfo.processInfo.processIdentifier, bundlePath: Bundle.main.bundleURL.path)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            Log.settings.error("relaunch failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
