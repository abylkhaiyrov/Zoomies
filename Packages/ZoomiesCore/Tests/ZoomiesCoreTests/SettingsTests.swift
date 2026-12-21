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
}
