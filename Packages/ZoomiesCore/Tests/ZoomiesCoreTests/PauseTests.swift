import Testing

@testable import ZoomiesCore

@Suite struct PauseTests {
    @Test func descriptionNamesActiveReasons() {
        #expect(PauseReasons([]).description == "none")
        #expect(PauseReasons.screenLocked.description == "screenLocked")
        #expect(PauseReasons([.displaySleep, .screenLocked]).description == "displaySleep, screenLocked")
        #expect(
            PauseReasons([.systemSleep, .displaySleep, .screenLocked]).description
                == "systemSleep, displaySleep, screenLocked")
    }

    @Test func pausedUntilEveryReasonClears() {
        var reasons = PauseReasons()
        #expect(!reasons.isPaused)
        let changed1 = reasons.update(.screenLocked, active: true)
        #expect(changed1)
        let changed2 = reasons.update(.displaySleep, active: true)
        #expect(changed2)
        #expect(reasons.isPaused)
        let changed3 = reasons.update(.screenLocked, active: false)
        #expect(changed3)
        #expect(reasons.isPaused)  // display is still asleep
        let changed4 = reasons.update(.displaySleep, active: false)
        #expect(changed4)
        #expect(!reasons.isPaused)
    }

    @Test func repeatedEventsAreNotChanges() {
        var reasons = PauseReasons()
        let changed5 = reasons.update(.systemSleep, active: true)
        #expect(changed5)
        let changed6 = reasons.update(.systemSleep, active: true)
        #expect(!changed6)
        let changed7 = reasons.update(.systemSleep, active: false)
        #expect(changed7)
        let changed8 = reasons.update(.systemSleep, active: false)
        #expect(!changed8)
    }
}
