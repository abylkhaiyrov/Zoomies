import Foundation
import ZoomiesCore

enum PanelContentBuilder {
    private static let unknown = "–"

    private static func percent(_ fraction: Double) -> String {
        FrameTiming.clampUnit(fraction).formatted(.percent.precision(.fractionLength(0)))
    }

    private static func memoryBytes(_ bytes: UInt64) -> String {
        Int64(clamping: bytes).formatted(.byteCount(style: .memory))
    }

    private static func rate(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond else { return unknown }
        let text = Int64(bytesPerSecond.rounded()).formatted(.byteCount(style: .file))
        return String(localized: "\(text)/s")
    }

    static func cpu(_ snapshot: PanelSnapshot) -> PanelContent {
        let breakdown = snapshot.cpu
        return PanelContent(
            symbol: "cpu", title: String(localized: "Processor"),
            value: breakdown.map { percent($0.busy) } ?? unknown,
            bar: breakdown.map { PanelBar(fraction: $0.busy, tint: PanelTint(UsageLevel.forUsage($0.busy))) },
            rows: [
                PanelRow(label: String(localized: "System"), value: breakdown.map { percent($0.system) } ?? unknown),
                PanelRow(label: String(localized: "User"), value: breakdown.map { percent($0.user) } ?? unknown),
                PanelRow(label: String(localized: "Free"), value: breakdown.map { percent($0.idle) } ?? unknown),
            ],
            history: snapshot.cpuHistory)
    }

    static func memory(_ snapshot: PanelSnapshot) -> PanelContent {
        guard let memory = snapshot.memory else {
            return PanelContent(
                symbol: "memorychip", title: String(localized: "Memory"), value: unknown, bar: nil, rows: [],
                history: nil)
        }
        let pressure: String
        switch memory.pressure {
        case .normal: pressure = String(localized: "Normal")
        case .warning: pressure = String(localized: "Warning")
        case .critical: pressure = String(localized: "Critical")
        }
        return PanelContent(
            symbol: "memorychip", title: String(localized: "Memory"), value: percent(memory.fraction),
            bar: PanelBar(fraction: memory.fraction, tint: PanelTint(memory.pressure)),
            rows: [
                PanelRow(label: String(localized: "Memory pressure"), value: pressure),
                PanelRow(label: String(localized: "App memory"), value: memoryBytes(memory.app)),
                PanelRow(label: String(localized: "Wired"), value: memoryBytes(memory.wired)),
                PanelRow(label: String(localized: "Compressed"), value: memoryBytes(memory.compressed)),
            ], history: nil)
    }

    static func storage(_ snapshot: PanelSnapshot) -> PanelContent {
        guard let storage = snapshot.storage else {
            return PanelContent(
                symbol: "internaldrive", title: String(localized: "Storage"), value: unknown, bar: nil, rows: [],
                history: nil)
        }
        let used = storage.used.formatted(.byteCount(style: .file))
        let total = storage.total.formatted(.byteCount(style: .file))
        return PanelContent(
            symbol: "internaldrive", title: String(localized: "Storage"), value: percent(storage.fraction),
            bar: PanelBar(fraction: storage.fraction, tint: PanelTint(UsageLevel.forUsage(storage.fraction))),
            rows: [PanelRow(label: String(localized: "Used"), value: String(localized: "\(used) of \(total)"))],
            history: nil)
    }

