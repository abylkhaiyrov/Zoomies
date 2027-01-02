package tempo

import "math"

const (
	ReferenceFrames     = 8.0
	DefaultSlowInterval = 0.25
	DefaultFastInterval = 1.0 / 24.0
	MinAllowedInterval  = 0.01
	MaxAllowedInterval  = 1.0
	MinSpeedFactor      = 0.25
	MaxSpeedFactor      = 4.0
	MaxFPS              = 40.0
	LowPowerFPS         = 10.0
	QuantizationStep    = 1.04
	CurveExponent       = 0.4
	IdleEnterLoad       = 0.02
	IdleExitLoad        = 0.03
)

type SpeedRange struct {
	SlowInterval float64
	FastInterval float64
}

func DefaultSpeedRange() SpeedRange {
	return NewSpeedRange(DefaultSlowInterval, DefaultFastInterval)
}

func NewSpeedRange(slow, fast float64) SpeedRange {
	slow = clampInterval(slow, DefaultSlowInterval)
	fast = clampInterval(fast, DefaultFastInterval)
	return SpeedRange{SlowInterval: slow, FastInterval: math.Min(fast, slow)}
}

func clampInterval(value, fallback float64) float64 {
	if math.IsNaN(value) || math.IsInf(value, 0) {
		return fallback
	}
	return math.Min(math.Max(value, MinAllowedInterval), MaxAllowedInterval)
}

func (r SpeedRange) SlowCyclesPerSecond() float64 { return 1 / (r.SlowInterval * ReferenceFrames) }

func (r SpeedRange) FastCyclesPerSecond() float64 { return 1 / (r.FastInterval * ReferenceFrames) }

func ClampUnit(value float64) float64 {
	if math.IsNaN(value) {
		return 0
	}
	return math.Min(math.Max(value, 0), 1)
}

func ClampSpeedFactor(value float64) float64 {
	if math.IsNaN(value) || math.IsInf(value, 0) {
		return 1
	}
	return math.Min(math.Max(value, MinSpeedFactor), MaxSpeedFactor)
}

func MinimumInterval(lowPower bool) float64 {
	if lowPower {
		return 1 / LowPowerFPS
	}
	return 1 / MaxFPS
}

func LimitInterval(interval float64, lowPower bool) float64 {
	return math.Max(interval, MinimumInterval(lowPower))
}

func Quantized(interval float64) float64 {
	if math.IsNaN(interval) || math.IsInf(interval, 0) || interval <= 0 {
		return 1
	}
	level := math.Round(math.Log(interval) / math.Log(QuantizationStep))
	return math.Pow(QuantizationStep, level)
}

func Progress(load float64) float64 {
	floor := math.Pow(IdleExitLoad, CurveExponent)
	value := (math.Pow(ClampUnit(load), CurveExponent) - floor) / (1 - floor)
	return math.Min(math.Max(value, 0), 1)
}

func CyclesPerSecond(load float64, speeds SpeedRange, speedFactor float64) float64 {
	slow := speeds.SlowCyclesPerSecond()
	fast := math.Max(speeds.FastCyclesPerSecond(), slow)
	base := slow * math.Pow(fast/slow, Progress(load))
	return base * ClampSpeedFactor(speedFactor)
}
