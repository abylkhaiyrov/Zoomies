/// Why animation and polling are paused. Any reason pauses; all must clear to resume.
public struct PauseReasons: OptionSet, Sendable, Equatable, CustomStringConvertible {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let systemSleep = PauseReasons(rawValue: 1 << 0)
    public static let displaySleep = PauseReasons(rawValue: 1 << 1)
    public static let screenLocked = PauseReasons(rawValue: 1 << 2)

    public var isPaused: Bool { !isEmpty }

    /// Names of the active reasons, e.g. `displaySleep, screenLocked`; `none` when empty.
    public var description: String {
        let names: [(PauseReasons, String)] = [
            (.systemSleep, "systemSleep"), (.displaySleep, "displaySleep"), (.screenLocked, "screenLocked"),
        ]
        let active = names.filter { contains($0.0) }.map(\.1)
        return active.isEmpty ? "none" : active.joined(separator: ", ")
    }

    /// Sets or clears one reason. Returns `true` if the set of reasons changed.
    @discardableResult
    public mutating func update(_ reason: PauseReasons, active: Bool) -> Bool {
        let before = self
        if active { insert(reason) } else { remove(reason) }
        return self != before
    }
}