    static func battery(_ snapshot: PanelSnapshot) -> PanelContent? {
        guard let battery = snapshot.battery else { return nil }
        let fraction = Double(battery.info.percent) / 100
        let status: String
        let charging: Bool
        switch battery.info.state {
        case .charging:
            status = String(localized: "Charging")
            charging = true
        case .charged:
            status = String(localized: "Charged")
            charging = false
        case .onBattery:
            status = String(localized: "Discharging")
            charging = false
        case .pluggedIn:
            status = String(localized: "Not charging")
            charging = false
        }
        let onAdapter = battery.details?.externalConnected ?? (battery.info.state != .onBattery)
        var rows = [
            PanelRow(label: String(localized: "Status"), value: status),
            PanelRow(
                label: String(localized: "Power source"),
                value: onAdapter ? String(localized: "Power adapter") : String(localized: "Battery")),
        ]
        if let capacity = battery.details?.maximumCapacity {
            rows.append(PanelRow(label: String(localized: "Maximum capacity"), value: percent(capacity)))
        }
        if let cycles = battery.details?.cycleCount {
            rows.append(PanelRow(label: String(localized: "Cycles"), value: cycles.formatted()))
        }
        if let celsius = battery.details?.temperatureCelsius {
            let text = Measurement(value: celsius, unit: UnitTemperature.celsius)
                .formatted(
                    .measurement(
                        width: .abbreviated, usage: .asProvided,
                        numberFormatStyle: .number.precision(.fractionLength(0))))
            rows.append(PanelRow(label: String(localized: "Temperature"), value: text))
        }
        let tint: PanelTint = charging ? .good : PanelTint(UsageLevel.forCharge(fraction))
        return PanelContent(
            symbol: charging ? "battery.100percent.bolt" : "battery.100percent", title: String(localized: "Battery"),
            value: percent(fraction), bar: PanelBar(fraction: fraction, tint: tint), rows: rows, history: nil)
    }

    static func network(_ snapshot: PanelSnapshot) -> PanelContent {
        guard let network = snapshot.network else {
            return PanelContent(
                symbol: "network.slash", title: String(localized: "Network"), value: unknown, bar: nil,
                rows: [PanelRow(label: String(localized: "No connection"), value: "", dimmed: true)], history: nil)
        }
        let kind: String
        switch network.kind {
        case .wifi: kind = String(localized: "Wi-Fi")
        case .ethernet: kind = String(localized: "Ethernet")
        case .other: kind = network.displayName
        }
        var rows = [
            PanelRow(label: String(localized: "Connection"), value: kind),
            PanelRow(label: String(localized: "Interface"), value: network.interface),
            PanelRow(label: String(localized: "Local IP (router network)"), value: network.address),
        ]
        if let external = snapshot.externalIP {
            let text: String
            switch external {
            case .loading: text = unknown
            case .address(let address): text = address
            case .unavailable: text = String(localized: "unavailable")
            }
            rows.append(
                PanelRow(label: String(localized: "External IP"), value: text, dimmed: external == .unavailable))
        }
        rows.append(PanelRow(label: String(localized: "Upload"), value: rate(network.rate?.upload)))
        return PanelContent(
            symbol: "network", title: String(localized: "Network"), value: rate(network.rate?.download), bar: nil,
            rows: rows, history: RateGraph.normalized(snapshot.networkHistory))
    }

    static func metrics(_ snapshot: MetricsSnapshot, now: Date, sourceReset: Bool = false) -> PanelContent {
        var rows: [PanelRow] = snapshot.metrics.map { metric in
            let stale = metric.isStale(at: now)
            let value = metric.displayValue()
            let tint: PanelTint
            switch metric.level {
            case .normal: tint = .good
            case .warning: tint = .warning
            case .critical: tint = .critical
            }
            return PanelRow(
                label: metric.title, value: stale ? String(localized: "\(value) (stale)") : value,
                indicator: stale ? nil : tint, dimmed: stale)
        }
        if sourceReset {
            rows.insert(
                PanelRow(
                    label: String(localized: "Speed source reset to CPU: its metric is gone"), value: "", dimmed: true),
                at: 0)
        }
        var buttonTitle: String?
        if snapshot.metrics.isEmpty {
            rows.append(PanelRow(label: String(localized: "No custom metrics yet"), value: "", dimmed: true))
            buttonTitle = String(localized: "How to add a metric")
        }
        return PanelContent(
            symbol: "chart.bar.xaxis", title: String(localized: "My Metrics"), value: "", bar: nil, rows: rows,
            history: nil, buttonTitle: buttonTitle)
    }
}
