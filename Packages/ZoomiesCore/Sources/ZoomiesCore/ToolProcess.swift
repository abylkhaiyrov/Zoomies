import Darwin
import Foundation

final class ToolProcess {
    private static let pollSlice = 0.1
    private static let terminationGrace = 1.0
    private static let chunkSize = 16 * 1024

    private let process = Process()
    private let input: Pipe?
    private let output = Pipe()
    private let deadline: TimeInterval
    private var remainingBytes: Int

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init?(
        executable: URL, arguments: [String], environment: [String: String], directory: URL? = nil,
        acceptsInput: Bool = false, timeout: TimeInterval, outputLimit: Int
    ) {
        input = acceptsInput ? Pipe() : nil
        deadline = Self.now + timeout
        remainingBytes = outputLimit
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        if let directory { process.currentDirectoryURL = directory }
        if let input {
            _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            process.standardInput = input
        } else {
            process.standardInput = FileHandle.nullDevice
        }
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
    }

    func send(_ line: String) -> Bool {
        guard let input else { return false }
        return (try? input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))) != nil
    }

    func readChunk() -> Data? {
        let descriptor = output.fileHandleForReading.fileDescriptor
        while remainingBytes > 0 {
            let wait = min(deadline - Self.now, Self.pollSlice)
            guard wait > 0 else { return nil }
            var request = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&request, 1, Int32((wait * 1000).rounded(.up)))
            if ready == 0 {
                if process.isRunning { continue }
                return nil
            }
            if ready < 0 {
                if errno == EINTR { continue }
                return nil
            }
            var buffer = [UInt8](repeating: 0, count: min(remainingBytes, Self.chunkSize))
            let count = Darwin.read(descriptor, &buffer, buffer.count)
            guard count > 0 else { return nil }
            remainingBytes -= count
            return Data(buffer[0..<count])
        }
        return nil
    }

    func readToEnd() -> Data {
        var data = Data()
        while let chunk = readChunk() { data.append(chunk) }
        return data
    }

    func stop() {
        try? input?.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
        let grace = Self.now + Self.terminationGrace
        while process.isRunning && Self.now < grace { Thread.sleep(forTimeInterval: 0.01) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
    }
}
