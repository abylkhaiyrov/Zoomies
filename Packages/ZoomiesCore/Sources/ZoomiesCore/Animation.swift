import Foundation

public struct SpeedRange: Sendable, Equatable {
    public static let defaultSlow = 0.2
    public static let defaultFast = 0.025
    public static let allowedBounds: ClosedRange<Double> = 0.01...1.0

    public let slowInterval: Double
    public let fastInterval: Double

    public init(slowInterval: Double = defaultSlow, fastInterval: Double = defaultFast) {
        let bounds = Self.allowedBounds
        let slow = Self.clamp(slowInterval, to: bounds, fallback: Self.defaultSlow)
        let fast = Self.clamp(fastInterval, to: bounds, fallback: Self.defaultFast)
        self.slowInterval = slow
        self.fastInterval = min(fast, slow)
    }

    private static func clamp(_ value: Double, to bounds: ClosedRange<Double>, fallback: Double)
        -> Double
    {
        guard value.isFinite else { return fallback }
        return min(max(value, bounds.lowerBound), bounds.upperBound)
    }
}

public enum FrameTiming {
    public static let speedFactorBounds: ClosedRange<Double> = 0.25...4.0

    public static func targetInterval(load: Double, range: SpeedRange, speedFactor: Double = 1)
        -> Double
    {
        let clamped = clampUnit(load)
        let base = range.slowInterval + (range.fastInterval - range.slowInterval) * clamped
        let factor =
            speedFactor.isFinite
            ? min(max(speedFactor, speedFactorBounds.lowerBound), speedFactorBounds.upperBound)
            : 1
        return base / factor
    }

    public static func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return value == .infinity ? 1 : 0 }
        return min(max(value, 0), 1)
    }
}

public enum FrameRateLimits {
    public static let maxFPS = 40.0
    public static let lowPowerFPS = 10.0
    public static let idleFPS = 5.0
    public static let idleLoadThreshold = 0.05

    public static func minimumInterval(load: Double, lowPowerMode: Bool) -> Double {
        var fps = maxFPS
        if lowPowerMode { fps = min(fps, lowPowerFPS) }
        if load < idleLoadThreshold { fps = min(fps, idleFPS) }
        return 1 / fps
    }

    public static func clamp(interval: Double, load: Double, lowPowerMode: Bool) -> Double {
        max(interval, minimumInterval(load: load, lowPowerMode: lowPowerMode))
    }
}

public struct IntervalSmoother: Sendable, Equatable {
    public let timeConstant: Double
    public private(set) var value: Double

    public init(initial: Double, timeConstant: Double = 0.6) {
        self.value = initial
        self.timeConstant = max(timeConstant, 0.001)
    }

    @discardableResult
    public mutating func step(toward target: Double, elapsed: Double) -> Double {
        let alpha = 1 - exp(-max(elapsed, 0) / timeConstant)
        value += (target - value) * alpha
        return value
    }

    public mutating func reset(to newValue: Double) {
        value = newValue
    }
}
