package app

import (
	"errors"
	"fmt"
	"math"
	"syscall"
	"time"

	"github.com/abylkhaiyrov/Zoomies/desktop/internal/animator"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/cpu"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/icon"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/report"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/tempo"
)

const (
	SamplePeriod = time.Second
	Warmup       = 5 * time.Second
	MarkPeriod   = time.Minute
)

type Appearance struct {
	DarkTaskbar bool
	DPI         int
	IconSize    int
	TrayFound   bool
}

type Usage struct {
	ProcessTime time.Duration
	WorkingSet  uint64
	Private     uint64
	Handles     report.Handles
}

type Host interface {
	SystemTicks() (cpu.Ticks, error)
	Appearance() (Appearance, error)
	Upload(size int, frames [][]byte) error
	Show(frame int) error
	SetLabel(text string)
	Usage() (Usage, error)
}

type App struct {
	host         Host
	sets         map[int]icon.Set
	animator     animator.Animator
	report       *report.Report
	duration     time.Duration
	tracker      cpu.Tracker
	load         float64
	appearance   Appearance
	shown        int
	started      time.Time
	stepped      time.Time
	sampled      time.Time
	marked       time.Time
	processTime  time.Duration
	baselineDone bool
}

func New(host Host, sets map[int]icon.Set, speedFactor float64, results *report.Report, duration time.Duration) *App {
	return &App{
		host:     host,
		sets:     sets,
		report:   results,
		duration: duration,
		shown:    -1,
		animator: animator.Animator{
			RunFrames: icon.RunFrames, IdleFrames: icon.IdleFrames, SpeedFactor: speedFactor,
			Range: tempo.DefaultSpeedRange(), PollLimit: SamplePeriod.Seconds(),
		},
	}
}

func (a *App) Step(now time.Time) (time.Duration, bool) {
	if a.started.IsZero() {
		a.started, a.stepped = now, now
		a.sample(now)
	} else if now.Sub(a.sampled) >= SamplePeriod {
		a.sample(now)
	}
	frame, interval := a.animator.Advance(now.Sub(a.stepped).Seconds(), a.load)
	a.stepped = now
	index := frame.Index
	if frame.Idle {
		index += icon.RunFrames
	}
	a.show(index)
	a.report.Duration = now.Sub(a.started)
	done := a.duration > 0 && a.report.Duration >= a.duration
	if done {
		a.Finish()
	}
	return time.Duration(interval * float64(time.Second)), done
}

func (a *App) Finish() {
	if usage, err := a.host.Usage(); err == nil {
		a.report.End = usage.Handles
	} else {
		a.fail("замер ресурсов", err)
	}
}

func (a *App) show(index int) {
	if index == a.shown {
		return
	}
	if err := a.host.Show(index); err != nil {
		a.fail("смена иконки", err)
		return
	}
	a.shown = index
	a.report.Frames++
}

func (a *App) sample(now time.Time) {
	wall := now.Sub(a.sampled)
	a.sampled = now
	if ticks, err := a.host.SystemTicks(); err != nil {
		a.fail("чтение загрузки CPU", err)
	} else if breakdown, ok := a.tracker.Update(ticks); ok {
		a.load = breakdown.Busy()
		a.report.SystemCPU.Add(a.load * 100)
		a.report.Cycles.Add(a.animator.CyclesPerSecond())
	}
	a.host.SetLabel(fmt.Sprintf("CPU %.0f%%", math.Round(a.load*100)))
	a.refreshAppearance(now)
	a.measure(now, wall)
}

func (a *App) refreshAppearance(now time.Time) {
	next, err := a.host.Appearance()
	if err != nil {
		a.fail("чтение темы и масштаба", err)
		return
	}
	previous := a.appearance
	first := a.report.Environment.IconSize == 0
	a.appearance = next
	if !first && next == previous {
		return
	}
	set, scale := a.frames(next.IconSize)
	colour := byte(0)
	if next.DarkTaskbar {
		colour = 0xFF
	}
	var pixels [][]byte
	for _, grid := range append(append([]icon.Grid{}, set.Run...), set.Idle...) {
		pixels = append(pixels, grid.Render(next.IconSize, scale, colour, colour, colour))
	}
	if err := a.host.Upload(next.IconSize, pixels); err != nil {
		a.fail("создание иконок", err)
		a.appearance = previous
		return
	}
	a.shown = -1
	environment := &a.report.Environment
	if !first {
		a.report.Change(now.Sub(a.started), describe(next))
	}
	environment.ScalePercent = next.DPI * 100 / 96
	environment.IconSize = next.IconSize
	environment.GridSize = set.Run[0].Size
	environment.Theme = themeName(next.DarkTaskbar)
	environment.TrayFound = next.TrayFound
}

func (a *App) frames(size int) (icon.Set, int) {
	grid, scale := icon.Fit(size)
	return a.sets[grid], scale
}

func (a *App) measure(now time.Time, wall time.Duration) {
	if now.Sub(a.started) < Warmup {
		return
	}
	usage, err := a.host.Usage()
	if err != nil {
		a.fail("замер ресурсов", err)
		return
	}
	if !a.baselineDone {
		a.baselineDone = true
		a.report.Start = usage.Handles
	} else if wall > 0 {
		a.report.CPU.Add(100 * float64(usage.ProcessTime-a.processTime) / float64(wall))
	}
	a.processTime = usage.ProcessTime
	a.report.End = usage.Handles
	if a.marked.IsZero() || now.Sub(a.marked) >= MarkPeriod {
		a.marked = now
		a.report.Mark(now.Sub(a.started), usage.Handles)
	}
	a.report.WorkingSet.Add(float64(usage.WorkingSet))
	a.report.Private.Add(float64(usage.Private))
}

func (a *App) fail(step string, err error) {
	var code syscall.Errno
	errors.As(err, &code)
	a.report.Error(step, uint32(code))
}

func themeName(dark bool) string {
	if dark {
		return "тёмная"
	}
	return "светлая"
}

func describe(a Appearance) string {
	return fmt.Sprintf("тема %s, масштаб %d%%, иконка %d", themeName(a.DarkTaskbar), a.DPI*100/96, a.IconSize)
}
