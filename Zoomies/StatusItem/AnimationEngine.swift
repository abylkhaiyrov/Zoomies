import Foundation
import ZoomiesCore

@MainActor
protocol FrameSink: AnyObject {
    func showFrame(_ index: Int)
}

@MainActor
final class AnimationEngine {
    weak var sink: (any FrameSink)?
    var onPoll: (@MainActor () -> Void)?
    var onResume: (@MainActor () -> Void)?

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
    private var pollNanoseconds: UInt64 = 0
    private var lastPoll: UInt64 = 0

    init() {
        timer = PeriodicTimer()
        smoother = IntervalSmoother(initial: SpeedRange.defaultSlow)
        scheduledInterval = SpeedRange.defaultSlow
        timer.setHandler { [weak self] in self?.tick() }
    }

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
        if !paused {
            lastPoll = DispatchTime.now().uptimeNanoseconds
            onResume?()
        }
        updateTimer()
    }

    func setPollInterval(_ seconds: Double) {
        let nanoseconds = seconds > 0 ? UInt64(seconds * 1_000_000_000) : 0
        guard nanoseconds != pollNanoseconds else { return }
        pollNanoseconds = nanoseconds
        lastPoll = DispatchTime.now().uptimeNanoseconds
        updateTimer()
    }

    private func targetInterval() -> Double {
        FrameRateLimits.clamp(
            interval: FrameTiming.targetInterval(load: load, range: range, speedFactor: speedFactor),
            load: load, lowPowerMode: lowPowerMode)
    }

    private func updateTimer() {
        if paused || (frameCount < 2 && pollNanoseconds == 0) {
            timer.stop()
            return
        }
        scheduledInterval = smoother.value
        timer.start(interval: scheduledInterval)
    }

    private func tick() {
        if frameCount > 0 {
            index += 1
            if index >= frameCount { index = 0 }
            sink?.showFrame(index)
        }
        if pollNanoseconds > 0 {
            let now = DispatchTime.now().uptimeNanoseconds
            if now &- lastPoll >= pollNanoseconds {
                lastPoll = now
                onPoll?()
            }
        }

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
