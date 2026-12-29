import AppKit
import Dispatch
import Foundation
import ZoomiesCore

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
        let scan = RunnerScanner.scan(
            bundled: paths.bundledRunners, user: paths.userRunners, userContainment: paths.root)
        if scan.catalog != last {
            last = scan.catalog
            logRejected(scan.catalog)
            continuation.yield(scan.catalog)
        }

        var watched: Set<String> = [paths.userRunners.path]
        for entry in scan.userEntries.prefix(64) {
            watched.insert(entry.directory.path)
            let files = (try? FileManager.default.contentsOfDirectory(atPath: entry.directory.path)) ?? []
            for file in files.prefix(40) { watched.insert(entry.directory.appending(path: file).path) }
        }
        watcher?.setPaths(watched)
    }

    private func logRejected(_ catalog: RunnerCatalog) {
        for entry in catalog.entries {
            guard case .invalid(let issues) = entry.status else { continue }
            Log.runners.error(
                "runner \(entry.folderName, privacy: .public) rejected: \(issues.first?.code ?? "unknown", privacy: .public)"
            )
        }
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
