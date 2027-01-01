import Foundation

public struct SpeedRange: Sendable, Equatable {
    public static let referenceFrames = 8.0
    public static let defaultSlow = 0.25
    public static let defaultFast = 1.0 / 24.0
    public static let legacySlow = 0.2
    public static let legacyFast = 0.025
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

    public var slowCyclesPerSecond: Double { 1 / (slowInterval * Self.referenceFrames) }
    public var fastCyclesPerSecond: Double { 1 / (fastInterval * Self.referenceFrames) }

    private static func clamp(_ value: Double, to bounds: ClosedRange<Double>, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, bounds.lowerBound), bounds.upperBound)
    }
}

public enum FrameTiming {
    public static let speedFactorBounds: ClosedRange<Double> = 0.25...4.0

    public static func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return value == .infinity ? 1 : 0 }
        return min(max(value, 0), 1)
    }

    public static func clampSpeedFactor(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(max(value, speedFactorBounds.lowerBound), speedFactorBounds.upperBound)
    }
}

public enum FrameRateLimits {
    public static let maxFPS = 40.0
    public static let lowPowerFPS = 10.0
    public static let quantizationStep = 1.04

    public static func minimumInterval(lowPowerMode: Bool) -> Double {
        1 / (lowPowerMode ? lowPowerFPS : maxFPS)
    }

    public static func clamp(interval: Double, lowPowerMode: Bool) -> Double {
        max(interval, minimumInterval(lowPowerMode: lowPowerMode))
    }

    public static func quantized(_ interval: Double) -> Double {
        guard interval.isFinite, interval > 0 else { return 1 }
        let level = (log(interval) / log(quantizationStep)).rounded()
        return pow(quantizationStep, level)
    }
}

public enum TempoCurve {
    public static let exponent = 0.4
    public static let idleEnterLoad = 0.02
    public static let idleExitLoad = 0.03

    public static func progress(load: Double) -> Double {
        let floor = pow(idleExitLoad, exponent)
        let value = (pow(FrameTiming.clampUnit(load), exponent) - floor) / (1 - floor)
        return min(max(value, 0), 1)
    }

    public static func cyclesPerSecond(load: Double, range: SpeedRange, speedFactor: Double) -> Double {
        let slow = range.slowCyclesPerSecond
        let fast = max(range.fastCyclesPerSecond, slow)
        let base = slow * pow(fast / slow, progress(load: load))
        return base * FrameTiming.clampSpeedFactor(speedFactor)
    }
}

public struct RunnerPlayback: Sendable, Equatable {
    public enum Mode: Sendable, Equatable { case idle, running }

    public static let timeConstant = 0.35
    public static let maxStep = 0.5
    public static let idleSwapInterval = 1.2
    public static let startupInterval = 0.25

    public private(set) var mode: Mode
    public private(set) var rate = 0.0
    public private(set) var phase = 0.0
    public private(set) var idleClock = 0.0

    public init(mode: Mode = .idle) {
        self.mode = mode
    }

    public mutating func advance(
        by elapsed: Double, load: Double, range: SpeedRange, speedFactor: Double, hasIdleFrames: Bool
    ) {
        let step = min(max(elapsed.isFinite ? elapsed : 0, 0), Self.maxStep)
        let clamped = FrameTiming.clampUnit(load)
        switch mode {
        case .idle where !hasIdleFrames || clamped >= TempoCurve.idleExitLoad:
            mode = .running
        case .running where hasIdleFrames && clamped < TempoCurve.idleEnterLoad:
            mode = .idle
            rate = 0
            idleClock = 0
        default:
            break
        }
        guard mode == .running else {
            idleClock += step
            return
        }
        let target = TempoCurve.cyclesPerSecond(load: clamped, range: range, speedFactor: speedFactor)
        rate += (target - rate) * (1 - exp(-step / Self.timeConstant))
        phase += rate * step
        phase -= phase.rounded(.down)
    }

    public func runFrame(count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(Int(phase * Double(count)), count - 1)
    }

    public func idleFrame(count: Int) -> Int {
        guard count > 0 else { return 0 }
        return Int(idleClock / Self.idleSwapInterval) % count
    }

    public func interval(frameCount: Int, lowPowerMode: Bool) -> Double {
        switch mode {
        case .idle:
            return Self.idleSwapInterval
        case .running:
            guard frameCount > 0, rate > 0.001 else { return Self.startupInterval }
            let period = 1 / (rate * Double(frameCount))
            return min(FrameRateLimits.clamp(interval: period, lowPowerMode: lowPowerMode), Self.startupInterval)
        }
    }
}

public enum RunnerFrame: Sendable, Equatable {
    case run(Int)
    case idle(Int)
}

public enum AnimationPlan: Sendable, Equatable {
    case stopped
    case polling(interval: Double)
    case animating(interval: Double)
}

public struct AnimationConditions: Sendable, Equatable {
    public var runFrames = 0
    public var idleFrames = 0
    public var pollInterval = 0.0
    public var paused = false
    public var reduceMotion = false
    public var lowPowerMode = false

    public init() {}

    public func plan(for playback: RunnerPlayback) -> AnimationPlan {
        if paused { return .stopped }
        if reduceMotion { return pollInterval > 0 ? .polling(interval: pollInterval) : .stopped }
        if runFrames < 2 && pollInterval == 0 { return .stopped }
        var interval = playback.interval(frameCount: runFrames, lowPowerMode: lowPowerMode)
        if playback.mode == .idle, pollInterval > 0 { interval = min(interval, pollInterval) }
        return .animating(interval: FrameRateLimits.quantized(interval))
    }

    public func frame(for playback: RunnerPlayback) -> RunnerFrame? {
        if !reduceMotion, playback.mode == .running, runFrames > 0 {
            return .run(playback.runFrame(count: runFrames))
        }
        if idleFrames > 0 { return .idle(reduceMotion ? 0 : playback.idleFrame(count: idleFrames)) }
        return runFrames > 0 ? .run(0) : nil
    }
}
