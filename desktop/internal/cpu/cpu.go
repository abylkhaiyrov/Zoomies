package cpu

type Ticks struct {
	User   uint64
	System uint64
	Idle   uint64
}

type Breakdown struct {
	User   float64
	System float64
	Idle   float64
}

func (b Breakdown) Busy() float64 { return b.User + b.System }

func Between(previous, current Ticks) (Breakdown, bool) {
	user := current.User - previous.User
	system := current.System - previous.System
	idle := current.Idle - previous.Idle
	total := float64(user) + float64(system) + float64(idle)
	if total <= 0 {
		return Breakdown{}, false
	}
	return Breakdown{User: float64(user) / total, System: float64(system) / total, Idle: float64(idle) / total}, true
}

type Tracker struct {
	baseline *Ticks
}

func (t *Tracker) Reset() { t.baseline = nil }

func (t *Tracker) Update(ticks Ticks) (Breakdown, bool) {
	previous := t.baseline
	t.baseline = &ticks
	if previous == nil {
		return Breakdown{}, false
	}
	return Between(*previous, ticks)
}
