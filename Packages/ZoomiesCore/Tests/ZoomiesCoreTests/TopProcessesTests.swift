import Testing

@testable import ZoomiesCore

private func sample(_ pid: Int32, _ seconds: Double, start: UInt64 = 1) -> ProcessCPUSample {
    ProcessCPUSample(pid: pid, startTime: start, cpuNanoseconds: UInt64(seconds * 1e9))
}

private func tracker(_ first: [ProcessCPUSample], _ second: [ProcessCPUSample], processors: Int = 4)
    -> TopProcessTracker
{
    var tracker = TopProcessTracker()
    tracker.update(first, at: 10, processors: processors)
    tracker.update(second, at: 12, processors: processors)
    return tracker
}

@Suite struct TopProcessesTests {
    @Test func oneSampleIsNotEnoughForARanking() {
        var tracker = TopProcessTracker()
        tracker.update([sample(1, 5)], at: 10, processors: 4)
        #expect(tracker.top.isEmpty)
    }

    @Test func theThreeBusiestAreRankedAsAShareOfTheWholeMac() {
        let result = tracker(
            [sample(1, 0), sample(2, 0), sample(3, 0), sample(4, 0)],
            [sample(1, 1), sample(2, 4), sample(3, 2), sample(4, 0.5)])
        #expect(result.top.map(\.pid) == [2, 3, 1])
        #expect(result.top.map(\.fraction) == [0.5, 0.25, 0.125])
    }

    @Test func equalUsageIsOrderedByProcessIdentifier() {
        let result = tracker([sample(9, 0), sample(3, 0)], [sample(9, 1), sample(3, 1)])
        #expect(result.top.map(\.pid) == [3, 9])
    }

    @Test func idleNewAndReusedProcessIdentifiersAreSkipped() {
        let result = tracker(
            [sample(1, 5), sample(2, 100, start: 1)],
            [sample(1, 5), sample(2, 101, start: 2), sample(3, 7)])
        #expect(result.top.isEmpty)
    }

    @Test func aShareNeverExceedsTheWholeMac() {
        let result = tracker([sample(1, 0)], [sample(1, 100)], processors: 0)
        #expect(result.top.map(\.fraction) == [1])
    }

    @Test func samplesAreNotTakenTooOften() {
        var tracker = TopProcessTracker()
        #expect(tracker.needsSample(at: 10))
        tracker.update([], at: 10, processors: 4)
        #expect(!tracker.needsSample(at: 10.2))
        #expect(tracker.needsSample(at: 11))
    }

    @Test func theFullExecutableNameIsPreferredOverTheShortenedOne() {
        #expect(
            ProcessDisplayName.choose(
                name: "Google Chrome Helper (Rendere", path: "/A/Google Chrome Helper (Renderer)")
                == "Google Chrome Helper (Renderer)")
    }

    @Test func aDifferentExecutableNameDoesNotReplaceTheProcessName() {
        #expect(ProcessDisplayName.choose(name: "claude", path: "/versions/2.1.0") == "claude")
        #expect(ProcessDisplayName.choose(name: "claude", path: nil) == "claude")
    }

    @Test func aProcessWithoutAnyNameIsSkipped() {
        #expect(ProcessDisplayName.choose(name: "", path: nil) == nil)
        #expect(ProcessDisplayName.choose(name: "", path: "/bin/zsh") == "zsh")
    }
}
