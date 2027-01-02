import Foundation
import ZoomiesCore

enum CodexLimitsReader {
    static func executable(fileManager: FileManager = .default) -> URL? {
        let home = fileManager.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/codex", "/usr/local/bin/codex", home + "/.local/bin/codex",
            home + "/.npm-global/bin/codex", home + "/.bun/bin/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
        ]
        return candidates.first { fileManager.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    static func read(home: String?) -> Result<LimitReading, LimitProblem> {
        guard let executable = executable() else { return .failure(.toolMissing) }
        let environment = ToolEnvironment.codex(
            current: ProcessInfo.processInfo.environment, executable: executable, home: home)
        return CodexLimitsClient.read(executable: executable, environment: environment)
    }
}
