import Foundation
import Testing

@testable import ZoomiesCore

@Suite struct AnimationTests {
    @Test func defaultRangeCyclesPerSecond() {
        let range = SpeedRange()
        #expect(abs(range.slowCyclesPerSecond - 0.5) < 1e-9)
        #expect(abs(range.fastCyclesPerSecond - 3.0) < 1e-9)
    }

    @Test func rangeIsSanitized() {
        let swapped = SpeedRange(slowInterval: 0.05, fastInterval: 0.5)
        #expect(swapped.fastInterval == swapped.slowInterval)
        let wild = SpeedRange(slowInterval: 99, fastInterval: -1)
        #expect(wild.slowInterval == 1.0)
        #expect(wild.fastInterval == 0.01)
        let nan = SpeedRange(slowInterval: .nan, fastInterval: .infinity)
        #expect(nan.slowInterval == SpeedRange.defaultSlow)
        #expect(nan.fastInterval == SpeedRange.defaultFast)
    }

    @Test func clampingHelpers() {
        #expect(FrameTiming.clampUnit(-1) == 0)
        #expect(FrameTiming.clampUnit(7) == 1)
        #expect(FrameTiming.clampUnit(.nan) == 0)
        #expect(FrameTiming.clampUnit(.infinity) == 1)
        #expect(FrameTiming.clampSpeedFactor(100) == 4)
        #expect(FrameTiming.clampSpeedFactor(0) == 0.25)
        #expect(FrameTiming.clampSpeedFactor(.nan) == 1)
    }

    @Test func tempoEndpoints() {
        let range = SpeedRange()
        #expect(abs(TempoCurve.cyclesPerSecond(load: 0.03, range: range, speedFactor: 1) - 0.5) < 1e-9)
        #expect(abs(TempoCurve.cyclesPerSecond(load: 1, range: range, speedFactor: 1) - 3.0) < 1e-9)
        #expect(abs(TempoCurve.cyclesPerSecond(load: 1, range: range, speedFactor: 0.7) - 2.1) < 1e-9)
    }

    @Test func tempoIsMonotonic() {
        let range = SpeedRange()
        var previous = 0.0
        for percent in stride(from: 3, through: 100, by: 1) {
            let value = TempoCurve.cyclesPerSecond(load: Double(percent) / 100, range: range, speedFactor: 1)
            #expect(value >= previous)
            previous = value
        }
    }

    @Test func lowAndHighLoadSpansFeelAlike() {
        let range = SpeedRange()
        func rate(_ percent: Double) -> Double {
            TempoCurve.cyclesPerSecond(load: percent / 100, range: range, speedFactor: 1)
        }
        let low = rate(20) / rate(5)
        let high = rate(100) / rate(50)
        #expect(abs(low - high) / high < 0.2)
        #expect(low > 1.4)
    }

    @Test func frameRateLimits() {
        #expect(FrameRateLimits.minimumInterval(lowPowerMode: false) == 0.025)
        #expect(FrameRateLimits.minimumInterval(lowPowerMode: true) == 0.1)
        #expect(FrameRateLimits.clamp(interval: 0.01, lowPowerMode: false) == 0.025)
        #expect(FrameRateLimits.clamp(interval: 0.5, lowPowerMode: true) == 0.5)
    }

    @Test func quantizationStaysWithinOneStep() {
        for interval in stride(from: 0.02, through: 1.0, by: 0.013) {
            let quantized = FrameRateLimits.quantized(interval)
            let ratio = max(quantized / interval, interval / quantized)
            #expect(ratio <= FrameRateLimits.quantizationStep)
        }
        #expect(FrameRateLimits.quantized(0) == 1)
        #expect(FrameRateLimits.quantized(.nan) == 1)
    }

    @Test func startsIdleAndWakesAboveThreshold() {
        var playback = RunnerPlayback()
        #expect(playback.mode == .idle)
        playback.advance(by: 0.1, load: 0.01, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.mode == .idle)
        playback.advance(by: 0.1, load: 0.025, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.mode == .idle)
        playback.advance(by: 0.1, load: 0.03, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.mode == .running)
    }

