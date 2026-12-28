import Foundation
import ZoomiesCore

enum ClaudeUsageReader {
    private static let timeout = 30.0
    private static let extensionRoots = [".vscode", ".cursor", ".antigravity", ".antigravity-ide", ".windsurf"]

    static func executable(fileManager: FileManager = .default) -> URL? {
        let home = fileManager.homeDirectoryForCurrentUser.path
        let installed = [
            home + "/.local/bin/claude", home + "/.claude/local/claude", "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
        ]
        let bundled = extensionRoots.flatMap { root -> [String] in
            let directory = "\(home)/\(root)/extensions"
            let names = (try? fileManager.contentsOfDirectory(atPath: directory)) ?? []
            return names.filter { $0.hasPrefix("anthropic.claude-code-") }
                .map { "\(directory)/\($0)/resources/native-binary/claude" }
        }
        let newestFirst = bundled.sorted {
            version(of: $0).compare(version(of: $1), options: .numeric) == .orderedDescending
        }
        return (installed + newestFirst).first { fileManager.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    static func read(home: String?, directory: URL) -> Result<LimitReading, LimitProblem> {
        guard let executable = executable() else { return .failure(.toolMissing) }
        let process = Process()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = [
            "-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--settings",
            #"{"disableAllHooks":true}"#,
        ]
        process.currentDirectoryURL = directory
        process.environment = environment(home: home)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return .failure(.unavailable)
        }
        let watchdog = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        watchdog.cancel()
        let windows = ClaudeUsageParser.parse(String(decoding: data, as: UTF8.self), now: Date())
        return windows.isEmpty ? .failure(.unavailable) : .success(LimitReading(windows: windows))
    }

    private static func version(of path: String) -> String {
        path.components(separatedBy: "anthropic.claude-code-").last ?? ""
    }

    private static func environment(home: String?) -> [String: String] {
        let current = ProcessInfo.processInfo.environment
        var environment = current.filter { ["HOME", "USER", "LOGNAME", "TMPDIR"].contains($0.key) }
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        environment["LANG"] = "en_US.UTF-8"
        environment["CLAUDE_CONFIG_DIR"] = home
        return environment
    }
}
