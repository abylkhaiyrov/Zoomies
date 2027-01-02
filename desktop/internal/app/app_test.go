package app

import (
	"strings"
	"syscall"
	"testing"
	"time"

	"github.com/abylkhaiyrov/Zoomies/art/tray"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/cpu"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/icon"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/report"
)

type fakeHost struct {
	busy       float64
	ticks      cpu.Ticks
	appearance Appearance
	uploads    []int
	colours    []byte
	shown      []int
	label      string
	processed  time.Duration
	failing    error
}

func (f *fakeHost) SystemTicks() (cpu.Ticks, error) {
	f.ticks.User += uint64(f.busy * 1000)
	f.ticks.Idle += uint64((1 - f.busy) * 1000)
	return f.ticks, f.failing
}

func (f *fakeHost) Appearance() (Appearance, error) { return f.appearance, f.failing }

func (f *fakeHost) Upload(size int, frames [][]byte) error {
	f.uploads = append(f.uploads, size)
	if len(frames) != icon.RunFrames+icon.IdleFrames || len(frames[0]) != size*size*4 {
		return syscall.Errno(87)
	}
	for at := 0; at < len(frames[0]); at += 4 {
		if frames[0][at+3] != 0 {
			f.colours = append(f.colours, frames[0][at])
			break
		}
	}
	return nil
}

func (f *fakeHost) Show(frame int) error {
	f.shown = append(f.shown, frame)
	return f.failing
}

func (f *fakeHost) SetLabel(text string) { f.label = text }

func (f *fakeHost) Usage() (Usage, error) {
	f.processed += time.Millisecond
	handles := report.Handles{GDI: 20, User: 12, Kernel: 90}
	return Usage{ProcessTime: f.processed, WorkingSet: 12 << 20, Private: 15 << 20, Handles: handles}, f.failing
}

func start(t *testing.T, host *fakeHost, duration time.Duration) (*App, *report.Report) {
	t.Helper()
	sets, err := icon.Load(tray.Files, "cat")
	if err != nil {
		t.Fatal(err)
	}
	results := &report.Report{}
	return New(host, sets, 1, results, duration), results
}

func run(a *App, from time.Time, length time.Duration) (time.Time, bool) {
	now := from
	for now.Before(from.Add(length)) {
		wait, done := a.Step(now)
		if done {
			return now, true
		}
		now = now.Add(wait)
	}
	return now, false
}

func dark(size int) Appearance {
	return Appearance{DarkTaskbar: true, DPI: size * 6, IconSize: size, TrayFound: true}
}

func TestIdleComputerShowsTheSittingCat(t *testing.T) {
	host := &fakeHost{appearance: dark(16)}
	a, results := start(t, host, 0)
	run(a, time.Unix(0, 0), 10*time.Second)
	for _, frame := range host.shown {
		if frame < icon.RunFrames {
			t.Fatal("ran while idle", host.shown)
		}
	}
	if len(host.shown) < 4 || host.label != "CPU 0%" || results.Environment.IconSize != 16 {
		t.Error(host.shown, host.label, results.Environment)
	}
}

func TestBusyComputerRunsThroughAllFramesFaster(t *testing.T) {
	host := &fakeHost{appearance: dark(16), busy: 0.9}
	a, results := start(t, host, 0)
	run(a, time.Unix(0, 0), 20*time.Second)
	seen := map[int]bool{}
	for _, frame := range host.shown {
		seen[frame] = true
	}
	if len(seen) < icon.RunFrames || host.label != "CPU 90%" || results.Cycles.Max() < 2 {
		t.Error(len(seen), host.label, results.Cycles.Max())
	}
	if results.CPU.Count() < 10 || results.CPU.Max() > 0.2 || results.Start.GDI != 20 || results.End.GDI != 20 {
		t.Error(results.CPU, results.Start, results.End)
	}
}

func TestThemeAndScaleChangesRebuildTheIconsWithoutRestart(t *testing.T) {
	host := &fakeHost{appearance: dark(16)}
	a, results := start(t, host, 0)
	now, _ := run(a, time.Unix(0, 0), 3*time.Second)
	host.appearance = Appearance{DPI: 144, IconSize: 24, TrayFound: true}
	run(a, now, 3*time.Second)
	if len(host.uploads) != 2 || host.uploads[1] != 24 || host.colours[0] != 0xFF || host.colours[1] != 0 {
		t.Error(host.uploads, host.colours)
	}
	environment := results.Environment
	if environment.ScalePercent != 150 || environment.GridSize != 24 || environment.Theme != "светлая" {
		t.Error(environment)
	}
	if !strings.Contains(results.Text(), "тема светлая, масштаб 150%, иконка 24") {
		t.Error(results.Text())
	}
}

func TestReportModeEndsAfterTheDuration(t *testing.T) {
	host := &fakeHost{appearance: dark(32), busy: 0.5}
	a, results := start(t, host, 30*time.Second)
	now, done := run(a, time.Unix(0, 0), time.Minute)
	if !done || now.Sub(time.Unix(0, 0)) < 30*time.Second || results.Duration < 30*time.Second {
		t.Error(done, now, results.Duration)
	}
	if results.Frames != len(host.shown) || results.ErrorCount() != 0 {
		t.Error(results.Frames, len(host.shown), results.ErrorCount())
	}
}

func TestHostFailuresAreCountedWithTheirCodes(t *testing.T) {
	host := &fakeHost{appearance: dark(16), failing: syscall.Errno(5)}
	a, results := start(t, host, 0)
	run(a, time.Unix(0, 0), 8*time.Second)
	text := results.Text()
	for _, step := range []string{"чтение загрузки CPU (код 5)", "смена иконки (код 5)", "замер ресурсов (код 5)"} {
		if !strings.Contains(text, step) {
			t.Errorf("missing %s in\n%s", step, text)
		}
	}
	a.Finish()
}

func TestAFailedUploadIsRetried(t *testing.T) {
	host := &fakeHost{appearance: dark(16)}
	a, results := start(t, host, 0)
	a.sets = map[int]icon.Set{16: {Run: a.sets[16].Run, Idle: a.sets[16].Idle[:1]}}
	run(a, time.Unix(0, 0), 3*time.Second)
	if len(host.uploads) < 2 || results.ErrorCount() < 2 {
		t.Error(host.uploads, results.ErrorCount())
	}
}

func TestHandlesAreRecordedEveryMinute(t *testing.T) {
	host := &fakeHost{appearance: dark(16)}
	a, results := start(t, host, 3*time.Minute)
	run(a, time.Unix(0, 0), 4*time.Minute)
	text := results.Text()
	if strings.Count(text, ": 20 / 12 / 90") != 3 {
		t.Error(text)
	}
}
