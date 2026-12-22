import Testing

@testable import ZoomiesCore

@Suite struct CPUTests {
    @Test func loadFromTwoSamples() throws {
        let a = CPUTicks(user: 100, system: 50, idle: 800, nice: 50)
        let b = CPUTicks(user: 160, system: 70, idle: 850, nice: 70)

        let load = try #require(CPUMath.breakdown(from: a, to: b)?.busy)
        #expect(abs(load - 100.0 / 150.0) < 1e-9)
    }

    @Test func zeroDifferenceIsNil() {
        let a = CPUTicks(user: 1, system: 2, idle: 3, nice: 4)
        #expect(CPUMath.breakdown(from: a, to: a)?.busy == nil)
    }

    @Test func counterOverflowIsHandled() throws {
        let a = CPUTicks(user: UInt32.max - 10, system: 0, idle: UInt32.max - 10, nice: 0)
        let b = CPUTicks(user: 9, system: 0, idle: 9, nice: 0)
        let load = try #require(CPUMath.breakdown(from: a, to: b)?.busy)
        #expect(abs(load - 0.5) < 1e-9)
    }

    @Test func fullyIdleAndFullyBusy() throws {
        let a = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        #expect(CPUMath.breakdown(from: a, to: CPUTicks(user: 0, system: 0, idle: 10, nice: 0))?.busy == 0)
        #expect(CPUMath.breakdown(from: a, to: CPUTicks(user: 5, system: 5, idle: 0, nice: 0))?.busy == 1)
    }

    @Test func trackerSkipsFirstSampleAndResets() throws {
        var tracker = CPULoadTracker()
        let t0 = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        let t1 = CPUTicks(user: 10, system: 0, idle: 10, nice: 0)
        #expect(tracker.updateBreakdown(t0)?.busy == nil)
        let load = tracker.updateBreakdown(t1)?.busy
        #expect(load == 0.5)
        #expect(tracker.updateBreakdown(t1)?.busy == nil)
        tracker.reset()
        #expect(tracker.updateBreakdown(t1)?.busy == nil)
    }
}
