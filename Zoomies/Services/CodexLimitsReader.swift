import Foundation
import ZoomiesCore

enum CodexLimitsReader {
    private static let timeout = 20.0
    private static let requestID = 2

    private struct Reply: Decodable {
        var id: Int?
    }

    static func executable(fileManager: FileManager = .default) -> URL? {
        let home = fileManager.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/codex", "/usr/local/bin/codex", home + "/.local/bin/codex",
            home + "/.npm-global/bin/codex", home + "/.bun/bin/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
        ]
        return candidates.first { fileManager.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    static func read(home: String?) -> Result<LimitReading, LimitProblem> {
        guard let executable = executable() else { return .failure(.toolMissing) }
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = ["app-server"]
        process.environment = environment(for: executable, home: home)
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let writer = input.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        do {
            try process.run()
        } catch {
            return .failure(.unavailable)
        }
        let watchdog = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer {
            watchdog.cancel()
            try? writer.close()
            process.terminate()
        }

        func send(_ message: String) -> Bool {
            (try? writer.write(contentsOf: Data((message + "\n").utf8))) != nil
        }

        let initialize =
            #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"zoomies","version":"1"}}}"#
        guard send(initialize) else { return .failure(.unavailable) }
        var buffer = Data()
        while true {
            let chunk = output.fileHandleForReading.availableData
            guard !chunk.isEmpty else { return .failure(.unavailable) }
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<newline])
                buffer.removeSubrange(buffer.startIndex...newline)
                switch (try? JSONDecoder().decode(Reply.self, from: line))?.id {
                case 1:
                    guard send(#"{"method":"initialized"}"#),
                        send(#"{"id":2,"method":"account/rateLimits/read"}"#)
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
    }

    private static func environment(for executable: URL, home: String?) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let search = [executable.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        environment["PATH"] = (search + ["/usr/bin", "/bin"]).joined(separator: ":")
        environment["CODEX_HOME"] = home
        return environment
    }
}
