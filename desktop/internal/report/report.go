package report

import (
	"fmt"
	"maps"
	"slices"
	"strings"
	"time"
)

type Environment struct {
	Program      string
	Windows      string
	Architecture string
	Machine      string
	Processors   int
	ScalePercent int
	IconSize     int
	GridSize     int
	Theme        string
	TrayFound    bool
}

type Handles struct {
	GDI     int
	User    int
	Kernel  int
	TmpIcon int
}

type Series struct {
	count int
	sum   float64
	max   float64
}

func (s *Series) Add(value float64) {
	s.count++
	s.sum += value
	s.max = max(s.max, value)
}

func (s Series) Count() int { return s.count }

func (s Series) Max() float64 { return s.max }

func (s Series) Mean() float64 {
	if s.count == 0 {
		return 0
	}
	return s.sum / float64(s.count)
}

type Report struct {
	Environment Environment
	Duration    time.Duration
	CPU         Series
	SystemCPU   Series
	Cycles      Series
	WorkingSet  Series
	Private     Series
	Start       Handles
	End         Handles
	Frames      int
	changes     []string
	timeline    []string
	errors      map[string]int
}

const maxChanges = 20

func (r *Report) Change(at time.Duration, what string) {
	if len(r.changes) < maxChanges {
		r.changes = append(r.changes, fmt.Sprintf("%s: %s", clock(at), what))
	}
}

func (r *Report) Mark(at time.Duration, handles Handles) {
	if len(r.timeline) < maxChanges {
		line := fmt.Sprintf("%s: %d / %d / %d", clock(at), handles.GDI, handles.User, handles.Kernel)
		r.timeline = append(r.timeline, line)
	}
}

func (r *Report) Error(step string, code uint32) {
	if r.errors == nil {
		r.errors = map[string]int{}
	}
	r.errors[fmt.Sprintf("%s (код %d)", step, code)]++
}

func clock(at time.Duration) string {
	seconds := int(at.Seconds())
	return fmt.Sprintf("%02d:%02d", seconds/60, seconds%60)
}

func (r *Report) Text() string {
	var out strings.Builder
	line := func(format string, arguments ...any) { fmt.Fprintf(&out, format+"\r\n", arguments...) }
	e := r.Environment
	megabytes := func(bytes float64) float64 { return bytes / (1024 * 1024) }
	line("Zoomies, отчёт о проверке")
	line("Версия программы: %s", e.Program)
	line("Windows: %s", e.Windows)
	line("Архитектура: программа %s, система %s", e.Architecture, e.Machine)
	line("Логических процессоров: %d", e.Processors)
	line("Масштаб экрана: %d%%", e.ScalePercent)
	line("Тема панели задач: %s", e.Theme)
	line("Размер иконки: %dx%d (сетка %d)", e.IconSize, e.IconSize, e.GridSize)
	line("Панель задач найдена: %s", yesNo(e.TrayFound))
	line("Время работы: %s", clock(r.Duration))
	line("")
	line("CPU программы, %% одного ядра: средний %.2f, максимальный %.2f", r.CPU.Mean(), r.CPU.Max())
	divider := float64(max(e.Processors, 1))
	line("CPU программы, %% всего компьютера: средний %.3f, максимальный %.3f", r.CPU.Mean()/divider, r.CPU.Max()/divider)
	line("CPU всего компьютера, %%: средний %.0f, максимальный %.0f", r.SystemCPU.Mean(), r.SystemCPU.Max())
	line("Скорость кота, циклов в секунду: средняя %.2f, максимальная %.2f", r.Cycles.Mean(), r.Cycles.Max())
	line("Память, рабочий набор, МБ: средняя %.1f, максимальная %.1f",
		megabytes(r.WorkingSet.Mean()), megabytes(r.WorkingSet.Max()))
	line("Память, выделенная, МБ: средняя %.1f, максимальная %.1f",
		megabytes(r.Private.Mean()), megabytes(r.Private.Max()))
	line("Дескрипторы GDI: в начале %d, в конце %d", r.Start.GDI, r.End.GDI)
	line("Дескрипторы USER: в начале %d, в конце %d", r.Start.User, r.End.User)
	line("Дескрипторы системы: в начале %d, в конце %d", r.Start.Kernel, r.End.Kernel)
	line("Временные файлы иконок: в начале %d, в конце %d", r.Start.TmpIcon, r.End.TmpIcon)
	line("Сменено кадров: %d", r.Frames)
	line("")
	line("Дескрипторы по минутам (GDI / USER / системы):")
	for _, mark := range r.timeline {
		line("  %s", mark)
	}
	line("")
	line("Изменения во время проверки:")
	if len(r.changes) == 0 {
		line("  нет")
	}
	for _, change := range r.changes {
		line("  %s", change)
	}
	line("Ошибки:")
	if len(r.errors) == 0 {
		line("  нет")
	}
	for _, key := range slices.Sorted(maps.Keys(r.errors)) {
		line("  %s, раз: %d", key, r.errors[key])
	}
	return out.String()
}

func (r *Report) ErrorCount() int {
	total := 0
	for _, count := range r.errors {
		total += count
	}
	return total
}

func yesNo(value bool) string {
	if value {
		return "да"
	}
	return "нет"
}
