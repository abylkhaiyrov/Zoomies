import Testing

@testable import ZoomiesCore

private func conditions(
    runFrames: Int = 8, idleFrames: Int = 2, poll: Double = 1, paused: Bool = false, reduceMotion: Bool = false
) -> AnimationConditions {
    var conditions = AnimationConditions()
    conditions.runFrames = runFrames
    conditions.idleFrames = idleFrames
    conditions.pollInterval = poll
    conditions.paused = paused
    conditions.reduceMotion = reduceMotion
    return conditions
}

private func running(load: Double = 0.8) -> RunnerPlayback {
    var playback = RunnerPlayback(mode: .running)
    for _ in 0..<10 {
        playback.advance(by: 0.31, load: load, range: SpeedRange(), speedFactor: 1, hasIdleFrames: true)
    }
    return playback
}

@Suite struct AnimationPlanTests {
    @Test func aRunningRunnerAnimatesFasterThanItPolls() throws {
        guard case .animating(let interval) = conditions().plan(for: running()) else {
            Issue.record("expected animation")
            return
        }
        #expect(interval < 0.2)
    }

    @Test func pauseStopsEverything() {
        #expect(conditions(paused: true).plan(for: running()) == .stopped)
        #expect(conditions(paused: true, reduceMotion: true).plan(for: running()) == .stopped)
    }

    @Test(arguments: [1.0, 2.0, 5.0])
    func reduceMotionOnlyWakesToPoll(poll: Double) {
        let plan = conditions(poll: poll, reduceMotion: true).plan(for: running())
        #expect(plan == .polling(interval: poll))
    }

    @Test func reduceMotionWithNothingToPollNeedsNoTimer() {
        #expect(conditions(poll: 0, reduceMotion: true).plan(for: running()) == .stopped)
    }

    @Test func aSingleFrameWithNothingToPollNeedsNoTimer() {
        #expect(conditions(runFrames: 1, poll: 0).plan(for: running()) == .stopped)
    }

    @Test func anIdleRunnerStillPollsInTime() throws {
        guard case .animating(let interval) = conditions(poll: 1).plan(for: RunnerPlayback()) else {
            Issue.record("expected animation")
            return
        }
        #expect(interval <= 1.0001)
    }

    @Test func aRunningRunnerShowsTheRunFrameOfItsPhase() {
        let playback = running()
        #expect(conditions().frame(for: playback) == .run(playback.runFrame(count: 8)))
    }

    @Test func reduceMotionKeepsTheRestingPoseAtAnyLoad() {
        #expect(conditions(reduceMotion: true).frame(for: running(load: 1)) == .idle(0))
        #expect(conditions(idleFrames: 0, reduceMotion: true).frame(for: running(load: 1)) == .run(0))
    }

    @Test func aRunnerWithoutFramesShowsNothing() {
        #expect(conditions(runFrames: 0, idleFrames: 0).frame(for: RunnerPlayback()) == nil)
    }
}
