import Dispatch

/// A repeating `DispatchSourceTimer` with 10 % leeway, so the system can coalesce wakeups.
///
/// Created stopped. `start` (re)schedules the existing source instead of creating a new one;
/// `stop` suspends it. Suspend/resume calls are kept balanced. Not thread safe: use from one queue.
final class PeriodicTimer {
    private let source: DispatchSourceTimer
    private var running = false

    init(queue: DispatchQueue) {
        source = DispatchSource.makeTimerSource(queue: queue)
    }

    func setHandler(_ handler: @escaping @Sendable () -> Void) {
        source.setEventHandler(handler: handler)
    }

    var isRunning: Bool { running }

    func start(interval: Double) {
        schedule(interval: interval)
        if !running {
            running = true
            source.resume()
        }
    }

    func schedule(interval: Double) {
        let nanoseconds = Int(interval * 1_000_000_000)
        source.schedule(
            deadline: .now() + .nanoseconds(nanoseconds), repeating: .nanoseconds(nanoseconds),
            leeway: .nanoseconds(nanoseconds / 10))
    }

    func stop() {
        guard running else { return }
        running = false
        source.suspend()
    }

    deinit {
        source.cancel()
        // A suspended or never-started source must be resumed before it is released.
        if !running { source.resume() }
    }
}
