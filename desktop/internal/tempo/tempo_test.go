package tempo

import (
	"math"
	"testing"
)

func near(t *testing.T, got, want, tolerance float64) {
	t.Helper()
	if math.Abs(got-want) > tolerance {
		t.Errorf("got %v, want %v", got, want)
	}
}

func check(t *testing.T, ok bool, message string) {
	t.Helper()
	if !ok {
		t.Error(message)
	}
}

func TestDefaultRangeCyclesPerSecond(t *testing.T) {
	speeds := DefaultSpeedRange()
	near(t, speeds.SlowCyclesPerSecond(), 0.5, 1e-9)
	near(t, speeds.FastCyclesPerSecond(), 3.0, 1e-9)
}

func TestRangeIsSanitized(t *testing.T) {
	swapped := NewSpeedRange(0.05, 0.5)
	check(t, swapped.FastInterval == swapped.SlowInterval, "fast must not exceed slow")
	wild := NewSpeedRange(99, -1)
	check(t, wild.SlowInterval == 1.0 && wild.FastInterval == 0.01, "bounds")
	broken := NewSpeedRange(math.NaN(), math.Inf(1))
	check(t, broken.SlowInterval == DefaultSlowInterval, "slow fallback")
	check(t, broken.FastInterval == DefaultFastInterval, "fast fallback")
}

func TestClampingHelpers(t *testing.T) {
	check(t, ClampUnit(-1) == 0, "-1")
	check(t, ClampUnit(7) == 1, "7")
	check(t, ClampUnit(math.NaN()) == 0, "nan")
	check(t, ClampUnit(math.Inf(1)) == 1, "inf")
	check(t, ClampSpeedFactor(100) == 4, "100")
	check(t, ClampSpeedFactor(0) == 0.25, "0")
	check(t, ClampSpeedFactor(math.NaN()) == 1, "nan factor")
}

func TestTempoEndpoints(t *testing.T) {
	speeds := DefaultSpeedRange()
	near(t, CyclesPerSecond(0.03, speeds, 1), 0.5, 1e-9)
	near(t, CyclesPerSecond(1, speeds, 1), 3.0, 1e-9)
	near(t, CyclesPerSecond(1, speeds, 0.7), 2.1, 1e-9)
}

func TestTempoIsMonotonic(t *testing.T) {
	speeds := DefaultSpeedRange()
	previous := 0.0
	for percent := 3; percent <= 100; percent++ {
		value := CyclesPerSecond(float64(percent)/100, speeds, 1)
		check(t, value >= previous, "tempo decreased")
		previous = value
	}
}

func TestLowAndHighLoadSpansFeelAlike(t *testing.T) {
	speeds := DefaultSpeedRange()
	rate := func(percent float64) float64 { return CyclesPerSecond(percent/100, speeds, 1) }
	low := rate(20) / rate(5)
	high := rate(100) / rate(50)
	check(t, math.Abs(low-high)/high < 0.2, "spans differ")
	check(t, low > 1.4, "low span too flat")
}

func TestFrameRateLimits(t *testing.T) {
	check(t, MinimumInterval(false) == 0.025, "normal")
	check(t, MinimumInterval(true) == 0.1, "low power")
	check(t, LimitInterval(0.01, false) == 0.025, "clamp")
	check(t, LimitInterval(0.5, true) == 0.5, "keep")
}

func TestQuantizationStaysWithinOneStep(t *testing.T) {
	for i := 0; 0.02+float64(i)*0.013 <= 1.0; i++ {
		interval := 0.02 + float64(i)*0.013
		quantized := Quantized(interval)
		check(t, math.Max(quantized/interval, interval/quantized) <= QuantizationStep, "step")
	}
	check(t, Quantized(0) == 1, "zero")
	check(t, Quantized(math.NaN()) == 1, "nan")
}

func advance(p *Playback, elapsed, load float64, hasIdle bool) {
	p.Advance(elapsed, load, DefaultSpeedRange(), 1, hasIdle)
}

