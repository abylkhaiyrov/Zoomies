import AppKit
import Dispatch
import Foundation
import ZoomiesCore

struct RunnerEntry: Sendable, Equatable, Identifiable {
    enum Origin: Sendable { case bundled, user }
    enum Status: Sendable, Equatable {
        case ready(RunnerDescriptor)
        case invalid([RunnerIssue])
    }

    var id: String
    var folderName: String
    var origin: Origin
    var root: URL
    var directory: URL
    var status: Status

    var descriptor: RunnerDescriptor? {
        if case .ready(let descriptor) = status { return descriptor }
        return nil
    }

    func displayName(languages: [String]) -> String {
        descriptor?.name.resolve(languages: languages) ?? folderName
    }
}

struct RunnerCatalog: Sendable, Equatable {
    var entries: [RunnerEntry] = []

    func ready(id: String) -> RunnerEntry? {
        entries.first { $0.id == id && $0.descriptor != nil }
    }
}

protocol RunnerProviding: AnyObject, Sendable {
    var catalogs: AsyncStream<RunnerCatalog> { get }
    func start()
}

final class RunnerStore: RunnerProviding, @unchecked Sendable {
    let catalogs: AsyncStream<RunnerCatalog>
    private let continuation: AsyncStream<RunnerCatalog>.Continuation
    private let paths: AppPaths
    private let queue = DispatchQueue(label: "com.abylkhaiyrov.zoomies.runners", qos: .utility)
    private var watcher: FileWatcher?
    private var last: RunnerCatalog?

    init(paths: AppPaths) {
        (catalogs, continuation) = AsyncStream.makeStream(
            of: RunnerCatalog.self, bufferingPolicy: .bufferingNewest(1))
        self.paths = paths
        watcher = FileWatcher(queue: queue) { [weak self] in self?.rescan() }
    }

    func start() {
        queue.async { [self] in rescan() }
    }

    private func rescan() {
        var found: [RunnerEntry] = []
        if let bundled = paths.bundledRunners {
            found += Self.scan(root: bundled, origin: .bundled)
        }
        let user = Self.scan(root: paths.userRunners, origin: .user, containedIn: paths.root)
        found += user

        var ready: [String: RunnerEntry] = [:]
        var invalid: [RunnerEntry] = []
        for entry in found {
            if entry.descriptor != nil { ready[entry.id] = entry } else { invalid.append(entry) }
        }
        let sorted = ready.values.sorted {
            ($0.origin == .user ? 1 : 0, $0.id) < ($1.origin == .user ? 1 : 0, $1.id)
        }
        let catalog = RunnerCatalog(entries: sorted + invalid.sorted { $0.folderName < $1.folderName })
        if catalog != last {
            last = catalog
            continuation.yield(catalog)
        }

        var watched: Set<String> = [paths.userRunners.path]
        for entry in user.prefix(64) {
            watched.insert(entry.directory.path)
            let files = (try? FileManager.default.contentsOfDirectory(atPath: entry.directory.path)) ?? []
            for file in files.prefix(40) { watched.insert(entry.directory.appending(path: file).path) }
        }
        watcher?.setPaths(watched)
    }

    private static func scan(root: URL, origin: RunnerEntry.Origin, containedIn: URL? = nil)
        -> [RunnerEntry]
    {
        let reader = ContainedFileReader(root: containedIn ?? root)
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
            .filter { !$0.hasPrefix(".") }
            .sorted()
        var entries: [RunnerEntry] = []
        for name in names {
            let directory = root.appending(path: name, directoryHint: .isDirectory)
            guard reader.isDirectory(at: directory) else { continue }
            let input = folderInput(name: name, directory: directory, reader: reader)
            let entry: RunnerEntry
            switch RunnerValidator.validate(input) {
            case .success(let descriptor):
                entry = RunnerEntry(
                    id: descriptor.id, folderName: name, origin: origin, root: containedIn ?? root,
                    directory: directory, status: .ready(descriptor))
            case .failure(let failure):
                Log.runners.error(
                    "runner \(name, privacy: .public) rejected: \(failure.primary?.code ?? "unknown", privacy: .public)"
                )
                entry = RunnerEntry(
                    id: failure.id, folderName: name, origin: origin, root: containedIn ?? root,
                    directory: directory, status: .invalid(failure.issues))
            }
            entries.append(entry)
        }
        return entries
    }

