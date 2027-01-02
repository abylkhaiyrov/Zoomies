//go:build windows

package winsys

import (
	"syscall"

	"golang.org/x/sys/windows"

	"github.com/abylkhaiyrov/Zoomies/desktop/internal/app"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/cpu"
	"github.com/abylkhaiyrov/Zoomies/desktop/internal/report"
)

type Host struct {
	Label  func(string)
	icons  []windows.Handle
	window windows.Handle
}

func (h *Host) SystemTicks() (cpu.Ticks, error) { return SystemTicks() }

func (h *Host) Appearance() (app.Appearance, error) {
	dark, err := DarkTaskbar()
	if err != nil {
		return app.Appearance{}, err
	}
	dpi, found := TaskbarDPI()
	size, err := SmallIconSize(dpi)
	if err != nil {
		return app.Appearance{}, err
	}
	return app.Appearance{DarkTaskbar: dark, DPI: dpi, IconSize: size, TrayFound: found}, nil
}

func (h *Host) Upload(size int, frames [][]byte) error {
	next := make([]windows.Handle, 0, len(frames))
	for _, pixels := range frames {
		handle, err := CreateIcon(size, pixels)
		if err != nil {
			release(next)
			return err
		}
		next = append(next, handle)
	}
	previous := h.icons
	h.icons = next
	if h.window != 0 && len(next) > 0 {
		SetTrayIcon(h.window, next[0])
	}
	release(previous)
	return nil
}

func (h *Host) Show(frame int) error {
	if frame < 0 || frame >= len(h.icons) {
		return syscall.EINVAL
	}
	if h.window == 0 {
		window, err := TrayWindow()
		if err != nil {
			return err
		}
		h.window = window
	}
	return SetTrayIcon(h.window, h.icons[frame])
}

func (h *Host) SetLabel(text string) {
	if h.Label != nil {
		h.Label(text)
	}
}

func (h *Host) Usage() (app.Usage, error) {
	processTime, err := ProcessTime()
	if err != nil {
		return app.Usage{}, err
	}
	workingSet, private, err := Memory()
	if err != nil {
		return app.Usage{}, err
	}
	handles := report.Handles{
		GDI: GDIObjects(), User: UserObjects(), Kernel: KernelHandles(), TmpIcon: TemporaryIconFiles(),
	}
	return app.Usage{ProcessTime: processTime, WorkingSet: workingSet, Private: private, Handles: handles}, nil
}

func (h *Host) Close() {
	release(h.icons)
	h.icons = nil
}

func release(icons []windows.Handle) {
	for _, handle := range icons {
		DestroyIcon(handle)
	}
}
