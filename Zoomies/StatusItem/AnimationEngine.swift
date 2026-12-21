import Foundation
import ZoomiesCore

@MainActor
protocol FrameSink: AnyObject {
    func showFrame(_ index: Int)
}

/// Drives the frame timer. A tick only advances an index and calls the sink; the interval is
/// recomputed from the smoothed target and the timer is re-scheduled only when it changed noticeably.
@MainActor
final class AnimationEngine {
    weak var sink: (any FrameSink)?

    private let timer: PeriodicTimer
    private var frameCount = 0
    private var index = 0
    private var load = 0.0
    private var speedFactor = 1.0
    private var range = SpeedRange()
    private var lowPowerMode = false
    private var paused = false
    private var smoother: IntervalSmoother
    private var scheduledInterval: Double

    init() {
        timer = PeriodicTimer(queue: .main)
        smoother = IntervalSmoother(initial: SpeedRange.defaultSlow)
        scheduledInterval = SpeedRange.defaultSlow
        timer.setHandler { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// Switches to a new runner. The first frame is shown immediately.
    func setRunner(frameCount: Int, speedFactor: Double) {
        self.frameCount = frameCount
        self.speedFactor = speedFactor
        index = 0
        if frameCount > 0 { sink?.showFrame(0) }
        updateTimer()
    }

    func setLoad(_ load: Double) {
        self.load = FrameTiming.clampUnit(load)
    }

    func setRange(_ range: SpeedRange) {
        self.range = range
    }

    func setLowPowerMode(_ enabled: Bool) {
        lowPowerMode = enabled
    }

    func setPaused(_ paused: Bool) {
        guard paused != self.paused else { return }
        self.paused = paused
        updateTimer()
    }

    private func targetInterval() -> Double {
        FrameRateLimits.clamp(
            interval: FrameTiming.targetInterval(load: load, range: range, speedFactor: speedFactor),
            load: load, lowPowerMode: lowPowerMode)
    }

    private func updateTimer() {
        if paused || frameCount < 2 {
            timer.stop()
            return
        }
        scheduledInterval = smoother.value
        timer.start(interval: scheduledInterval)
    }

    private func tick() {
        guard frameCount > 0 else { return }
        index += 1
        if index >= frameCount { index = 0 }
        sink?.showFrame(index)

        let next = smoother.step(toward: targetInterval(), elapsed: scheduledInterval)
        if abs(next - scheduledInterval) > scheduledInterval * 0.04 {
            scheduledInterval = next
            timer.schedule(interval: next)
            Log.engine.debug(
                "frame interval \(next, format: .fixed(precision: 3)) s, load \(self.load, format: .fixed(precision: 2))"
            )
        }
    }
}
