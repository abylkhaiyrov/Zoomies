import AppKit
import ZoomiesCore

enum PanelTint: Equatable {
    case accent, warning, critical, good

    var color: NSColor {
        switch self {
        case .accent: .controlAccentColor
        case .warning: .systemOrange
        case .critical: .systemRed
        case .good: .systemGreen
        }
    }

    init(_ pressure: MemoryPressure) {
        switch pressure {
        case .normal: self = .accent
        case .warning: self = .warning
        case .critical: self = .critical
        }
    }

    init(_ level: UsageLevel) {
        switch level {
        case .normal: self = .accent
        case .warning: self = .warning
        case .critical: self = .critical
        }
    }
}

enum PanelGraph: Equatable {
    case none
    case processor([LoadHistory.Point], PanelTint)
    case usage(Double, PanelTint)
    case download([LoadHistory.Point])
}

struct PanelRow: Equatable {
    var label: String
    var value: String
    var indicator: PanelTint?
    var dimmed = false
    var progress: Double?
    var progressTint: PanelTint = .accent
    var emphasized = false
}

struct PanelContent: Equatable {
    var symbol: String
    var title: String
    var value: String
    var graph: PanelGraph = .none
    var rows: [PanelRow]
    var details: [PanelRow] = []
    var buttonTitle: String?
}

struct BatteryPanel: Equatable {
    var info: BatteryInfo
    var details: BatteryDetails?
}

struct PanelSnapshot: Equatable {
    var cpu: CPUBreakdown?
    var cpuHistory: [LoadHistory.Point]
    var processes: [TopProcess] = []
    var memory: MemoryStats?
    var storage: StorageStats?
    var battery: BatteryPanel?
    var network: NetworkStats?
    var externalIP: ExternalIPState?
    var networkHistory: [LoadHistory.Point] = []
}
