import Foundation
import ZoomiesCore

struct SpeedSourceChoice: Identifiable, Equatable {
    let source: SpeedSourceKind
    let title: String

    var id: String { source.rawValue }
}

enum Localized {
    static func reason(for issue: RunnerIssue) -> String {
        switch issue {
        case .manifestTooLarge: String(localized: "manifest.json is larger than 64 KB")
        case .manifestInvalid: String(localized: "manifest.json is not valid")
        case .invalidID(let id): String(localized: "Invalid id “\(id)”")
        case .speedFactorOutOfRange: String(localized: "speedFactor must be between 0.25 and 4")
        case .frameCount(let count): String(localized: "Needs 2–32 frames, found \(count)")
        case .frameName(let name): String(localized: "Frame “\(name)” has no number in its name")
        case .duplicateFrameNumber(let number): String(localized: "Two frames share the number \(number)")
        case .frameTooLarge(let name): String(localized: "“\(name)” is larger than 64 KB")
        case .totalTooLarge: String(localized: "Frames total more than 100 KB")
        case .notPNG(let name): String(localized: "“\(name)” is not a PNG")
        case .badHeight(let file, let height):
            height == RunnerLimits.frameHeight1x || file.lowercased().hasSuffix("@1x.png")
                ? String(localized: "“\(file)” must be 18 px tall") : String(localized: "“\(file)” must be 36 px tall")
        case .badWidth(let file, _): String(localized: "“\(file)” must be 10–100 px wide")
        case .sizeMismatch(let name): String(localized: "“\(name)” differs in size from the other frames")
        case .idleFrameCount(let count): String(localized: "Needs 1–8 idle frames, found \(count)")
        case .variantMismatch: String(localized: "The @1x frames do not match the main frames")
        }
    }

    static func reason(for failure: [RunnerIssue]) -> String {
        failure.first.map(reason(for:)) ?? String(localized: "Cannot load this runner")
    }

    static func reason(for error: MetricsFileError) -> String {
        switch error {
        case .tooLarge: String(localized: "File is larger than 64 KB")
        case .unreadable: String(localized: "Cannot read file")
        case .invalidJSON: String(localized: "Invalid JSON")
        case .unsupportedSchema(let version): String(localized: "Unsupported schema version \(version)")
        case .invalidField(let field): String(localized: "Invalid field “\(field)”")
        case .tooManyMetrics: String(localized: "More than 20 metrics in total")
        case .duplicateID(let id): String(localized: "Duplicate metric id “\(id)”")
        }
    }

    static func speedSources(metrics: [CustomMetric], limits: [LimitAccount]) -> [SpeedSourceChoice] {
        var sources = [
            SpeedSourceChoice(source: .cpu, title: sourceName(.cpu, metrics: metrics)),
            SpeedSourceChoice(source: .memory, title: sourceName(.memory, metrics: metrics)),
        ]
        for metric in metrics where metric.max != nil {
            sources.append(SpeedSourceChoice(source: .custom(id: metric.id), title: metric.title))
        }
        for account in limits {
            sources.append(SpeedSourceChoice(source: .limit(id: account.id), title: limitSourceName(account.name)))
        }
        return sources
    }

    static func limitSourceName(_ name: String) -> String {
        String(localized: "Limit: \(name)")
    }

    static func sourceName(
        _ source: SpeedSourceKind, metrics: [CustomMetric], limits: [LimitAccount] = []
    ) -> String {
        switch source {
        case .cpu: String(localized: "CPU")
        case .memory: String(localized: "Memory")
        case .custom(let id): metrics.first { $0.id == id }?.title ?? id
        case .limit(let id): limitSourceName(limits.first { $0.id == id }?.name ?? id)
        }
    }

    static func runnerName(_ entry: RunnerEntry) -> String {
        let languages = Bundle.main.preferredLocalizations + Locale.preferredLanguages
        return entry.displayName(languages: languages)
    }
}
