import Foundation
import ZoomiesCore

@MainActor
final class LimitsService {
    private static let backgroundInterval = 300.0
    private static let menuMaxAge = 60.0

    var onChange: (@MainActor () -> Void)?
    var isPaused = false

    private(set) var accounts: [LimitAccount] = []
    private var homes: [String: String?] = [:]
    private var lastAttempt: Date?
    private var fetch: Task<Void, Never>?
    private var schedule: Task<Void, Never>?
    private let directory: URL

    init(paths: AppPaths) {
        directory = paths.root
    }

    func configure(codex: [String]?, claude: [String]?) {
        let wanted =
            LimitAccountPlan.entries(.codex, extraHomes: codex)
            + LimitAccountPlan.entries(.claude, extraHomes: claude)
        let next = Dictionary(uniqueKeysWithValues: wanted.map { ($0.account.id, $0.home) })
        guard next != homes else { return }
        accounts = LimitAccountPlan.accounts(for: wanted, previous: accounts, previousHomes: homes)
        homes = next
        fetch?.cancel()
        fetch = nil
        lastAttempt = nil
        schedule?.cancel()
        schedule = nil
        onChange?()
        guard !accounts.isEmpty else { return }
        schedule = Task { [weak self] in
            while !Task.isCancelled {
                if self?.isPaused == false { self?.refresh(maxAge: Self.menuMaxAge) }
                try? await Task.sleep(for: .seconds(Self.backgroundInterval))
            }
        }
    }

    func refreshForMenu() {
        refresh(maxAge: Self.menuMaxAge)
    }

    private func refresh(maxAge: Double) {
        guard fetch == nil, !accounts.isEmpty else { return }
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < maxAge { return }
        lastAttempt = Date()
        let targets = accounts.map { (id: $0.id, provider: $0.provider, home: homes[$0.id] ?? nil) }
        fetch = Task { [weak self, directory] in
            for target in targets {
                let result = await Self.read(target.provider, home: target.home, directory: directory)
                guard !Task.isCancelled else { return }
                self?.apply(result, to: target.id)
            }
            self?.fetch = nil
        }
    }

    private nonisolated static func read(
        _ provider: LimitProvider, home: String?, directory: URL
    ) async -> Result<LimitReading, LimitProblem> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                switch provider {
                case .codex: continuation.resume(returning: CodexLimitsReader.read(home: home))
                case .claude:
                    continuation.resume(returning: ClaudeUsageReader.read(home: home, directory: directory))
                }
            }
        }
    }

    private func apply(_ result: Result<LimitReading, LimitProblem>, to id: String) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        switch result {
        case .success(let reading):
            accounts[index].plan = reading.plan
            accounts[index].windows = reading.windows
            accounts[index].updatedAt = Date()
            accounts[index].problem = nil
        case .failure(let problem):
            accounts[index].problem = problem
            Log.network.info("limits are unavailable for \(id, privacy: .public)")
        }
        onChange?()
    }
}
