import Foundation
import Testing

@testable import ZoomiesCore

private let codexReply =
    #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":12,"windowDurationMins":300},"planType":"plus"}}}"#
private let claudeLine = "Current session: 6% used"
private let shell = ["PATH": "/usr/bin:/bin"]

private func elapsed<T>(_ work: () -> T) -> (value: T, seconds: Double) {
    let start = ProcessInfo.processInfo.systemUptime
    let value = work()
    return (value, ProcessInfo.processInfo.systemUptime - start)
}

@Suite struct LimitClientTests {
    @Test func codexHandshakeReturnsTheLimits() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let server = try folder.script(
            "codex",
            """
            [ "$1" = app-server ] || exit 1
            read -r line
            case "$line" in *'"method":"initialize"'*) echo '{"id":1,"result":{}}' ;; *) exit 1 ;; esac
            read -r line
            read -r line
            case "$line" in *account/rateLimits/read*) echo '\(codexReply)' ;; *) exit 1 ;; esac
            """)
        let reading = try CodexLimitsClient.read(executable: server, environment: shell).get()
        #expect(reading.plan == "plus")
        #expect(reading.windows.map(\.minutes) == [300])
    }

    @Test func codexThatExitsWithoutAnswerIsUnavailable() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let server = try folder.script("codex", "exit 1")
        #expect(CodexLimitsClient.read(executable: server, environment: shell) == .failure(.unavailable))
    }

    @Test func missingExecutableIsUnavailable() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let missing = folder.url.appending(path: "nothing")
        #expect(CodexLimitsClient.read(executable: missing, environment: shell) == .failure(.unavailable))
        #expect(
            ClaudeUsageClient.read(executable: missing, environment: shell, directory: folder.url)
                == .failure(.unavailable))
    }

    @Test func codexThatIgnoresTerminationStillTimesOut() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let server = try folder.script("codex", #"trap "" TERM; exec sleep 30"#)
        let run = elapsed { CodexLimitsClient.read(executable: server, environment: shell, timeout: 3) }
        #expect(run.value == .failure(.unavailable))
        #expect(run.seconds < 15)
    }

    @Test func claudeUsageIsParsedFromTheToolOutput() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let tool = try folder.script("claude", #"[ "$2" = /usage ] && echo "\#(claudeLine)""#)
        let reading = try ClaudeUsageClient.read(executable: tool, environment: shell, directory: folder.url).get()
        #expect(reading.windows.map(\.usedPercent) == [6])
    }

    @Test func claudeThatIgnoresTerminationStillTimesOut() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let tool = try folder.script("claude", #"trap "" TERM; echo "\#(claudeLine)"; exec sleep 30"#)
        let run = elapsed {
            ClaudeUsageClient.read(executable: tool, environment: shell, directory: folder.url, timeout: 3)
        }
        #expect(try run.value.get().windows.map(\.usedPercent) == [6])
        #expect(run.seconds < 15)
    }

    @Test func aBackgroundChildHoldingThePipeDoesNotDelayTheResult() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let tool = try folder.script("claude", #"echo "\#(claudeLine)"; sleep 8 &"#)
        let run = elapsed {
            ClaudeUsageClient.read(executable: tool, environment: shell, directory: folder.url, timeout: 20)
        }
        #expect(try run.value.get().windows.map(\.usedPercent) == [6])
        #expect(run.seconds < 6)
    }

    @Test func endlessOutputIsCutOffAtTheLimit() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let tool = try #require(
            ToolProcess(
                executable: try folder.script("noisy", "exec yes"), arguments: [], environment: shell,
                timeout: 20, outputLimit: 4096))
        defer { tool.stop() }
        let run = elapsed { tool.readToEnd() }
        #expect(run.value.count == 4096)
        #expect(run.seconds < 6)
    }
}
