import Foundation
import Testing

@testable import ZoomiesCore

private func parse(_ json: String) -> Result<[CustomMetric], MetricsFileError> {
    MetricsFileParser.parse(Data(json.utf8))
}

private func file(_ metrics: String, version: Int = 1) -> String {
    #"{"schemaVersion":\#(version),"metrics":[\#(metrics)]}"#
}

private let full = """
    {"id":"claude-limit","title":"Claude Code limit","value":42,"max":100,"unit":"%",
     "level":"warning","updatedAt":"2026-12-21T12:00:00+05:00","ttl":600}
    """

@Suite struct MetricsTests {
    @Test func parsesFullMetric() throws {
        let metrics = try parse(file(full)).get()
        let metric = try #require(metrics.first)
        #expect(metric.id == "claude-limit")
        #expect(metric.value == .number(42))
        #expect(metric.max == 100)
        #expect(metric.level == .warning)
        #expect(metric.ttl == 600)
        #expect(metric.updatedAt == Date(timeIntervalSince1970: 1_797_836_400))
        #expect(metric.loadFraction == 0.42)
    }

    @Test func minimalMetricAndTextValue() throws {
        let metrics = try parse(file(#"{"id":"a","title":"A","value":"ok"}"#)).get()
        #expect(metrics[0].value == .text("ok"))
        #expect(metrics[0].level == .normal)
        #expect(metrics[0].loadFraction == nil)
        #expect(metrics[0].displayValue(locale: Locale(identifier: "en_US")) == "ok")
    }

    @Test func fractionalSecondsDate() throws {
        let metrics = try parse(file(#"{"id":"a","title":"A","value":1,"updatedAt":"2026-12-21T12:00:00.250Z"}"#)).get()
        #expect(metrics[0].updatedAt != nil)
        #expect(MetricsFileParser.parseDate("yesterday") == nil)
    }

    @Test func rejectsBrokenFiles() {
        #expect(parse("{not json") == .failure(.invalidJSON))
        #expect(parse("") == .failure(.invalidJSON))
        #expect(parse("[]") == .failure(.invalidField("$")))
        #expect(parse(file("", version: 2)) == .failure(.unsupportedSchema(2)))
        #expect(parse(#"{"metrics":[]}"#) == .failure(.invalidField("schemaVersion")))
        #expect(parse(#"{"schemaVersion":1}"#) == .failure(.invalidField("metrics")))
        #expect(parse(file(#"{"id":"a","title":"A"}"#)) == .failure(.invalidField("metrics.0.value")))
        #expect(parse(file(#"{"id":"a","title":"A","value":[1]}"#)) == .failure(.invalidField("metrics.0.value")))
        #expect(
            parse(file(#"{"id":"a","title":"A","value":1,"level":"loud"}"#))
                == .failure(.invalidField("metrics.0.level")))
    }

    @Test func fieldValidation() {
        func field(_ extra: String, id: String = "a", title: String = "A") -> Result<[CustomMetric], MetricsFileError> {
            parse(file(#"{"id":"\#(id)","title":"\#(title)","value":1\#(extra)}"#))
        }
        #expect(field("", id: "Bad_ID") == .failure(.invalidField("metrics.0.id")))
        #expect(field("", id: String(repeating: "a", count: 33)) == .failure(.invalidField("metrics.0.id")))
        #expect(field("", title: "") == .failure(.invalidField("metrics.0.title")))
        #expect(field("", title: String(repeating: "t", count: 41)) == .failure(.invalidField("metrics.0.title")))
        #expect(field(#","unit":"123456789""#) == .failure(.invalidField("metrics.0.unit")))
        #expect(field(#","max":0"#) == .failure(.invalidField("metrics.0.max")))
        #expect(field(#","ttl":-1"#) == .failure(.invalidField("metrics.0.ttl")))
        #expect(field(#","updatedAt":"soon""#) == .failure(.invalidField("metrics.0.updatedAt")))
    }

    @Test func limits() {
        let big = Data(repeating: 0x20, count: MetricLimits.maxFileBytes + 1)
        #expect(MetricsFileParser.parse(big) == .failure(.tooLarge))
        let many = (0..<21).map { #"{"id":"m\#($0)","title":"M","value":1}"# }.joined(separator: ",")
        #expect(parse(file(many)) == .failure(.tooManyMetrics))
        let dup = #"{"id":"a","title":"A","value":1},{"id":"a","title":"B","value":2}"#
        #expect(parse(file(dup)) == .failure(.duplicateID("a")))
    }

    @Test func stalenessByTTL() {
        let updated = Date(timeIntervalSince1970: 1000)
        let metric = CustomMetric(id: "a", title: "A", value: .number(1), updatedAt: updated, ttl: 60)
        #expect(!metric.isStale(at: Date(timeIntervalSince1970: 1060)))
        #expect(metric.isStale(at: Date(timeIntervalSince1970: 1061)))
        var noTTL = metric
        noTTL.ttl = nil
        #expect(!noTTL.isStale(at: .distantFuture))
        var noDate = metric
        noDate.updatedAt = nil
        #expect(!noDate.isStale(at: .distantFuture))
    }

    @Test func loadFractionBounds() {
        func fraction(_ value: Double, max: Double?) -> Double? {
            CustomMetric(id: "a", title: "A", value: .number(value), max: max).loadFraction
        }
        #expect(fraction(150, max: 100) == 1)
        #expect(fraction(-5, max: 100) == 0)
        #expect(fraction(5, max: nil) == nil)
        #expect(fraction(5, max: 0) == nil)
    }

    @Test func displayValueFormatting() {
        let us = Locale(identifier: "en_US")
        let ru = Locale(identifier: "ru_RU")
        func metric(_ value: MetricValue, unit: String?) -> CustomMetric {
            CustomMetric(id: "a", title: "A", value: value, unit: unit)
        }
        #expect(metric(.number(42), unit: "%").displayValue(locale: us) == "42%")
        #expect(metric(.number(3.14159), unit: "GB").displayValue(locale: us) == "3.14 GB")
        #expect(metric(.number(3.5), unit: nil).displayValue(locale: ru) == "3,5")
        #expect(metric(.text("fine"), unit: "").displayValue(locale: us) == "fine")
        #expect(metric(.number(21), unit: "°C").displayValue(locale: us) == "21°C")
    }

    @Test func aggregationMergesSortsAndReportsDuplicates() {
        func metric(_ id: String) -> CustomMetric { CustomMetric(id: id, title: id, value: .number(1)) }
        let entries = [
            MetricsFileEntry(name: "b.json", metrics: [metric("x"), metric("z")]),
            MetricsFileEntry(name: "a.json", metrics: [metric("x"), metric("y")]),
            MetricsFileEntry(name: "c.json", metrics: [], error: .invalidJSON),
        ]
        let snapshot = MetricsAggregator.merge(entries)
        #expect(snapshot.metrics.map(\.id) == ["x", "y", "z"])
        #expect(snapshot.issues.contains(MetricsIssue(file: "b.json", error: .duplicateID("x"))))
        #expect(snapshot.issues.contains(MetricsIssue(file: "c.json", error: .invalidJSON)))
    }

    @Test func aggregationEnforcesGlobalLimit() {
        let first = (0..<15).map { CustomMetric(id: "a\($0)", title: "A", value: .number(1)) }
        let second = (0..<15).map { CustomMetric(id: "b\($0)", title: "B", value: .number(1)) }
        let snapshot = MetricsAggregator.merge([
            MetricsFileEntry(name: "1.json", metrics: first),
            MetricsFileEntry(name: "2.json", metrics: second),
        ])
        #expect(snapshot.metrics.count == MetricLimits.maxMetrics)
        #expect(snapshot.issues == [MetricsIssue(file: "2.json", error: .tooManyMetrics)])
    }

    @Test func fileErrorCodesAreStableIdentifiers() {
        let all: [MetricsFileError] = [
            .tooLarge, .unreadable, .invalidJSON, .unsupportedSchema(2), .invalidField("x"), .tooManyMetrics,
            .duplicateID("a"),
        ]
        let codes = all.map(\.code)
        #expect(Set(codes).count == all.count)
        #expect(codes.allSatisfy { !$0.contains("(") && !$0.contains("MetricsFileError") })
    }
}