    private static func folderInput(name: String, directory: URL, reader: ContainedFileReader)
        -> RunnerFolderInput
    {
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
        var manifest: Data?
        var frames: [RunnerFrameInput] = []
        for file in files {
            let url = directory.appending(path: file, directoryHint: .notDirectory)
            if file == "manifest.json" {

                manifest =
                    reader.readPrefix(at: url, limit: RunnerValidator.manifestSizeLimit + 1) ?? Data()
            } else if file.lowercased().hasSuffix(".png") {
                guard let size = reader.regularFileSize(at: url) else { continue }
                let header = reader.readPrefix(at: url, limit: 32) ?? Data()
                frames.append(RunnerFrameInput(name: file, byteSize: size, header: Array(header)))
            }
        }
        return RunnerFolderInput(folderName: name, manifestData: manifest, frames: frames)
    }
}

struct RunnerImages {
    var run: [CGImage]
    var idle: [CGImage]
}

struct LoadedRunner {
    var isTemplate: Bool
    var width: CGFloat
    var speedFactor: Double
    var twoX: RunnerImages
    var oneX: RunnerImages?
}

enum RunnerImageLoader {
    @MainActor
    static func preview(for entry: RunnerEntry) -> NSImage? {
        guard let descriptor = entry.descriptor, !descriptor.frameFiles.isEmpty else { return nil }
        let stridePose = descriptor.frameFiles[descriptor.frameFiles.count / 4]
        guard let frame = decode(stridePose, in: entry, width: descriptor.frameWidth, height: descriptor.frameHeight)
        else { return nil }
        let size = NSSize(width: CGFloat(frame.width) / 2, height: CGFloat(frame.height) / 2)
        let image = NSImage(cgImage: frame, size: size)
        image.isTemplate = descriptor.template
        return image
    }

    private static func decode(_ file: String, in entry: RunnerEntry, width: Int, height: Int) -> CGImage? {
        let reader = ContainedFileReader(root: entry.root)
        let url = entry.directory.appending(path: file, directoryHint: .notDirectory)
        guard
            let data = reader.readPrefix(at: url, limit: RunnerLimits.maxFileBytes + 1),
            data.count <= RunnerLimits.maxFileBytes,
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
            image.width == width, image.height == height
        else {
            Log.runners.error("cannot decode \(file, privacy: .public) of \(entry.id, privacy: .public)")
            return nil
        }
        return image
    }

    private static func decode(_ files: [String], in entry: RunnerEntry, width: Int, height: Int) -> [CGImage]? {
        var images: [CGImage] = []
        for file in files {
            guard let image = decode(file, in: entry, width: width, height: height) else { return nil }
            images.append(image)
        }
        return images
    }

    static func runFrames(for entry: RunnerEntry) -> [CGImage]? {
        guard let descriptor = entry.descriptor else { return nil }
        return decode(descriptor.frameFiles, in: entry, width: descriptor.frameWidth, height: descriptor.frameHeight)
    }

    @MainActor
    static func load(_ entry: RunnerEntry) -> LoadedRunner? {
        guard let descriptor = entry.descriptor else { return nil }
        let width = descriptor.frameWidth
        let width1x = (width + 1) / 2
        guard let run = runFrames(for: entry),
            let idle = decode(descriptor.idleFiles, in: entry, width: width, height: descriptor.frameHeight)
        else { return nil }
        var oneX: RunnerImages?
        if !descriptor.frameFiles1x.isEmpty,
            let run1x = decode(descriptor.frameFiles1x, in: entry, width: width1x, height: RunnerLimits.frameHeight1x),
            let idle1x = decode(descriptor.idleFiles1x, in: entry, width: width1x, height: RunnerLimits.frameHeight1x)
        {
            oneX = RunnerImages(run: run1x, idle: idle1x)
        }
        return LoadedRunner(
            isTemplate: descriptor.template, width: CGFloat(width1x), speedFactor: descriptor.speedFactor,
            twoX: RunnerImages(run: run, idle: idle), oneX: oneX)
    }
}
