import Testing

@testable import ZoomiesCore

@Suite struct SettingsTests {
    @Test func speedSourceRoundTrip() {
        for source in [SpeedSourceKind.cpu, .memory, .custom(id: "claude-limit")] {
            #expect(SpeedSourceKind(rawValue: source.rawValue) == source)
        }
        #expect(SpeedSourceKind(rawValue: "disk") == nil)
        #expect(SpeedSourceKind(rawValue: "custom:BAD ID") == nil)
        #expect(SpeedSourceKind(rawValue: "custom:") == nil)
    }

    @Test func speedSourceLoad() {
        let metric = CustomMetric(id: "q", title: "Q", value: .number(30), max: 60)
        let noMax = CustomMetric(id: "n", title: "N", value: .number(30))
        let inputs = SpeedInputs(cpu: 0.4, memory: 1.7, custom: ["q": metric, "n": noMax])
        #expect(SpeedSource.load(for: .cpu, inputs: inputs) == 0.4)
        #expect(SpeedSource.load(for: .memory, inputs: inputs) == 1)
        #expect(SpeedSource.load(for: .custom(id: "q"), inputs: inputs) == 0.5)
        #expect(SpeedSource.load(for: .custom(id: "n"), inputs: inputs) == nil)
        #expect(SpeedSource.load(for: .custom(id: "gone"), inputs: inputs) == nil)
        #expect(SpeedSource.load(for: .cpu, inputs: SpeedInputs()) == nil)
    }

    @Test func settingsFromGarbageFallBackToDefaults() {
        let settings = AppSettings(
            runnerID: "../etc", speedSource: "nonsense", showPercent: nil, slowInterval: .nan,
            fastInterval: -4)
        #expect(settings.runnerID == "cat")
        #expect(settings.speedSource == .cpu)
        #expect(settings.showPercent)
        #expect(settings.speedRange.slowInterval == SpeedRange.defaultSlow)
        #expect(settings.speedRange.fastInterval == 0.01)
    }

    @Test func settingsKeepValidValues() {
        let settings = AppSettings(
            runnerID: "horse", speedSource: "custom:x", showPercent: false, slowInterval: 0.3,
            fastInterval: 0.05)
        #expect(settings.runnerID == "horse")
        #expect(settings.speedSource == .custom(id: "x"))
        #expect(!settings.showPercent)
        #expect(settings.speedRange == SpeedRange(slowInterval: 0.3, fastInterval: 0.05))
        #expect(
            AppSettings()
                == AppSettings(runnerID: nil, speedSource: nil, showPercent: nil, slowInterval: nil, fastInterval: nil))
    }

    @Test func migrationFlag() {
        #expect(SettingsMigration.needsMigration(storedVersion: 0))
        #expect(!SettingsMigration.needsMigration(storedVersion: AppSettings.currentVersion))
    }

    @Test func pathContainment() {
        #expect(PathContainment.isContained(path: "/a/b/c", in: "/a/b"))
        #expect(PathContainment.isContained(path: "/a/b", in: "/a/b"))
        #expect(PathContainment.isContained(path: "/a/b/c", in: "/a/b/"))
        #expect(!PathContainment.isContained(path: "/a/bc", in: "/a/b"))
        #expect(!PathContainment.isContained(path: "/etc/passwd", in: "/a/b"))
    }

    @Test func legacyDefaultRangeIsReplacedByTheNewDefaults() {
        let migrated = SettingsMigration.intervals(storedVersion: 1, slow: 0.2, fast: 0.025)
        #expect(migrated.slow == nil && migrated.fast == nil)
    }

    @Test func customRangeSurvivesMigration() {
        let migrated = SettingsMigration.intervals(storedVersion: 1, slow: 0.3, fast: 0.05)
        #expect(migrated.slow == 0.3 && migrated.fast == 0.05)
    }

    @Test func currentVersionKeepsEverything() {
        let kept = SettingsMigration.intervals(storedVersion: 2, slow: 0.2, fast: 0.025)
        #expect(kept.slow == 0.2 && kept.fast == 0.025)
        let missing = SettingsMigration.intervals(storedVersion: 0, slow: nil, fast: 0.025)
        #expect(missing.slow == nil && missing.fast == 0.025)
    }
}

@Suite struct SystemTests {
    private func metric(_ id: String, max: Double?) -> CustomMetric {
        CustomMetric(id: id, title: id, value: .number(1), max: max)
    }

    @Test func builtInSourcesNeverReset() {
        #expect(SpeedSourceResolver.replacement(for: .cpu, metrics: []) == nil)
        #expect(SpeedSourceResolver.replacement(for: .memory, metrics: []) == nil)
    }

    @Test func presentCustomSourceIsKept() {
        let metrics = [metric("build", max: 10)]
        #expect(SpeedSourceResolver.replacement(for: .custom(id: "build"), metrics: metrics) == nil)
    }

    @Test func removedCustomSourceFallsBackToCPU() {
        #expect(SpeedSourceResolver.replacement(for: .custom(id: "build"), metrics: []) == .cpu)
        let other = [metric("backup", max: 5)]
        #expect(SpeedSourceResolver.replacement(for: .custom(id: "build"), metrics: other) == .cpu)
    }

    @Test func customSourceWithoutMaxIsNoLongerUsable() {
        let metrics = [metric("build", max: nil)]
        #expect(SpeedSourceResolver.replacement(for: .custom(id: "build"), metrics: metrics) == .cpu)
    }

    @Test func applicationsFolderIsEligible() {
        #expect(LoginItemEligibility.isEligible(bundlePath: "/Applications/Zoomies.app", homeDirectory: "/Users/me"))
        #expect(
            LoginItemEligibility.isEligible(
                bundlePath: "/Users/me/Applications/Zoomies.app", homeDirectory: "/Users/me"))
        #expect(
            LoginItemEligibility.isEligible(
                bundlePath: "/Users/me/Applications/Zoomies.app", homeDirectory: "/Users/me/"))
    }

    @Test func otherLocationsAreNotEligible() {
        for path in [
            "/Users/me/Downloads/Zoomies.app", "/Users/me/Desktop/Zoomies.app", "/Volumes/Disk/Zoomies.app",
            "/private/var/folders/x/AppTranslocation/Zoomies.app", "/ApplicationsX/Zoomies.app", "/Applications",
        ] {
            #expect(!LoginItemEligibility.isEligible(bundlePath: path, homeDirectory: "/Users/me"))
        }
    }

    @Test func relaunchWaitsForTheOldProcessAndKeepsThePathOutOfTheScript() {
        let path = "/Applications/My \"App\" $(rm -rf x).app"
        let arguments = RelaunchCommand.arguments(pid: 4242, bundlePath: path)
        #expect(arguments.count == 4)
        #expect(arguments[0] == "-c")
        #expect(arguments[1].contains("kill -0"))
        #expect(arguments[1].contains("open -n"))
        #expect(!arguments[1].contains("rm -rf"))
        #expect(arguments[2] == "4242")
        #expect(arguments[3] == path)
    }
}
