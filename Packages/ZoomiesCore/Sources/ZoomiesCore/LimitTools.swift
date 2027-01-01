import Foundation

extension LimitProvider {
    public var commandArguments: [String] {
        switch self {
        case .codex: CodexLimitsClient.arguments
        case .claude: ClaudeUsageClient.arguments
        }
    }

    public func commandLine(executable: String) -> String {
        ([executable] + commandArguments).map(ShellQuoting.quote).joined(separator: " ")
    }
}

enum ShellQuoting {
    private static let plain = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_@%+=:,./-")

    static func quote(_ word: String) -> String {
        if !word.isEmpty, word.unicodeScalars.allSatisfy(plain.contains) { return word }
        return "'" + word.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}

public enum ToolEnvironment {
    private static let identityKeys = ["HOME", "USER", "LOGNAME", "TMPDIR"]
    private static let proxyKeys = [
        "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy", "no_proxy",
    ]
    private static let systemPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
    private static let language = "en_US.UTF-8"

    public static func codex(current: [String: String], executable: URL, home: String?) -> [String: String] {
        var environment = allowed(identityKeys + proxyKeys, from: current)
        environment["PATH"] = path([executable.deletingLastPathComponent().path] + systemPaths)
        environment["LANG"] = language
        environment["CODEX_HOME"] = home ?? current["CODEX_HOME"]
        return environment
    }

    public static func claude(current: [String: String], home: String?) -> [String: String] {
        var environment = allowed(identityKeys, from: current)
        environment["PATH"] = path(systemPaths)
        environment["LANG"] = language
        environment["CLAUDE_CONFIG_DIR"] = home
        return environment
    }

    private static func allowed(_ keys: [String], from current: [String: String]) -> [String: String] {
        current.filter { keys.contains($0.key) }
    }

    private static func path(_ directories: [String]) -> String {
        directories.joined(separator: ":")
    }
}
