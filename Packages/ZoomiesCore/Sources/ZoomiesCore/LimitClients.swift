import Foundation

public enum CodexLimitsClient {
    public static let defaultTimeout = 20.0
    static let outputLimit = 1024 * 1024
    static let arguments = ["app-server"]
    private static let requestID = 2

    private struct Reply: Decodable {
        var id: Int?
    }

    public static func read(
        executable: URL, environment: [String: String], timeout: TimeInterval = defaultTimeout
    ) -> Result<LimitReading, LimitProblem> {
        guard
            let tool = ToolProcess(
                executable: executable, arguments: Self.arguments, environment: environment, acceptsInput: true,
                timeout: timeout, outputLimit: outputLimit)
        else { return .failure(.unavailable) }
        defer { tool.stop() }

        let initialize = #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"zoomies","version":"1"}}}"#
        guard tool.send(initialize) else { return .failure(.unavailable) }
        var buffer = Data()
        while let chunk = tool.readChunk() {
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<newline])
                buffer.removeSubrange(buffer.startIndex...newline)
                switch (try? JSONDecoder().decode(Reply.self, from: line))?.id {
                case 1:
                    guard tool.send(#"{"method":"initialized"}"#),
                        tool.send(#"{"id":2,"method":"account/rateLimits/read"}"#)
                    else { return .failure(.unavailable) }
                case requestID:
                    guard let reading = CodexLimitsParser.parse(line: line, requestID: requestID) else {
                        return .failure(.unavailable)
                    }
                    return .success(reading)
                default:
                    break
                }
            }
        }
        return .failure(.unavailable)
    }
}

public enum ClaudeUsageClient {
    public static let defaultTimeout = 30.0
    static let outputLimit = 64 * 1024
    static let arguments = [
        "-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--settings",
        #"{"disableAllHooks":true}"#,
    ]

    public static func read(
        executable: URL, environment: [String: String], directory: URL, timeout: TimeInterval = defaultTimeout
    ) -> Result<LimitReading, LimitProblem> {
        guard
            let tool = ToolProcess(
                executable: executable, arguments: arguments, environment: environment, directory: directory,
                timeout: timeout, outputLimit: outputLimit)
        else { return .failure(.unavailable) }
        defer { tool.stop() }
        let windows = ClaudeUsageParser.parse(String(decoding: tool.readToEnd(), as: UTF8.self), now: Date())
        return windows.isEmpty ? .failure(.unavailable) : .success(LimitReading(windows: windows))
    }
}
