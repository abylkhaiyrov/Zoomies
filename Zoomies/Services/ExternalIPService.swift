import Foundation
import ZoomiesCore

@MainActor
final class ExternalIPService {
    static let endpoint = URL(string: "https://api.ipify.org")

    private(set) var state: ExternalIPState = .unavailable
    var onChange: (@MainActor () -> Void)?

    private var lastAttempt: Date?
    private var task: Task<Void, Never>?
    private let session: URLSession

    init(session: URLSession = ExternalIPService.makeSession()) {
        self.session = session
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = ExternalIPPolicy.requestTimeout
        configuration.timeoutIntervalForResource = ExternalIPPolicy.requestTimeout
        configuration.waitsForConnectivity = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    func refreshIfNeeded(now: Date = Date()) {
        guard task == nil, ExternalIPPolicy.shouldRefresh(lastAttempt: lastAttempt, now: now) else { return }
        guard let endpoint = Self.endpoint else { return }
        lastAttempt = now
        state = .loading
        onChange?()
        task = Task { [weak self, session] in
            var result = ExternalIPState.unavailable
            do {
                var request = URLRequest(url: endpoint, timeoutInterval: ExternalIPPolicy.requestTimeout)
                request.httpShouldHandleCookies = false
                let (data, response) = try await session.data(for: request)
                if (response as? HTTPURLResponse)?.statusCode == 200, let address = ExternalIPParser.parse(data) {
                    result = .address(address)
                }
            } catch {
                Log.network.info("external IP request failed: \(error.localizedDescription, privacy: .public)")
            }
            guard let self, !Task.isCancelled else { return }
            self.state = result
            self.task = nil
            self.onChange?()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        if state == .loading {
            state = .unavailable
            lastAttempt = nil
        }
    }

    func reset() {
        cancel()
        lastAttempt = nil
        state = .unavailable
    }
}