    @Test func hysteresisKeepsRunningUntilBelowEnterThreshold() {
        var playback = RunnerPlayback(mode: .running)
        playback.advance(by: 0.1, load: 0.025, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.mode == .running)
        playback.advance(by: 0.1, load: 0.019, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.mode == .idle)
        #expect(playback.rate == 0)
    }

    @Test func withoutIdleFramesTheRunnerAlwaysRuns() {
        var playback = RunnerPlayback()
        playback.advance(by: 0.1, load: 0, range: SpeedRange(), speedFactor: 1, hasIdleFrames: false)
        #expect(playback.mode == .running)
        playback.advance(by: 0.1, load: 0, range: SpeedRange(), speedFactor: 1, hasIdleFrames: false)
        #expect(playback.mode == .running)
    }

    @Test func rateEasesInWithoutJumps() {
        var playback = RunnerPlayback(mode: .running)
        var previous = 0.0
        for _ in 0..<200 {
            playback.advance(by: 0.04, load: 1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
            let step = playback.rate - previous
            #expect(step >= 0)
            #expect(step < 0.5)
            previous = playback.rate
        }
        #expect(abs(playback.rate - 3.0) < 0.01)
    }

    @Test func rateFollowsALoadDropSmoothly() {
        var playback = RunnerPlayback(mode: .running)
        for _ in 0..<300 {
            playback.advance(by: 0.04, load: 1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        }
        var previous = playback.rate
        for _ in 0..<50 {
            playback.advance(by: 0.04, load: 0.1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
            #expect(playback.rate <= previous)
            #expect(previous - playback.rate < 0.5)
            previous = playback.rate
        }
    }

    @Test func phaseWrapsAndFrameIndexStaysInRange() {
        var playback = RunnerPlayback(mode: .running)
        var seen = Set<Int>()
        for _ in 0..<2000 {
            playback.advance(by: 0.025, load: 0.8, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
            #expect(playback.phase >= 0 && playback.phase < 1)
            let frame = playback.runFrame(count: 8)
            #expect((0..<8).contains(frame))
            seen.insert(frame)
        }
        #expect(seen.count == 8)
        #expect(playback.runFrame(count: 0) == 0)
    }

    @Test func largeGapsAreCapped() {
        var playback = RunnerPlayback(mode: .running)
        playback.advance(by: 3600, load: 1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.rate < 2.5)
        playback.advance(by: -5, load: 1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        playback.advance(by: .nan, load: 1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        #expect(playback.phase.isFinite)
    }

    @Test func idleFramesAlternateSlowly() {
        var playback = RunnerPlayback()
        #expect(playback.idleFrame(count: 2) == 0)
        for _ in 0..<13 { playback.advance(by: 0.1, load: 0, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true) }
        #expect(playback.idleFrame(count: 2) == 1)
        #expect(playback.idleFrame(count: 0) == 0)
        #expect(playback.interval(frameCount: 8, lowPowerMode: false) == RunnerPlayback.idleSwapInterval)
    }

    @Test func intervalFollowsRateAndLimits() {
        var playback = RunnerPlayback(mode: .running)
        #expect(playback.interval(frameCount: 8, lowPowerMode: false) == RunnerPlayback.startupInterval)
        for _ in 0..<300 {
            playback.advance(by: 0.04, load: 1, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
        }
        let fast = playback.interval(frameCount: 8, lowPowerMode: false)
        #expect(abs(fast - 1 / 24.0) < 0.002)
        #expect(playback.interval(frameCount: 32, lowPowerMode: false) == 0.025)
        #expect(playback.interval(frameCount: 8, lowPowerMode: true) == 0.1)
        #expect(playback.interval(frameCount: 0, lowPowerMode: false) == RunnerPlayback.startupInterval)
    }
}
