import Foundation

public struct RunnerEntry: Sendable, Equatable, Identifiable {
    public enum Origin: Sendable { case bundled, user }
    public enum Status: Sendable, Equatable {
        case ready(RunnerDescriptor)
        case invalid([RunnerIssue])
    }

    public var id: String
    public var folderName: String
    public var origin: Origin
    public var root: URL
    public var directory: URL
    public var status: Status
    public var revision: [FileStamp]

    public var descriptor: RunnerDescriptor? {
        if case .ready(let descriptor) = status { return descriptor }
        return nil
    }

    public func displayName(languages: [String]) -> String {
        descriptor?.name.resolve(languages: languages) ?? folderName
    }
}

public struct RunnerCatalog: Sendable, Equatable {
    public var entries: [RunnerEntry]

    public init(entries: [RunnerEntry] = []) {
        self.entries = entries
    }

    public func ready(id: String) -> RunnerEntry? {
        entries.first { $0.id == id && $0.descriptor != nil }
    }
}

public struct RunnerScan: Sendable {
    public var catalog: RunnerCatalog
    public var userEntries: [RunnerEntry]
}

public enum RunnerScanner {
    public static func scan(bundled: URL?, user: URL, userContainment: URL) -> RunnerScan {
        var found: [RunnerEntry] = []
        if let bundled {
            found += entries(in: bundled, origin: .bundled, containedIn: bundled)
        }
        let userEntries = entries(in: user, origin: .user, containedIn: userContainment)
        found += userEntries

        var ready: [String: RunnerEntry] = [:]
        var invalid: [RunnerEntry] = []
        for entry in found {
            if entry.descriptor != nil { ready[entry.id] = entry } else { invalid.append(entry) }
        }
        let sorted = ready.values.sorted {
            ($0.origin == .user ? 1 : 0, $0.id) < ($1.origin == .user ? 1 : 0, $1.id)
        }
        let catalog = RunnerCatalog(entries: sorted + invalid.sorted { $0.folderName < $1.folderName })
        return RunnerScan(catalog: catalog, userEntries: userEntries)
    }

    private static func entries(in root: URL, origin: RunnerEntry.Origin, containedIn: URL) -> [RunnerEntry] {
        let reader = ContainedFileReader(root: containedIn)
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
            .filter { !$0.hasPrefix(".") }
            .sorted()
        return names.compactMap { name in
            let directory = root.appending(path: name, directoryHint: .isDirectory)
            guard reader.isDirectory(at: directory) else { return nil }
            let folder = read(name: name, directory: directory, reader: reader)
            let id: String
            let status: RunnerEntry.Status
            switch RunnerValidator.validate(folder.input) {
            case .success(let descriptor):
                id = descriptor.id
                status = .ready(descriptor)
            case .failure(let failure):
                id = failure.id
                status = .invalid(failure.issues)
            }
            return RunnerEntry(
                id: id, folderName: name, origin: origin, root: containedIn, directory: directory, status: status,
                revision: folder.revision)
        }
    }

    private static func read(name: String, directory: URL, reader: ContainedFileReader)
        -> (input: RunnerFolderInput, revision: [FileStamp])
    {
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
        var manifest: Data?
        var frames: [RunnerFrameInput] = []
        var revision: [FileStamp] = []
        for file in files {
            let url = directory.appending(path: file, directoryHint: .notDirectory)
            if file == "manifest.json" {
                manifest = reader.readPrefix(at: url, limit: RunnerValidator.manifestSizeLimit + 1) ?? Data()
                if let stamp = reader.stamp(at: url) { revision.append(stamp) }
            } else if file.lowercased().hasSuffix(".png") {
                guard let stamp = reader.stamp(at: url) else { continue }
                let header = reader.readPrefix(at: url, limit: 32) ?? Data()
                frames.append(RunnerFrameInput(name: file, byteSize: stamp.size, header: Array(header)))
                revision.append(stamp)
            }
        }
        return (RunnerFolderInput(folderName: name, manifestData: manifest, frames: frames), revision)
    }
}
