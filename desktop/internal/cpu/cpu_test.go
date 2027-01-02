package cpu

import (
	"math"
	"testing"
)

func TestLoadFromTwoSamples(t *testing.T) {
	a := Ticks{User: 150, System: 50, Idle: 800}
	b := Ticks{User: 230, System: 70, Idle: 850}
	got, ok := Between(a, b)
	if !ok || math.Abs(got.Busy()-100.0/150.0) > 1e-9 {
		t.Errorf("busy %v %v", got.Busy(), ok)
	}
}

func TestZeroDifferenceIsMissing(t *testing.T) {
	a := Ticks{User: 1, System: 2, Idle: 3}
	if _, ok := Between(a, a); ok {
		t.Error("expected no load")
	}
}

func TestCounterOverflowIsHandled(t *testing.T) {
	a := Ticks{User: math.MaxUint64 - 10, Idle: math.MaxUint64 - 10}
	b := Ticks{User: 9, Idle: 9}
	got, ok := Between(a, b)
	if !ok || math.Abs(got.Busy()-0.5) > 1e-9 {
		t.Errorf("busy %v %v", got.Busy(), ok)
	}
}

func TestFullyIdleAndFullyBusy(t *testing.T) {
	idle, _ := Between(Ticks{}, Ticks{Idle: 10})
	busy, _ := Between(Ticks{}, Ticks{User: 5, System: 5})
	if idle.Busy() != 0 || busy.Busy() != 1 {
		t.Errorf("idle %v busy %v", idle.Busy(), busy.Busy())
	}
}

func TestTrackerSkipsFirstSampleAndResets(t *testing.T) {
	var tracker Tracker
	t0 := Ticks{}
	t1 := Ticks{User: 10, Idle: 10}
	if _, ok := tracker.Update(t0); ok {
		t.Error("first sample")
	}
	if got, ok := tracker.Update(t1); !ok || got.Busy() != 0.5 {
		t.Error("second sample")
	}
	if _, ok := tracker.Update(t1); ok {
		t.Error("same sample")
	}
	tracker.Reset()
	if _, ok := tracker.Update(t1); ok {
		t.Error("after reset")
	}
}
