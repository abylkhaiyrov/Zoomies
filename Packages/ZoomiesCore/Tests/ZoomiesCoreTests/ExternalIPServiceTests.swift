import Foundation
import Testing

@testable import ZoomiesCore

private final class StubProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var served = 0
    nonisolated(unsafe) private static var reply = (status: 200, body: "")

    static var requests: Int { lock.withLock { served } }

    static func prepare(status: Int, body: String) {
        lock.withLock {
            served = 0
            reply = (status, body)
        }
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let reply = Self.lock.withLock {
            Self.served += 1
            return Self.reply
        }
        guard let url = request.url,
            let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
private func makeService() -> (ExternalIPService, AsyncStream<ExternalIPState>) {
    let configuration = ExternalIPService.makeSession().configuration
    configuration.protocolClasses = [StubProtocol.self]
    let service = ExternalIPService(session: URLSession(configuration: configuration))
    let (states, continuation) = AsyncStream.makeStream(of: ExternalIPState.self)
    service.onChange = { [weak service] in
        if let state = service?.state, state != .loading { continuation.yield(state) }
    }
    return (service, states)
}

@MainActor
@Suite(.serialized) struct ExternalIPServiceTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test func reopeningDuringARequestDoesNotSendASecondOne() async {
        StubProtocol.prepare(status: 200, body: "203.0.113.7\n")
        let (service, states) = makeService()
        var finished = states.makeAsyncIterator()
        service.refreshIfNeeded(now: start)
        service.refreshIfNeeded(now: start.addingTimeInterval(1))
        #expect(await finished.next() == .address("203.0.113.7"))
        service.refreshIfNeeded(now: start.addingTimeInterval(299))
        #expect(service.state == .address("203.0.113.7"))
        #expect(StubProtocol.requests == 1)
    }

    @Test func anErrorStatusIsReportedAsUnavailable() async {
        StubProtocol.prepare(status: 503, body: "203.0.113.7")
        let (service, states) = makeService()
        var finished = states.makeAsyncIterator()
        service.refreshIfNeeded(now: start)
        #expect(await finished.next() == .unavailable)
    }

    @Test func resetForgetsTheAddressAndAllowsANewRequest() async {
        StubProtocol.prepare(status: 200, body: "203.0.113.7")
        let (service, states) = makeService()
        var finished = states.makeAsyncIterator()
        service.refreshIfNeeded(now: start)
        _ = await finished.next()
        service.reset()
        #expect(service.state == .unavailable)
        service.refreshIfNeeded(now: start.addingTimeInterval(1))
        _ = await finished.next()
        #expect(StubProtocol.requests == 2)
    }
}
