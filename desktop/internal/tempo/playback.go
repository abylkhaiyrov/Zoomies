package tempo

import "math"

type Mode int

const (
	Idle Mode = iota
	Running
)

const (
	TimeConstant     = 0.35
	MaxStep          = 0.5
	IdleSwapInterval = 1.2
	StartupInterval  = 0.25
)

type Playback struct {
	Mode      Mode
	Rate      float64
	Phase     float64
	IdleClock float64
}

func (p *Playback) Advance(elapsed, load float64, speeds SpeedRange, speedFactor float64, hasIdleFrames bool) {
	if math.IsNaN(elapsed) || math.IsInf(elapsed, 0) {
		elapsed = 0
	}
	step := math.Min(math.Max(elapsed, 0), MaxStep)
	clamped := ClampUnit(load)
	switch {
	case p.Mode == Idle && (!hasIdleFrames || clamped >= IdleExitLoad):
		p.Mode = Running
	case p.Mode == Running && hasIdleFrames && clamped < IdleEnterLoad:
		p.Mode = Idle
		p.Rate = 0
		p.IdleClock = 0
	}
	if p.Mode != Running {
		p.IdleClock += step
		return
	}
	target := CyclesPerSecond(clamped, speeds, speedFactor)
	p.Rate += (target - p.Rate) * (1 - math.Exp(-step/TimeConstant))
	p.Phase += p.Rate * step
	p.Phase -= math.Floor(p.Phase)
}

func (p Playback) RunFrame(count int) int {
	if count <= 0 {
		return 0
	}
	return min(int(p.Phase*float64(count)), count-1)
}

func (p Playback) IdleFrame(count int) int {
	if count <= 0 {
		return 0
	}
	return int(p.IdleClock/IdleSwapInterval) % count
}

func (p Playback) Interval(frameCount int, lowPower bool) float64 {
	if p.Mode == Idle {
		return IdleSwapInterval
	}
	if frameCount <= 0 || p.Rate <= 0.001 {
		return StartupInterval
	}
	period := 1 / (p.Rate * float64(frameCount))
	return math.Min(LimitInterval(period, lowPower), StartupInterval)
}
