import Foundation
import ZoomiesCore

@MainActor
protocol FrameSink: AnyObject {
    func showFrame(_ frame: RunnerFrame)
}

@MainActor
final class AnimationEngine {
    weak var sink: (any FrameSink)?
    var onPoll: (@MainActor () -> Void)?
    var onResume: (@MainActor () -> Void)?

    private let timer = PeriodicTimer()
    private var conditions = AnimationConditions()
    private var speedFactor = 1.0
    private var load = 0.0
    private var range = SpeedRange()
    private var playback = RunnerPlayback()
    private var shown: RunnerFrame?
    private var lastTick: UInt64 = 0
    private var scheduledInterval = 0.0
    private var pollNanoseconds: UInt64 = 0
    private var lastPoll: UInt64 = 0

    init() {
        timer.setHandler { [weak self] in self?.tick() }
    }

    func setRunner(runFrames: Int, idleFrames: Int, speedFactor: Double) {
        conditions.runFrames = runFrames
        conditions.idleFrames = idleFrames
        self.speedFactor = speedFactor
        shown = nil
        display()
        updateTimer()
    }

    func setLoad(_ load: Double) {
        self.load = FrameTiming.clampUnit(load)
        guard !conditions.reduceMotion else { return }
        if playback.mode == .idle, self.load >= TempoCurve.idleExitLoad, timer.isRunning { wake() }
    }

    func setRange(_ range: SpeedRange) {
        self.range = range
    }

    func setLowPowerMode(_ enabled: Bool) {
        conditions.lowPowerMode = enabled
    }

    func setReduceMotion(_ enabled: Bool) {
        guard enabled != conditions.reduceMotion else { return }
        conditions.reduceMotion = enabled
        display()
        updateTimer()
    }

    func setPaused(_ paused: Bool) {
        guard paused != conditions.paused else { return }
        conditions.paused = paused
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

    private func updateTimer() {
        conditions.pollInterval = Double(pollNanoseconds) / 1e9
        switch conditions.plan(for: playback) {
        case .stopped:
            timer.stop()
        case .polling(let interval), .animating(let interval):
            lastTick = DispatchTime.now().uptimeNanoseconds
            scheduledInterval = interval
            timer.start(interval: interval)
        }
    }

    private func wake() {
        scheduledInterval = RunnerPlayback.startupInterval / 5
        timer.schedule(interval: scheduledInterval)
    }

    private func display() {
        guard let frame = conditions.frame(for: playback), frame != shown else { return }
        shown = frame
        sink?.showFrame(frame)
    }

    private func tick() {
        guard !conditions.reduceMotion else {
            onPoll?()
            return
        }
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = Double(now &- lastTick) / 1e9
        lastTick = now
        playback.advance(
            by: elapsed, load: load, range: range, speedFactor: speedFactor, hasIdleFrames: conditions.idleFrames > 0)
        display()
        if pollNanoseconds > 0, now &- lastPoll >= pollNanoseconds {
            lastPoll = now
            onPoll?()
        }
        guard case .animating(let next) = conditions.plan(for: playback) else { return }
        if abs(next - scheduledInterval) > 1e-6 {
            scheduledInterval = next
            timer.schedule(interval: next)
            Log.engine.debug(
                "tick interval \(next, format: .fixed(precision: 3)) s, load \(self.load, format: .fixed(precision: 2))"
            )
        }
    }
}
