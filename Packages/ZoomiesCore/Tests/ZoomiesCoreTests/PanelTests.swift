import Testing

@testable import ZoomiesCore

@Suite struct PanelTests {
    @Test func cpuBreakdownSplitsUserSystemIdle() throws {
        let a = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        let b = CPUTicks(user: 20, system: 10, idle: 60, nice: 10)
        let breakdown = try #require(CPUMath.breakdown(from: a, to: b))
        #expect(abs(breakdown.user - 0.3) < 1e-9)
        #expect(abs(breakdown.system - 0.1) < 1e-9)
        #expect(abs(breakdown.idle - 0.6) < 1e-9)
        #expect(abs(breakdown.busy - 0.4) < 1e-9)
        #expect(CPUMath.breakdown(from: a, to: a) == nil)
    }

    @Test func cpuBreakdownSurvivesCounterWrap() throws {
        let a = CPUTicks(user: UInt32.max - 4, system: 0, idle: UInt32.max - 4, nice: 0)
        let b = CPUTicks(user: 5, system: 0, idle: 5, nice: 0)
        let breakdown = try #require(CPUMath.breakdown(from: a, to: b))
        #expect(abs(breakdown.user - 0.5) < 1e-9)
    }

    @Test func trackerBreakdown() {
        var tracker = CPULoadTracker()
        #expect(tracker.updateBreakdown(CPUTicks(user: 0, system: 0, idle: 0, nice: 0)) == nil)
        let second = tracker.updateBreakdown(CPUTicks(user: 5, system: 5, idle: 10, nice: 0))
        #expect(second == CPUBreakdown(user: 0.25, system: 0.25, idle: 0.5))
    }

    @Test func historyKeepsOnlyTheLastSixtySeconds() {
        var history = LoadHistory(capacity: 60)
        for second in 0..<90 { history.append(Double(second) / 100, at: Double(second)) }
        let points = history.points(at: 89)
        #expect(points.count == 60)
        #expect(points.first?.value == 0.30)
        #expect(points.last?.age == 0)
        #expect(history.points(at: 200).isEmpty)
    }

    @Test func historyFillsBeforeWrapping() {
        var history = LoadHistory(capacity: 4)
        history.append(0.1, at: 1)
        history.append(0.2, at: 2)
        #expect(history.points(at: 2).map(\.value) == [0.1, 0.2])
        history.removeAll()
        #expect(history.points(at: 2).isEmpty)
        #expect(LoadHistory(capacity: 0).capacity == 1)
    }

    @Test func historyIgnoresFutureSamples() {
        var history = LoadHistory()
        history.append(0.5, at: 100)
        #expect(history.points(at: 50).isEmpty)
    }

    @Test func networkRateUsesTheFullSixtyFourBits() throws {
        let a = NetworkCounters(received: 1000, sent: 500)
        let b = NetworkCounters(received: 3000, sent: 1500)
        let rate = try #require(NetworkRate.between(a, b, elapsed: 2))
        #expect(rate.download == 1000)
        #expect(rate.upload == 500)
        let wrapped = try #require(
            NetworkRate.between(
                NetworkCounters(received: UInt64.max - 99, sent: 0), NetworkCounters(received: 100, sent: 0), elapsed: 1
            ))
        #expect(wrapped.download == 200)
        let large = try #require(
            NetworkRate.between(
                NetworkCounters(received: 0, sent: 0), NetworkCounters(received: 10_000_000_000, sent: 6_000_000_000),
                elapsed: 1))
        #expect(large.download == 10_000_000_000)
        #expect(large.upload == 6_000_000_000)
        #expect(NetworkRate.between(a, b, elapsed: 0) == nil)
    }

    @Test func primaryInterfacePrefersEn0ThenEnThenOthers() {
        func interface(_ name: String, ip: String? = "10.0.0.2", up: Bool = true, loopback: Bool = false)
            -> InterfaceInfo
        {
            InterfaceInfo(
                name: name, ipv4: ip, isUp: up, isLoopback: loopback, counters: NetworkCounters(received: 0, sent: 0))
        }
        #expect(PrimaryInterface.choose(from: [interface("utun3"), interface("en5"), interface("en0")])?.name == "en0")
        #expect(PrimaryInterface.choose(from: [interface("utun3"), interface("en6"), interface("en5")])?.name == "en5")
        #expect(PrimaryInterface.choose(from: [interface("bridge0"), interface("utun3")])?.name == "utun3")
        #expect(PrimaryInterface.choose(from: [interface("lo0", loopback: true), interface("en0", up: false)]) == nil)
        #expect(PrimaryInterface.choose(from: [interface("en0", ip: nil), interface("en1", ip: "169.254.1.1")]) == nil)
        #expect(PrimaryInterface.choose(from: []) == nil)
    }

    @Test func usageLevels() {
        #expect(UsageLevel.forUsage(0.5) == .normal)
        #expect(UsageLevel.forUsage(0.8) == .warning)
        #expect(UsageLevel.forUsage(0.95) == .critical)
        #expect(UsageLevel.forCharge(0.5) == .normal)
        #expect(UsageLevel.forCharge(0.2) == .warning)
        #expect(UsageLevel.forCharge(0.05) == .critical)
    }

    @Test func memoryPressureFromSysctl() {
        #expect(MemoryPressure(sysctlLevel: 1) == .normal)
        #expect(MemoryPressure(sysctlLevel: 2) == .warning)
        #expect(MemoryPressure(sysctlLevel: 4) == .critical)
        #expect(MemoryPressure(sysctlLevel: 99) == .normal)
    }

    @Test func batteryHealth() {
        #expect(BatteryHealth.maximumCapacityFraction(current: 5423, design: 6075) == 5423.0 / 6075.0)
        #expect(BatteryHealth.maximumCapacityFraction(current: 7000, design: 6075) == 1)
        #expect(BatteryHealth.maximumCapacityFraction(current: nil, design: 6075) == nil)
        #expect(BatteryHealth.maximumCapacityFraction(current: 100, design: 0) == nil)
    }

    @Test func rateGraphScalesToTheWindowPeak() {
        let points = [
            LoadHistory.Point(age: 3, value: 500_000), LoadHistory.Point(age: 2, value: 1_000_000),
            LoadHistory.Point(age: 1, value: 250_000),
        ]
        let scaled = RateGraph.normalized(points)
        #expect(scaled.map(\.value) == [0.5, 1.0, 0.25])
        #expect(scaled.map(\.age) == [3, 2, 1])
    }

    @Test func quietNetworkStaysFlatInsteadOfFillingTheGraph() {
        let points = [LoadHistory.Point(age: 1, value: 2_000), LoadHistory.Point(age: 0, value: 4_000)]
        let scaled = RateGraph.normalized(points)
        #expect(scaled.allSatisfy { $0.value < 0.05 })
    }

    @Test func emptyAndNegativeRatesAreHandled() {
        #expect(RateGraph.normalized([]).isEmpty)
        #expect(RateGraph.normalized([LoadHistory.Point(age: 0, value: -5)]).first?.value == 0)
    }
}
