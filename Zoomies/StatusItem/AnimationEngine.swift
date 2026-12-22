import Foundation
import ZoomiesCore

enum RunnerFrame: Equatable {
    case run(Int)
    case idle(Int)
}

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
    private var runFrameCount = 0
    private var idleFrameCount = 0
    private var speedFactor = 1.0
    private var load = 0.0
    private var range = SpeedRange()
    private var lowPowerMode = false
    private var paused = false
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
        runFrameCount = runFrames
        idleFrameCount = idleFrames
        self.speedFactor = speedFactor
        shown = nil
        display()
        updateTimer()
    }

    func setLoad(_ load: Double) {
        self.load = FrameTiming.clampUnit(load)
        if playback.mode == .idle, self.load >= TempoCurve.idleExitLoad, timer.isRunning { wake() }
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

    private func nextInterval() -> Double {
        var interval = playback.interval(frameCount: runFrameCount, lowPowerMode: lowPowerMode)
        if playback.mode == .idle, pollNanoseconds > 0 { interval = min(interval, Double(pollNanoseconds) / 1e9) }
        return FrameRateLimits.quantized(interval)
    }

    private func updateTimer() {
        if paused || (runFrameCount < 2 && pollNanoseconds == 0) {
            timer.stop()
            return
        }
        lastTick = DispatchTime.now().uptimeNanoseconds
        scheduledInterval = nextInterval()
        timer.start(interval: scheduledInterval)
    }

    private func wake() {
        scheduledInterval = RunnerPlayback.startupInterval / 5
        timer.schedule(interval: scheduledInterval)
    }

    private func display() {
        let frame: RunnerFrame
        if playback.mode == .running, runFrameCount > 0 {
            frame = .run(playback.runFrame(count: runFrameCount))
        } else if idleFrameCount > 0 {
            frame = .idle(playback.idleFrame(count: idleFrameCount))
        } else if runFrameCount > 0 {
            frame = .run(0)
        } else {
            return
        }
        guard frame != shown else { return }
        shown = frame
        sink?.showFrame(frame)
    }

    private func tick() {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = Double(now &- lastTick) / 1e9
        lastTick = now
        playback.advance(
            by: elapsed, load: load, range: range, speedFactor: speedFactor, hasIdleFrames: idleFrameCount > 0)
        display()
        if pollNanoseconds > 0, now &- lastPoll >= pollNanoseconds {
            lastPoll = now
            onPoll?()
        }
        let next = nextInterval()
        if abs(next - scheduledInterval) > 1e-6 {
            scheduledInterval = next
            timer.schedule(interval: next)
            Log.engine.debug(
                "tick interval \(next, format: .fixed(precision: 3)) s, load \(self.load, format: .fixed(precision: 2))"
            )
        }
    }
}
