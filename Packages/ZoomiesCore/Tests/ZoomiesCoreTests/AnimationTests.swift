import Foundation
import Testing

@testable import ZoomiesCore

@Suite struct AnimationTests {
    @Test func defaultRangeEndpoints() {
        let range = SpeedRange()
        #expect(FrameTiming.targetInterval(load: 0, range: range) == 0.2)
        #expect(abs(FrameTiming.targetInterval(load: 1, range: range) - 0.025) < 1e-12)
        #expect(abs(FrameTiming.targetInterval(load: 0.5, range: range) - 0.1125) < 1e-12)
    }

    @Test func loadIsClamped() {
        let range = SpeedRange()
        #expect(FrameTiming.targetInterval(load: -3, range: range) == 0.2)
        #expect(abs(FrameTiming.targetInterval(load: 7, range: range) - 0.025) < 1e-12)
        #expect(FrameTiming.targetInterval(load: .nan, range: range) == 0.2)
        #expect(abs(FrameTiming.targetInterval(load: .infinity, range: range) - 0.025) < 1e-12)
    }

    @Test func speedFactorScalesAndClamps() {
        let range = SpeedRange()
        #expect(FrameTiming.targetInterval(load: 0, range: range, speedFactor: 2) == 0.1)
        #expect(FrameTiming.targetInterval(load: 0, range: range, speedFactor: 100) == 0.05)
        #expect(FrameTiming.targetInterval(load: 0, range: range, speedFactor: 0) == 0.8)
        #expect(FrameTiming.targetInterval(load: 0, range: range, speedFactor: .nan) == 0.2)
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

    @Test func frameRateLimits() {
        #expect(FrameRateLimits.minimumInterval(load: 0.5, lowPowerMode: false) == 0.025)
        #expect(FrameRateLimits.minimumInterval(load: 0.5, lowPowerMode: true) == 0.1)
        #expect(FrameRateLimits.minimumInterval(load: 0.01, lowPowerMode: false) == 0.2)
        #expect(FrameRateLimits.clamp(interval: 0.01, load: 1, lowPowerMode: false) == 0.025)
        #expect(FrameRateLimits.clamp(interval: 0.5, load: 1, lowPowerMode: true) == 0.5)
        #expect(FrameRateLimits.clamp(interval: 0.03, load: 0.9, lowPowerMode: true) == 0.1)
    }

    @Test func smootherConvergesWithoutOvershoot() {
        var smoother = IntervalSmoother(initial: 0.2, timeConstant: 0.5)
        var previous = smoother.value
        for _ in 0..<200 {
            let value = smoother.step(toward: 0.025, elapsed: 0.05)
            #expect(value <= previous)
            #expect(value >= 0.025)
            previous = value
        }
        #expect(abs(smoother.value - 0.025) < 1e-6)
    }

    @Test func smootherDoesNotJumpOnSpike() {
        var smoother = IntervalSmoother(initial: 0.2, timeConstant: 0.6)
        let first = smoother.step(toward: 0.025, elapsed: 0.1)
        #expect(first > 0.15)  // only a small part of the way after one short tick
        #expect(smoother.step(toward: 0.025, elapsed: -5) == first)  // negative time is ignored
        smoother.reset(to: 0.1)
        #expect(smoother.value == 0.1)
        #expect(IntervalSmoother(initial: 1, timeConstant: 0).timeConstant > 0)
    }
}
