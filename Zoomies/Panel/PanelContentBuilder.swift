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
        guard let bytesPerSecond, bytesPerSecond >= 0, let bytes = Int64(exactly: bytesPerSecond.rounded()) else {
            return unknown
        }
        let text = bytes.formatted(.byteCount(style: .file))
        return String(localized: "\(text)/s")
    }

    static func cpu(_ snapshot: PanelSnapshot) -> PanelContent {
        let breakdown = snapshot.cpu
        return PanelContent(
            symbol: "cpu", title: String(localized: "Processor"),
            value: breakdown.map { percent($0.busy) } ?? unknown,
            graph: .processor(snapshot.cpuHistory, PanelTint(UsageLevel.forUsage(breakdown?.busy ?? 0))),
            rows: [
                PanelRow(label: String(localized: "System"), value: breakdown.map { percent($0.system) } ?? unknown),
                PanelRow(label: String(localized: "User"), value: breakdown.map { percent($0.user) } ?? unknown),
                PanelRow(label: String(localized: "Free"), value: breakdown.map { percent($0.idle) } ?? unknown),
            ],
            details: processRows(snapshot.processes))
    }

    private static func processRows(_ processes: [TopProcess]) -> [PanelRow] {
        let heading = PanelRow(
            label: String(localized: "Top processes"), value: String(localized: "Share of the whole Mac"),
            dimmed: true, emphasized: true)
        return [heading]
            + (0..<TopProcessTracker.limit).map { index in
                guard index < processes.count else { return PanelRow(label: unknown, value: "", dimmed: true) }
                return PanelRow(label: processes[index].name, value: percent(processes[index].fraction))
            }
    }

    static func memory(_ snapshot: PanelSnapshot) -> PanelContent {
        guard let memory = snapshot.memory else {
            return PanelContent(
                symbol: "memorychip", title: String(localized: "Memory"), value: unknown, rows: [])
        }
        let pressure: String
        switch memory.pressure {
        case .normal: pressure = String(localized: "Normal")
        case .warning: pressure = String(localized: "Warning")
        case .critical: pressure = String(localized: "Critical")
        }
        return PanelContent(
            symbol: "memorychip", title: String(localized: "Memory"), value: percent(memory.fraction),
            graph: .usage(memory.fraction, PanelTint(memory.pressure)),
            rows: [
                PanelRow(label: String(localized: "Memory pressure"), value: pressure),
                PanelRow(label: String(localized: "App memory"), value: memoryBytes(memory.app)),
                PanelRow(label: String(localized: "Wired"), value: memoryBytes(memory.wired)),
                PanelRow(label: String(localized: "Compressed"), value: memoryBytes(memory.compressed)),
            ])
    }

    static func storage(_ snapshot: PanelSnapshot) -> PanelContent {
        guard let storage = snapshot.storage else {
            return PanelContent(
                symbol: "internaldrive", title: String(localized: "Storage"), value: unknown, rows: [])
        }
        let used = storage.used.formatted(.byteCount(style: .file))
        let total = storage.total.formatted(.byteCount(style: .file))
        return PanelContent(
            symbol: "internaldrive", title: String(localized: "Storage"), value: percent(storage.fraction),
            graph: .usage(storage.fraction, PanelTint(UsageLevel.forUsage(storage.fraction))),
            rows: [PanelRow(label: String(localized: "Used"), value: String(localized: "\(used) of \(total)"))])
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
            value: percent(fraction), graph: .usage(fraction, tint), rows: rows)
    }

    static func network(_ snapshot: PanelSnapshot) -> PanelContent {
        guard let network = snapshot.network else {
            return PanelContent(
                symbol: "network.slash", title: String(localized: "Network"), value: unknown,
                rows: [PanelRow(label: String(localized: "No connection"), value: "", dimmed: true)])
        }
        let kind: String
        switch network.kind {
        case .wifi: kind = String(localized: "Wi-Fi")
        case .ethernet: kind = String(localized: "Ethernet")
        case .other: kind = network.displayName
        }
        var rows = [
            PanelRow(label: String(localized: "Upload"), value: rate(network.rate?.upload)),
            PanelRow(label: String(localized: "Connection"), value: "\(kind) (\(network.interface))"),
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
        return PanelContent(
            symbol: "network", title: String(localized: "Network"), value: rate(network.rate?.download),
            graph: .download(RateGraph.normalized(snapshot.networkHistory)), rows: rows)
    }

    static func limits(_ accounts: [LimitAccount], now: Date) -> PanelContent? {
        guard !accounts.isEmpty else { return nil }
        let tightest = accounts.compactMap { $0.load(at: now) }.max()
        return PanelContent(
            symbol: "gauge.with.dots.needle.50percent", title: String(localized: "AI Limits"),
            value: tightest.map(percent) ?? unknown, rows: accounts.flatMap { limitRows($0, now: now) })
    }

    private static func limitRows(_ account: LimitAccount, now: Date) -> [PanelRow] {
        let stale = account.isStale(at: now)
        var status = ""
        if account.problem == .toolMissing {
            status =
                account.provider == .codex
                ? String(localized: "Codex app not found") : String(localized: "Claude Code not found")
        } else if account.problem == .unavailable {
            status = String(localized: "Could not read limits")
        } else if stale, let updatedAt = account.updatedAt {
            status = String(localized: "Updated \(span(now.timeIntervalSince(updatedAt))) ago")
        } else if account.windows.isEmpty {
            status = String(localized: "Loading…")
        }
        let title = [account.name, account.plan?.capitalized].compactMap { $0 }.joined(separator: " · ")
        let heading = PanelRow(label: title, value: status, dimmed: true, emphasized: true)
        return [heading]
            + account.windows.map { window in
                let label = String(localized: "\(span(Double(window.minutes) * 60)) window")
                guard let used = window.usedFraction(at: now) else {
                    return PanelRow(
                        label: label, value: String(localized: "Reset, waiting for data"), dimmed: true, progress: 0)
                }
                var value = percent(used)
                if let resetsAt = window.resetsAt {
                    value = String(localized: "\(value) · resets in \(span(resetsAt.timeIntervalSince(now)))")
                }
                return PanelRow(
                    label: label, value: value, dimmed: stale, progress: used,
                    progressTint: PanelTint(UsageLevel.forUsage(used)))
            }
    }

    private static func span(_ seconds: Double) -> String {
        Duration.seconds(max(seconds, 60).rounded()).formatted(
            .units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))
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
            symbol: "chart.bar.xaxis", title: String(localized: "My Metrics"), value: "", rows: rows,
            buttonTitle: buttonTitle)
    }
}
