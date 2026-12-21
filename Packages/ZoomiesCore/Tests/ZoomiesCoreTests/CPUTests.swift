import Testing

@testable import ZoomiesCore

@Suite struct CPUTests {
    @Test func loadFromTwoSamples() throws {
        let a = CPUTicks(user: 100, system: 50, idle: 800, nice: 50)
        let b = CPUTicks(user: 160, system: 70, idle: 850, nice: 70)
        // busy = 60 + 20 + 20 = 100, idle = 50
        let load = try #require(CPUMath.load(from: a, to: b))
        #expect(abs(load - 100.0 / 150.0) < 1e-9)
    }

    @Test func zeroDifferenceIsNil() {
        let a = CPUTicks(user: 1, system: 2, idle: 3, nice: 4)
        #expect(CPUMath.load(from: a, to: a) == nil)
    }

    @Test func counterOverflowIsHandled() throws {
        let a = CPUTicks(user: UInt32.max - 10, system: 0, idle: UInt32.max - 10, nice: 0)
        let b = CPUTicks(user: 9, system: 0, idle: 9, nice: 0)  // both advanced by 20
        let load = try #require(CPUMath.load(from: a, to: b))
        #expect(abs(load - 0.5) < 1e-9)
    }

    @Test func fullyIdleAndFullyBusy() throws {
        let a = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        #expect(CPUMath.load(from: a, to: CPUTicks(user: 0, system: 0, idle: 10, nice: 0)) == 0)
        #expect(CPUMath.load(from: a, to: CPUTicks(user: 5, system: 5, idle: 0, nice: 0)) == 1)
    }

    @Test func trackerSkipsFirstSampleAndResets() throws {
        var tracker = CPULoadTracker()
        let t0 = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        let t1 = CPUTicks(user: 10, system: 0, idle: 10, nice: 0)
        #expect(tracker.update(t0) == nil)
        let load = tracker.update(t1)
        #expect(load == 0.5)
        #expect(tracker.update(t1) == nil)  // no ticks elapsed
        tracker.reset()
        #expect(tracker.update(t1) == nil)  // first sample after reset is a baseline only
    }
}
