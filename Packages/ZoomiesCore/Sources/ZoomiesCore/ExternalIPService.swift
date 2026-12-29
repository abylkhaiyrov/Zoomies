import Foundation

@MainActor
public final class ExternalIPService {
    public nonisolated static let endpoint = URL(string: "https://api.ipify.org")

    public private(set) var state: ExternalIPState = .unavailable
    public var onChange: (@MainActor () -> Void)?
    public var onFailure: (@MainActor (String) -> Void)?

    private var lastAttempt: Date?
    private var task: Task<Void, Never>?
    private let session: URLSession

    public init(session: URLSession = ExternalIPService.makeSession()) {
        self.session = session
    }

    public nonisolated static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = ExternalIPPolicy.requestTimeout
        configuration.timeoutIntervalForResource = ExternalIPPolicy.requestTimeout
        configuration.waitsForConnectivity = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    public func refreshIfNeeded(now: Date = Date()) {
        guard task == nil, ExternalIPPolicy.shouldRefresh(lastAttempt: lastAttempt, now: now) else { return }
        guard let endpoint = Self.endpoint else { return }
        lastAttempt = now
        state = .loading
        onChange?()
        task = Task { [weak self, session] in
            var result = ExternalIPState.unavailable
            var failure: String?
            do {
                var request = URLRequest(url: endpoint, timeoutInterval: ExternalIPPolicy.requestTimeout)
                request.httpShouldHandleCookies = false
                let (data, response) = try await session.data(for: request)
                if (response as? HTTPURLResponse)?.statusCode == 200, let address = ExternalIPParser.parse(data) {
                    result = .address(address)
                }
            } catch {
                failure = error.localizedDescription
            }
            guard let self, !Task.isCancelled else { return }
            if let failure { self.onFailure?(failure) }
            self.state = result
            self.task = nil
            self.onChange?()
        }
    }

    public func reset() {
        task?.cancel()
        task = nil
        lastAttempt = nil
        state = .unavailable
    }
}
