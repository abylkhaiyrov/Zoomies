import Foundation
import Testing

@testable import ZoomiesCore

@Suite struct LimitAccountPlanTests {
    @Test func disabledProviderHasNoAccounts() {
        #expect(LimitAccountPlan.entries(.codex, extraHomes: nil).isEmpty)
    }

    @Test func defaultAccountComesFirstAndFoldersGetUniqueIDs() {
        let plan = LimitAccountPlan.entries(
            .codex, extraHomes: ["/a/.codex-work", "/b/.codex-work", "/c/Личный", "/d/Личный"])
        #expect(
            plan.map(\.account.id) == [
                "codex", "codex-codex-work", "codex-codex-work-2", "codex-account", "codex--2",
            ])
        #expect(plan.map(\.account.name).prefix(2) == ["Codex", "Codex codex-work"])
        #expect(plan.allSatisfy { MetricValidation.isValidID($0.account.id) })
        #expect(plan.first?.home == nil)
    }

    @Test func aReadingIsKeptOnlyWhileTheFolderIsTheSame() {
        let old = LimitAccountPlan.entries(.claude, extraHomes: ["/a/.claude-work", "/b/.claude-work"])
        let homes = Dictionary(uniqueKeysWithValues: old.map { ($0.account.id, $0.home) })
        let read = old.map { entry in
            var account = entry.account
            account.windows = [LimitWindow(minutes: 300, usedPercent: 50)]
            return account
        }

        let next = LimitAccountPlan.entries(.claude, extraHomes: ["/b/.claude-work"])
        let accounts = LimitAccountPlan.accounts(for: next, previous: read, previousHomes: homes)
        #expect(accounts.map(\.id) == ["claude", "claude-claude-work"])
        #expect(accounts.map(\.windows.count) == [1, 0])
    }
}
