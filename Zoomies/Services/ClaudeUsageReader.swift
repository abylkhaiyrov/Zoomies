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
        let environment = ToolEnvironment.claude(current: ProcessInfo.processInfo.environment, home: home)
        return ClaudeUsageClient.read(executable: executable, environment: environment, directory: directory)
    }

    private static func version(of path: String) -> String {
        path.components(separatedBy: "anthropic.claude-code-").last ?? ""
    }
}
