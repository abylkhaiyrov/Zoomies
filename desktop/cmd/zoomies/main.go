//go:build windows

package main

import (
	"flag"
	"os"
	"path/filepath"
	"runtime"
	"sync"
	"time"

	"fyne.io/systray"

	"github.com/abylkhaiyrov/Zoomies/art/tray"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/app"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/icon"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/report"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/runner"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/winsys"
)

var version = "dev"

const (
	title        = "Zoomies"
	reportName   = "zoomies-report.txt"
	trayDeadline = 20 * time.Second
)

func main() {
	reporting := flag.Bool("report", false, "measure for a while and save "+reportName+" next to the program")
	duration := flag.Duration("report-duration", 10*time.Minute, "how long --report measures")
	flag.Parse()

	winsys.EnableDPIAwareness()
	sets, err := icon.Load(tray.Files, "cat")
	if err != nil {
		winsys.ShowError(title, "Значок кота повреждён: "+err.Error())
		os.Exit(1)
	}
	manifestData, err := tray.Files.ReadFile("cat/manifest.json")
	if err != nil {
		winsys.ShowError(title, "Не найден manifest.json кота.")
		os.Exit(1)
	}
	manifest, err := runner.Parse(manifestData, "cat")
	if err != nil {
		winsys.ShowError(title, "Ошибка в manifest.json кота: "+err.Error())
		os.Exit(1)
	}
	results := &report.Report{Environment: report.Environment{
		Program: version, Windows: winsys.Version(), Architecture: runtime.GOARCH,
		Machine: winsys.MachineArchitecture(), Processors: runtime.NumCPU(),
	}}
	if !*reporting {
		*duration = 0
	}

	ready := make(chan struct{})
	quit := make(chan struct{})
	var finished sync.WaitGroup
	go watch(ready, results, *reporting)

	host := &winsys.Host{}
	program := app.New(host, sets, manifest.SpeedFactor, results, *duration)
	systray.Run(func() {
		close(ready)
		status := systray.AddMenuItem("CPU", "")
		status.Disable()
		systray.AddSeparator()
		exit := systray.AddMenuItem("Quit Zoomies", "")
		shown := ""
		host.Label = func(text string) {
			if text != shown {
				shown = text
				status.SetTitle(text)
				systray.SetTooltip(title + " · " + text)
			}
		}
		finished.Add(1)
		go func() {
			defer finished.Done()
			timer := time.NewTimer(0)
			defer timer.Stop()
			for {
				select {
				case <-quit:
					program.Finish()
					return
				case <-exit.ClickedCh:
					program.Finish()
					systray.Quit()
					return
				case now := <-timer.C:
					wait, done := program.Step(now)
					if done {
						systray.Quit()
						return
					}
					timer.Reset(wait)
				}
			}
		}()
	}, nil)
	close(quit)
	finished.Wait()
	host.Close()
	if *reporting {
		save(results)
	}
}

func watch(ready <-chan struct{}, results *report.Report, reporting bool) {
	select {
	case <-ready:
		return
	case <-time.After(trayDeadline):
	}
	if reporting {
		_, results.Environment.TrayFound = winsys.TaskbarDPI()
		results.Error("значок в панели задач не создан", 0)
		save(results)
	} else {
		winsys.ShowError(title, "Не удалось создать значок в панели задач.")
	}
	os.Exit(1)
}

func save(results *report.Report) {
	program, err := os.Executable()
	if err == nil {
		path := filepath.Join(filepath.Dir(program), reportName)
		err = os.WriteFile(path, []byte("\ufeff"+results.Text()), 0o644)
	}
	if err != nil {
		winsys.ShowError(title, "Не удалось сохранить отчёт рядом с программой. Распакуйте архив в обычную папку.")
		os.Exit(1)
	}
}
