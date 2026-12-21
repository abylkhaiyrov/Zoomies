import Dispatch
import Foundation

/// Watches files and directories with `DispatchSource` (no polling) and reports a debounced change.
///
/// All methods and the callback run on `queue`. Replacing a file with `mv` swaps its inode, so a
/// watcher on a file that was deleted or renamed is dropped and re-created by the next `setPaths`.
final class FileWatcher: @unchecked Sendable {
    private let queue: DispatchQueue
    private let debounce: DispatchTimeInterval
    private let onChange: @Sendable () -> Void
    private var sources: [String: DispatchSourceFileSystemObject] = [:]
    private var pending: DispatchWorkItem?

    init(
        queue: DispatchQueue, debounce: DispatchTimeInterval = .milliseconds(250),
        onChange: @escaping @Sendable () -> Void
    ) {
        self.queue = queue
        self.debounce = debounce
        self.onChange = onChange
    }

    /// Makes the watched set equal to `paths`. Missing paths are skipped.
    func setPaths(_ paths: Set<String>) {
        for (path, source) in sources where !paths.contains(path) {
            source.cancel()
            sources[path] = nil
        }
        for path in paths where sources[path] == nil {
            let descriptor = open(path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .extend, .delete, .rename, .attrib, .link], queue: queue)
            source.setEventHandler { [weak self, weak source] in
                guard let self, let source else { return }
                if !source.data.isDisjoint(with: [.delete, .rename]) {
                    source.cancel()
                    if self.sources[path] === source { self.sources[path] = nil }
                }
                self.scheduleChange()
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            sources[path] = source
        }
    }

    private func scheduleChange() {
        pending?.cancel()
        let item = DispatchWorkItem { [onChange] in onChange() }
        pending = item
        queue.asyncAfter(deadline: .now() + debounce, execute: item)
    }

    func stop() {
        pending?.cancel()
        for source in sources.values { source.cancel() }
        sources.removeAll()
    }
}
