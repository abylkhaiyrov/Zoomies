import Foundation
import ZoomiesCore

enum ClaudeUsageReader {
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
        return ClaudeUsageClient.read(
            executable: executable, environment: environment(home: home), directory: directory)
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
