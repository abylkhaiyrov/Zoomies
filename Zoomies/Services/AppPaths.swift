import Foundation
import ZoomiesCore

struct AppPaths: Sendable {
    let root: URL
    let userRunners: URL
    let metrics: URL
    let bundledRunners: URL?

    init(fileManager: FileManager = .default, bundle: Bundle = .main) {
        let support =
            fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appending(
                path: "Library/Application Support", directoryHint: .isDirectory)
        self.init(root: support.appending(path: "Zoomies", directoryHint: .isDirectory), bundle: bundle)
    }

    init(root: URL, bundle: Bundle = .main) {
        self.root = root
        userRunners = root.appending(path: "Runners", directoryHint: .isDirectory)
        metrics = root.appending(path: "Metrics", directoryHint: .isDirectory)
        bundledRunners = bundle.resourceURL?.appending(path: "Runners", directoryHint: .isDirectory)
    }

    func createUserDirectories(fileManager: FileManager = .default) {
        for directory in [userRunners, metrics] {
            do {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                Log.settings.error(
                    "cannot create \(directory.path, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }
}

struct ContainedFileReader: Sendable {
    let root: URL

    private var resolvedRoot: String { root.resolvingSymlinksInPath().standardizedFileURL.path }

    func regularFileSize(at url: URL) -> Int? {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        guard PathContainment.isContained(path: resolved.path, in: resolvedRoot) else { return nil }
        guard let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
            values.isRegularFile == true
        else { return nil }
        return values.fileSize
    }

    func isDirectory(at url: URL) -> Bool {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        guard PathContainment.isContained(path: resolved.path, in: resolvedRoot) else { return false }
        return (try? resolved.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    func readPrefix(at url: URL, limit: Int) -> Data? {
        guard regularFileSize(at: url) != nil else { return nil }
        guard let handle = try? FileHandle(forReadingFrom: url.resolvingSymlinksInPath()) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: limit)
    }
}
