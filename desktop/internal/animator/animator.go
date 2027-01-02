package animator

import "github.com/abylkhaiyrov/Zoomies/desktop/internal/tempo"

type Frame struct {
	Idle  bool
	Index int
}

type Animator struct {
	RunFrames   int
	IdleFrames  int
	SpeedFactor float64
	Range       tempo.SpeedRange
	PollLimit   float64
	playback    tempo.Playback
}

func (a *Animator) Advance(elapsed, load float64) (Frame, float64) {
	a.playback.Advance(elapsed, load, a.Range, a.SpeedFactor, a.IdleFrames > 0)
	interval := a.playback.Interval(a.RunFrames, false)
	if a.playback.Mode == tempo.Idle {
		if a.PollLimit > 0 {
			interval = min(interval, a.PollLimit)
		}
		return Frame{Idle: true, Index: a.playback.IdleFrame(a.IdleFrames)}, tempo.Quantized(interval)
	}
	return Frame{Index: a.playback.RunFrame(a.RunFrames)}, tempo.Quantized(interval)
}

func (a *Animator) CyclesPerSecond() float64 { return a.playback.Rate }
