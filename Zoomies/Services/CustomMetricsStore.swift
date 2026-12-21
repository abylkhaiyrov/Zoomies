import Dispatch
import Foundation
import ZoomiesCore

protocol CustomMetricsProviding: AnyObject, Sendable {
    var snapshots: AsyncStream<MetricsSnapshot> { get }
    func start()
}

/// Reads `~/Library/Application Support/Zoomies/Metrics/*.json` and re-reads only changed files.
///
/// File system events (no timer) trigger a rescan after a 250 ms debounce. A file that fails to parse
/// keeps its previous values and reports an error. All state is confined to `queue`.
final class CustomMetricsStore: CustomMetricsProviding, @unchecked Sendable {
    let snapshots: AsyncStream<MetricsSnapshot>
    private let continuation: AsyncStream<MetricsSnapshot>.Continuation
    private let directory: URL
    private let reader: ContainedFileReader
    private let queue = DispatchQueue(label: "com.abylkhaiyrov.zoomies.custom-metrics", qos: .utility)
    private var watcher: FileWatcher?

    private struct CachedFile {
        var modified: Date?
        var size: Int
        var metrics: [CustomMetric]
        var error: MetricsFileError?
    }
    private var cache: [String: CachedFile] = [:]
    private var last: MetricsSnapshot?

    init(paths: AppPaths) {
        (snapshots, continuation) = AsyncStream.makeStream(
            of: MetricsSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        directory = paths.metrics
        reader = ContainedFileReader(root: paths.root)
        watcher = FileWatcher(queue: queue) { [weak self] in self?.rescan() }
    }

    func start() {
        queue.async { [self] in rescan() }
    }

    private func rescan() {
        let names =
            ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
            .filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }
            .sorted()
        var newCache: [String: CachedFile] = [:]
        var entries: [MetricsFileEntry] = []

        for name in names {
            let url = directory.appending(path: name, directoryHint: .notDirectory)
            let previous = cache[name]
            guard let size = reader.regularFileSize(at: url) else {
                entries.append(MetricsFileEntry(name: name, metrics: [], error: .unreadable))
                continue
            }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate
            if let previous, previous.modified == modified, previous.size == size {
                newCache[name] = previous
                entries.append(
                    MetricsFileEntry(name: name, metrics: previous.metrics, error: previous.error))
                continue
            }

            var cached = CachedFile(
                modified: modified, size: size, metrics: previous?.metrics ?? [], error: nil)
            if size > MetricLimits.maxFileBytes {
                cached.error = .tooLarge
            } else if let data = reader.readPrefix(at: url, limit: MetricLimits.maxFileBytes + 1) {
                switch MetricsFileParser.parse(data) {
                case .success(let metrics): cached.metrics = metrics
                case .failure(let error): cached.error = error
                }
            } else {
                cached.error = .unreadable
            }
            if let error = cached.error {
                Log.metrics.error(
                    "\(name, privacy: .public): \(String(describing: error), privacy: .public)")
            }
            newCache[name] = cached
            entries.append(MetricsFileEntry(name: name, metrics: cached.metrics, error: cached.error))
        }
        cache = newCache

        let snapshot = MetricsAggregator.merge(entries)
        if snapshot != last {
            last = snapshot
            continuation.yield(snapshot)
        }

        var watched: Set<String> = [directory.path]
        for name in names.prefix(64) { watched.insert(directory.appending(path: name).path) }
        watcher?.setPaths(watched)
    }
}
