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
        return CodexLimitsClient.read(executable: executable, environment: environment(for: executable, home: home))
    }

    private static func environment(for executable: URL, home: String?) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let search = [executable.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        environment["PATH"] = (search + ["/usr/bin", "/bin"]).joined(separator: ":")
        environment["CODEX_HOME"] = home
        return environment
    }
}
