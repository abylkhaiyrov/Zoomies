import Foundation

public struct FileStamp: Sendable, Equatable {
    public var name: String
    public var size: Int
    public var modified: Date?

    public init(name: String, size: Int, modified: Date?) {
        self.name = name
        self.size = size
        self.modified = modified
    }
}

public struct ContainedFileReader: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    private var resolvedRoot: String { root.resolvingSymlinksInPath().standardizedFileURL.path }

    public func stamp(at url: URL) -> FileStamp? {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        guard PathContainment.isContained(path: resolved.path, in: resolvedRoot) else { return nil }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let values = try? resolved.resourceValues(forKeys: keys), values.isRegularFile == true,
            let size = values.fileSize
        else { return nil }
        return FileStamp(name: url.lastPathComponent, size: size, modified: values.contentModificationDate)
    }

    public func regularFileSize(at url: URL) -> Int? {
        stamp(at: url)?.size
    }

    public func isDirectory(at url: URL) -> Bool {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        guard PathContainment.isContained(path: resolved.path, in: resolvedRoot) else { return false }
        return (try? resolved.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    public func readPrefix(at url: URL, limit: Int) -> Data? {
        guard regularFileSize(at: url) != nil else { return nil }
        guard let handle = try? FileHandle(forReadingFrom: url.resolvingSymlinksInPath()) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: limit)
    }
}
