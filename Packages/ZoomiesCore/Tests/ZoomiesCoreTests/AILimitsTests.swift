import Foundation
import Testing

@testable import ZoomiesCore

@Suite struct AILimitsTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func codexReplyGivesBothWindows() throws {
        let line = """
            {"id":2,"result":{"rateLimits":{"primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1000600},
            "secondary":{"usedPercent":40,"windowDurationMins":10080,"resetsAt":1600000},"planType":"plus"}}}
            """
        let reading = try #require(CodexLimitsParser.parse(line: Data(line.utf8), requestID: 2))
        #expect(reading.plan == "plus")
        #expect(reading.windows.map(\.minutes) == [300, 10_080])
        #expect(reading.windows[0].usedPercent == 12)
    }

    @Test func codexIgnoresOtherRepliesAndErrors() {
        let other = Data(#"{"id":1,"result":{}}"#.utf8)
        let failure = Data(#"{"id":2,"error":{"message":"not signed in"}}"#.utf8)
        #expect(CodexLimitsParser.parse(line: other, requestID: 2) == nil)
        #expect(CodexLimitsParser.parse(line: failure, requestID: 2) == nil)
    }

    private func date(_ text: String) throws -> Date {
        try #require(MetricsFileParser.parseDate(text))
    }

    @Test func claudeUsageTextGivesBothWindows() throws {
        let text = """
            You are currently using your subscription to power your Claude Code usage

            Current session: 6% used · 41m of 5h · resets Dec 28 at 7:30pm (Asia/Almaty)
            Current week (all models): 9% used · day 6 of 7 · resets Dec 29 at 11pm (Asia/Almaty)
            """
        let windows = ClaudeUsageParser.parse(text, now: try date("2026-12-28T15:00:00+05:00"))
        #expect(windows.map(\.minutes) == [300, 10_080])
        #expect(windows.map(\.usedPercent) == [6, 9])
        #expect(windows[0].resetsAt == (try date("2026-12-28T19:30:00+05:00")))
        #expect(windows[1].resetsAt == (try date("2026-12-29T23:00:00+05:00")))
    }

    @Test func claudeResetRollsOverToNextDayAndYear() throws {
        let now = try date("2026-12-31T23:00:00+05:00")
        let text = """
            Current session: 50% used · resets 1am (Asia/Almaty)
            Current week (all models): 2.5% used · resets Jan 3 at 11pm (Asia/Almaty)
            """
        let windows = ClaudeUsageParser.parse(text, now: now)
        #expect(windows[0].resetsAt == (try date("2027-01-01T01:00:00+05:00")))
        #expect(windows[1].resetsAt == (try date("2027-01-03T23:00:00+05:00")))
    }

    @Test func claudeUnknownTextGivesNothing() {
        #expect(ClaudeUsageParser.parse("Please run /login", now: now).isEmpty)
        #expect(ClaudeUsageParser.parse("Current session: 0% used", now: now).first?.resetsAt == nil)
    }

    @Test func loadIsTheTightestWindowThatHasNotReset() {
        let account = LimitAccount(
            id: "codex", provider: .codex, name: "Codex",
            windows: [
                LimitWindow(minutes: 300, usedPercent: 90, resetsAt: now.addingTimeInterval(-1)),
                LimitWindow(minutes: 10_080, usedPercent: 30, resetsAt: now.addingTimeInterval(60)),
            ])
        #expect(account.load(at: now) == 0.3)
    }

    @Test func oldReadingIsStale() {
        var account = LimitAccount(id: "claude-main", provider: .claude, name: "main", updatedAt: now)
        #expect(!account.isStale(at: now.addingTimeInterval(60)))
        account.updatedAt = now.addingTimeInterval(-LimitAccount.staleAfter - 1)
        #expect(account.isStale(at: now))
    }

    @Test func accountNamesBecomeSafeSlugs() {
        #expect(LimitAccountName.slug("Work Account!") == "work-account")
        #expect(LimitAccountName.slug("../etc") == "etc")
        #expect(LimitAccountName.slug("Личный") == "")
    }

    @Test func limitSpeedSourceRoundTripsAndResolves() {
        let source = SpeedSourceKind.limit(id: "codex")
        #expect(SpeedSourceKind(rawValue: source.rawValue) == source)
        #expect(SpeedSource.load(for: source, inputs: SpeedInputs(limits: ["codex": 0.4])) == 0.4)
        #expect(SpeedSourceResolver.replacement(for: source, limitIDs: ["codex"]) == nil)
        #expect(SpeedSourceResolver.replacement(for: source, limitIDs: []) == .cpu)
        #expect(SpeedSourceResolver.replacement(for: source, metrics: []) == nil)
    }
}
