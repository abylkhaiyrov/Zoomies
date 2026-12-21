import CoreFoundation
import Foundation

@MainActor
final class PeriodicTimer {
    private var timer: CFRunLoopTimer?
    private var handler: (@MainActor () -> Void)?
    private var interval = 0.0
    var isRunning: Bool { timer != nil }

    func setHandler(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    func start(interval: Double) {
        schedule(interval: interval)
    }

    func schedule(interval: Double) {
        guard timer == nil || abs(interval - self.interval) > 0.0001 else { return }
        invalidate()
        self.interval = interval
        let created = CFRunLoopTimerCreateWithHandler(
            kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + interval, interval, 0, 0
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handler?() }
        }
        CFRunLoopTimerSetTolerance(created, interval / 10)
        CFRunLoopAddTimer(CFRunLoopGetMain(), created, .commonModes)
        timer = created
    }

    func stop() {
        invalidate()
    }

    private func invalidate() {
        if let timer { CFRunLoopTimerInvalidate(timer) }
        timer = nil
    }
}
