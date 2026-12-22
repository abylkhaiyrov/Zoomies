import Foundation
import Testing

@testable import ZoomiesCore

@Suite struct ExternalIPTests {
    @Test func parsesIPv4WithTrailingNewline() {
        #expect(ExternalIPParser.parse(Data("203.0.113.7\n".utf8)) == "203.0.113.7")
    }

    @Test func parsesIPv6() {
        #expect(ExternalIPParser.parse(Data("2001:db8::1".utf8)) == "2001:db8::1")
    }

    @Test(arguments: ["", "not an ip", "<html>503</html>", "999.1.1.1", "1.2.3", "1.2.3.4.5"])
    func rejectsGarbage(_ text: String) {
        #expect(ExternalIPParser.parse(Data(text.utf8)) == nil)
    }

    @Test func rejectsOversizedBody() {
        #expect(ExternalIPParser.parse(Data(repeating: 0x31, count: 200)) == nil)
    }

    @Test func rejectsInvalidUTF8() {
        #expect(ExternalIPParser.parse(Data([0xFF, 0xFE])) == nil)
    }

    @Test func firstAttemptIsAllowed() {
        #expect(ExternalIPPolicy.shouldRefresh(lastAttempt: nil, now: Date()))
    }

    @Test func attemptsAreSpacedByFiveMinutes() {
        let start = Date(timeIntervalSince1970: 1_000)
        #expect(!ExternalIPPolicy.shouldRefresh(lastAttempt: start, now: start.addingTimeInterval(299)))
        #expect(ExternalIPPolicy.shouldRefresh(lastAttempt: start, now: start.addingTimeInterval(300)))
    }

    @Test func clockGoingBackwardsAllowsRefresh() {
        let start = Date(timeIntervalSince1970: 5_000)
        #expect(ExternalIPPolicy.shouldRefresh(lastAttempt: start, now: start.addingTimeInterval(-10)))
    }

    @Test func settingsDefaultToNoExternalIP() {
        #expect(AppSettings().showExternalIP == false)
        let parsed = AppSettings(
            runnerID: nil, speedSource: nil, showPercent: nil, slowInterval: nil, fastInterval: nil)
        #expect(parsed.showExternalIP == false)
        let enabled = AppSettings(
            runnerID: nil, speedSource: nil, showPercent: nil, slowInterval: nil, fastInterval: nil,
            showExternalIP: true)
        #expect(enabled.showExternalIP)
    }
}
