import Foundation

public struct LimitAccountPlan: Sendable, Equatable {
    public var account: LimitAccount
    public var home: String?

    public static func entries(_ provider: LimitProvider, extraHomes: [String]?) -> [LimitAccountPlan] {
        guard let extraHomes else { return [] }
        let base = provider.rawValue
        let title = base.capitalized
        var result = [LimitAccountPlan(account: LimitAccount(id: base, provider: provider, name: title), home: nil)]
        for path in extraHomes {
            let folder = URL(fileURLWithPath: path).lastPathComponent
            let slug = LimitAccountName.slug(folder)
            var id = base + "-" + (slug.isEmpty ? "account" : slug)
            var suffix = 2
            while result.contains(where: { $0.account.id == id }) {
                id = "\(base)-\(slug.prefix(16))-\(suffix)"
                suffix += 1
            }
            let name = "\(title) \(folder.trimmingPrefix("."))"
            result.append(
                LimitAccountPlan(account: LimitAccount(id: id, provider: provider, name: name), home: path))
        }
        return result
    }

    public static func accounts(
        for plan: [LimitAccountPlan], previous: [LimitAccount], previousHomes: [String: String?]
    ) -> [LimitAccount] {
        plan.map { entry in
            guard previousHomes[entry.account.id] == .some(entry.home) else { return entry.account }
            return previous.first { $0.id == entry.account.id } ?? entry.account
        }
    }
}
