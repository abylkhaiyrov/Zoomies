import Foundation
import IOKit.ps

struct BatteryInfo: Equatable {
    enum State { case charging, charged, onBattery, pluggedIn }
    var percent: Int
    var state: State
}

/// Keeps the latest battery state, refreshed by the system's power-source notification (no polling).
/// `info` is `nil` on Macs without a battery.
@MainActor
final class BatteryMonitor {
    private(set) var info: BatteryInfo?
    private var runLoopSource: CFRunLoopSource?

    func start() {
        refresh()
        guard runLoopSource == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource(
            { context in
                guard let context else { return }
                let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { monitor.refresh() }
            }, context
        )?.takeRetainedValue()
        guard let source else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        runLoopSource = source
    }

    func stop() {
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes) }
        runLoopSource = nil
    }

    func refresh() {
        info = Self.read()
    }

    private static func read() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in list {
            guard
                let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue()
                    as? [String: Any],
                description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let current = description[kIOPSCurrentCapacityKey] as? Int,
                let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0
            else { continue }
            let percent = min(max(Int((Double(current) / Double(maximum) * 100).rounded()), 0), 100)
            let onAC = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let state: BatteryInfo.State
            if description[kIOPSIsChargingKey] as? Bool == true {
                state = .charging
            } else if description[kIOPSIsChargedKey] as? Bool == true {
                state = .charged
            } else {
                state = onAC ? .pluggedIn : .onBattery
            }
            return BatteryInfo(percent: percent, state: state)
        }
        return nil
    }
}