func TestStartsIdleAndWakesAboveThreshold(t *testing.T) {
	var p Playback
	check(t, p.Mode == Idle, "starts idle")
	advance(&p, 0.1, 0.01, true)
	check(t, p.Mode == Idle, "0.01")
	advance(&p, 0.1, 0.025, true)
	check(t, p.Mode == Idle, "0.025")
	advance(&p, 0.1, 0.03, true)
	check(t, p.Mode == Running, "0.03")
}

func TestHysteresisKeepsRunningUntilBelowEnterThreshold(t *testing.T) {
	p := Playback{Mode: Running}
	advance(&p, 0.1, 0.025, true)
	check(t, p.Mode == Running, "0.025")
	advance(&p, 0.1, 0.019, true)
	check(t, p.Mode == Idle && p.Rate == 0, "0.019")
}

func TestWithoutIdleFramesTheRunnerAlwaysRuns(t *testing.T) {
	var p Playback
	advance(&p, 0.1, 0, false)
	check(t, p.Mode == Running, "first")
	advance(&p, 0.1, 0, false)
	check(t, p.Mode == Running, "second")
}

func TestRateEasesInWithoutJumps(t *testing.T) {
	p := Playback{Mode: Running}
	previous := 0.0
	for range 200 {
		advance(&p, 0.04, 1, true)
		step := p.Rate - previous
		check(t, step >= 0 && step < 0.5, "jump")
		previous = p.Rate
	}
	near(t, p.Rate, 3.0, 0.01)
}

func TestRateFollowsALoadDropSmoothly(t *testing.T) {
	p := Playback{Mode: Running}
	for range 300 {
		advance(&p, 0.04, 1, true)
	}
	previous := p.Rate
	for range 50 {
		advance(&p, 0.04, 0.1, true)
		check(t, p.Rate <= previous && previous-p.Rate < 0.5, "jump")
		previous = p.Rate
	}
}

func TestPhaseWrapsAndFrameIndexStaysInRange(t *testing.T) {
	p := Playback{Mode: Running}
	seen := map[int]bool{}
	for range 2000 {
		advance(&p, 0.025, 0.8, true)
		check(t, p.Phase >= 0 && p.Phase < 1, "phase")
		frame := p.RunFrame(8)
		check(t, frame >= 0 && frame < 8, "frame")
		seen[frame] = true
	}
	check(t, len(seen) == 8, "all frames")
	check(t, p.RunFrame(0) == 0, "no frames")
}

func TestLargeGapsAreCapped(t *testing.T) {
	p := Playback{Mode: Running}
	advance(&p, 3600, 1, true)
	check(t, p.Rate < 2.5, "capped")
	advance(&p, -5, 1, true)
	advance(&p, math.NaN(), 1, true)
	check(t, !math.IsNaN(p.Phase) && !math.IsInf(p.Phase, 0), "finite")
}

func TestIdleFramesAlternateSlowly(t *testing.T) {
	var p Playback
	check(t, p.IdleFrame(2) == 0, "first")
	for range 13 {
		advance(&p, 0.1, 0, true)
	}
	check(t, p.IdleFrame(2) == 1, "second")
	check(t, p.IdleFrame(0) == 0, "none")
	check(t, p.Interval(8, false) == IdleSwapInterval, "idle interval")
}

func TestIntervalFollowsRateAndLimits(t *testing.T) {
	p := Playback{Mode: Running}
	check(t, p.Interval(8, false) == StartupInterval, "startup")
	for range 300 {
		advance(&p, 0.04, 1, true)
	}
	near(t, p.Interval(8, false), 1/24.0, 0.002)
	check(t, p.Interval(32, false) == 0.025, "fps cap")
	check(t, p.Interval(8, true) == 0.1, "low power")
	check(t, p.Interval(0, false) == StartupInterval, "no frames")
}
