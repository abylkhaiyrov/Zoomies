import Darwin
import Foundation

public enum ExternalIPParser {

    public static func parse(_ data: Data) -> String? {
        guard data.count <= 64, let text = String(data: data, encoding: .utf8) else { return nil }
        let candidate = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return isAddress(candidate) ? candidate : nil
    }

    public static func isAddress(_ text: String) -> Bool {
        var v4 = in_addr()
        var v6 = in6_addr()
        return inet_pton(AF_INET, text, &v4) == 1 || inet_pton(AF_INET6, text, &v6) == 1
    }
}

public enum ExternalIPPolicy {
    public static let minimumInterval: TimeInterval = 300
    public static let requestTimeout: TimeInterval = 3

    public static func shouldRefresh(lastAttempt: Date?, now: Date) -> Bool {
        guard let lastAttempt else { return true }
        return now.timeIntervalSince(lastAttempt) >= minimumInterval || now < lastAttempt
    }
}

public enum ExternalIPState: Sendable, Equatable {
    case loading
    case address(String)
    case unavailable
}
