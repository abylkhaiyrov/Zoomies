package report

import (
	"strings"
	"testing"
	"time"
)

func TestSeriesKeepsMeanAndMaximum(t *testing.T) {
	var series Series
	if series.Mean() != 0 {
		t.Error("empty mean")
	}
	for _, value := range []float64{1, 5, 3} {
		series.Add(value)
	}
	if series.Mean() != 3 || series.Max() != 5 || series.Count() != 3 {
		t.Error(series)
	}
}

func TestTextListsMeasurementsChangesAndErrors(t *testing.T) {
	r := Report{
		Environment: Environment{
			Program: "dev", Windows: "11 (26100)", Architecture: "amd64", Machine: "amd64", Processors: 4,
			ScalePercent: 150, IconSize: 24, GridSize: 24, Theme: "тёмная", TrayFound: true,
		},
		Duration: 10 * time.Minute,
		Start:    Handles{GDI: 30, User: 20, Kernel: 100},
		End:      Handles{GDI: 30, User: 20, Kernel: 101},
		Frames:   1234,
	}
	r.CPU.Add(0.4)
	r.WorkingSet.Add(12 * 1024 * 1024)
	quiet := r.Text()
	for _, want := range []string{
		"Масштаб экрана: 150%", "24x24 (сетка 24)", "средний 0.40", "средний 0.100", "средняя 12.0",
		"GDI: в начале 30, в конце 30", "Время работы: 10:00", "Панель задач найдена: да",
		"Изменения во время проверки:\r\n  нет", "Ошибки:\r\n  нет",
	} {
		if !strings.Contains(quiet, want) {
			t.Errorf("missing %q in\n%s", want, quiet)
		}
	}
	if r.ErrorCount() != 0 {
		t.Error("errors")
	}
	r.Change(65*time.Second, "тема панели задач: светлая")
	r.Error("смена иконки", 5)
	r.Error("смена иконки", 5)
	noisy := r.Text()
	for _, want := range []string{"01:05: тема панели задач: светлая", "смена иконки (код 5), раз: 2"} {
		if !strings.Contains(noisy, want) {
			t.Errorf("missing %q", want)
		}
	}
	if r.ErrorCount() != 2 {
		t.Error(r.ErrorCount())
	}
}

func TestChangesAreCapped(t *testing.T) {
	var r Report
	for range 100 {
		r.Change(0, "x")
	}
	r.Environment.TrayFound = false
	if strings.Count(r.Text(), "00:00: x") != maxChanges || !strings.Contains(r.Text(), "найдена: нет") {
		t.Error(r.Text())
	}
}
