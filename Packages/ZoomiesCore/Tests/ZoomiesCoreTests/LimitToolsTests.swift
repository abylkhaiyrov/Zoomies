import Foundation
import Testing

@testable import ZoomiesCore

private let proxies = [
    "HTTP_PROXY": "http://proxy:1", "HTTPS_PROXY": "http://proxy:2", "ALL_PROXY": "socks5://proxy:3",
    "NO_PROXY": "localhost", "http_proxy": "http://proxy:4", "https_proxy": "http://proxy:5",
    "all_proxy": "socks5://proxy:6", "no_proxy": "127.0.0.1",
]
private let secrets = [
    "OPENAI_API_KEY": "secret", "ANTHROPIC_API_KEY": "secret", "AWS_SECRET_ACCESS_KEY": "secret",
    "GITHUB_TOKEN": "secret", "SSH_AUTH_SOCK": "/tmp/agent", "DYLD_INSERT_LIBRARIES": "/tmp/x.dylib",
]
private let identity = ["HOME": "/Users/me", "USER": "me", "LOGNAME": "me", "TMPDIR": "/tmp/me/"]
private let parent = identity.merging(proxies) { first, _ in first }
    .merging(secrets) { first, _ in first }
    .merging(["PATH": "/somewhere", "CODEX_HOME": "/Users/me/.codex-env", "LANG": "ru_RU.UTF-8"]) { first, _ in first }

private let codexTool = URL(fileURLWithPath: "/Users/me/.bun/bin/codex")

@Suite struct ToolEnvironmentTests {
    @Test func codexGetsOnlyTheAllowedVariables() {
        let environment = ToolEnvironment.codex(current: parent, executable: codexTool, home: nil)
        var expected = identity.merging(proxies) { first, _ in first }
        expected["PATH"] = "/Users/me/.bun/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        expected["LANG"] = "en_US.UTF-8"
        expected["CODEX_HOME"] = "/Users/me/.codex-env"
        #expect(environment == expected)
    }

    @Test func theChosenCodexFolderReplacesTheInheritedOne() {
        let environment = ToolEnvironment.codex(current: parent, executable: codexTool, home: "/Users/me/.codex-work")
        #expect(environment["CODEX_HOME"] == "/Users/me/.codex-work")
    }

    @Test func codexHomeIsAbsentWhenNothingSetsIt() {
        let environment = ToolEnvironment.codex(current: identity, executable: codexTool, home: nil)
        #expect(environment["CODEX_HOME"] == nil)
    }

    @Test func claudeGetsNeitherSecretsNorProxies() {
        let environment = ToolEnvironment.claude(current: parent, home: "/Users/me/.claude-work")
        var expected = identity
        expected["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        expected["LANG"] = "en_US.UTF-8"
        expected["CLAUDE_CONFIG_DIR"] = "/Users/me/.claude-work"
        #expect(environment == expected)
        #expect(ToolEnvironment.claude(current: parent, home: nil)["CLAUDE_CONFIG_DIR"] == nil)
    }

    @Test func theChildProcessSeesOnlyTheAllowedVariables() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let dump = folder.url.appending(path: "environment.txt")
        let tool = try folder.script("codex", "/usr/bin/env > '\(dump.path)'")
        let environment = ToolEnvironment.codex(current: parent, executable: tool, home: nil)
        _ = CodexLimitsClient.read(executable: tool, environment: environment)
        let seen = try String(contentsOf: dump, encoding: .utf8)
        #expect(seen.contains("HTTPS_PROXY=http://proxy:2"))
        #expect(seen.contains("CODEX_HOME=/Users/me/.codex-env"))
        #expect(!seen.contains("secret"))
        #expect(!seen.contains("SSH_AUTH_SOCK"))
    }
}

@Suite struct LimitCommandTests {
    @Test func codexCommandLine() {
        #expect(
            LimitProvider.codex.commandLine(executable: "/opt/homebrew/bin/codex")
                == "/opt/homebrew/bin/codex app-server")
    }

    @Test func claudeCommandLineQuotesTheSettingsArgument() {
        #expect(
            LimitProvider.claude.commandLine(executable: "/usr/local/bin/claude")
                == #"/usr/local/bin/claude -p /usage --no-session-persistence --strict-mcp-config --settings "#
                + #"'{"disableAllHooks":true}'"#)
    }

    @Test func pathsWithSpacesAndQuotesStayOneWord() {
        #expect(
            LimitProvider.codex.commandLine(executable: "/Users/me/My Apps/it's/codex")
                == #"'/Users/me/My Apps/it'\''s/codex' app-server"#)
        #expect(ShellQuoting.quote("") == "''")
    }
}

@Suite struct LimitConsentTests {
    @Test func limitsStartOffAndUnconfirmed() {
        let settings = AppSettings()
        #expect(!settings.showCodexLimits)
        #expect(!settings.showClaudeLimits)
        #expect(settings.needsLimitsConsent(.codex))
        #expect(settings.needsLimitsConsent(.claude))
    }

    @Test(arguments: LimitProvider.allCases)
    func turningOnRecordsTheConsentOnlyForThatProvider(provider: LimitProvider) {
        var settings = AppSettings()
        settings.setLimits(provider, shown: true)
        #expect(!settings.needsLimitsConsent(provider))
        #expect(
            LimitProvider.allCases.filter(settings.needsLimitsConsent)
                == LimitProvider.allCases.filter { $0 != provider })
        settings.setLimits(provider, shown: false)
        #expect(!settings.showCodexLimits)
        #expect(!settings.showClaudeLimits)
        #expect(!settings.needsLimitsConsent(provider))
    }

    @Test func turningOffNeverCountsAsConsent() {
        var settings = AppSettings()
        settings.setLimits(.codex, shown: false)
        #expect(settings.needsLimitsConsent(.codex))
    }

    @Test func storedConsentIsRestored() {
        let settings = AppSettings(
            runnerID: nil, speedSource: nil, showPercent: nil, slowInterval: nil, fastInterval: nil,
            claudeLimitsConfirmed: true)
        #expect(settings.needsLimitsConsent(.codex))
        #expect(!settings.needsLimitsConsent(.claude))
    }
}
