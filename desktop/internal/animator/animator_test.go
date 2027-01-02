package animator

import (
	"math"
	"testing"

	"github.com/abylkhaiyrov/Zoomies/desktop/internal/tempo"
)

func cat() *Animator {
	return &Animator{RunFrames: 8, IdleFrames: 2, SpeedFactor: 1, Range: tempo.DefaultSpeedRange(), PollLimit: 1}
}

func TestSleepingCatSwapsIdleFramesAndWakesOften(t *testing.T) {
	a := cat()
	frame, interval := a.Advance(0.5, 0)
	if !frame.Idle || frame.Index != 0 || math.Abs(interval-1) > 0.03 {
		t.Error(frame, interval)
	}
	a.Advance(0.5, 0)
	frame, _ = a.Advance(0.5, 0)
	if !frame.Idle || frame.Index != 1 {
		t.Error(frame)
	}
}

func TestBusyCatRunsAtTheCappedRate(t *testing.T) {
	a := cat()
	var frame Frame
	var interval float64
	seen := map[int]bool{}
	for range 400 {
		frame, interval = a.Advance(0.04, 1)
		seen[frame.Index] = true
	}
	if frame.Idle || len(seen) != 8 || math.Abs(interval-1.0/24) > 0.003 {
		t.Error(frame, len(seen), interval)
	}
	if math.Abs(a.CyclesPerSecond()-3) > 0.01 {
		t.Error(a.CyclesPerSecond())
	}
}
