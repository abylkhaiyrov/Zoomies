//go:build windows

package winsys

import (
	"fmt"
	"os"
	"path/filepath"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"

	"github.com/abylkhaiyrov/Zoomies/desktop/internal/cpu"
)

const ThemeKey = `Software\Microsoft\Windows\CurrentVersion\Themes\Personalize`

const ThemeValue = "SystemUsesLightTheme"

var (
	kernel32 = windows.NewLazySystemDLL("kernel32.dll")
	user32   = windows.NewLazySystemDLL("user32.dll")
	gdi32    = windows.NewLazySystemDLL("gdi32.dll")
	psapi    = windows.NewLazySystemDLL("psapi.dll")
	shell32  = windows.NewLazySystemDLL("shell32.dll")

	getSystemTimes         = kernel32.NewProc("GetSystemTimes")
	getProcessHandleCount  = kernel32.NewProc("GetProcessHandleCount")
	getProcessMemoryInfo   = psapi.NewProc("GetProcessMemoryInfo")
	getGuiResources        = user32.NewProc("GetGuiResources")
	setDpiAwarenessContext = user32.NewProc("SetProcessDpiAwarenessContext")
	getDpiForWindow        = user32.NewProc("GetDpiForWindow")
	getDpiForSystem        = user32.NewProc("GetDpiForSystem")
	getSystemMetricsForDpi = user32.NewProc("GetSystemMetricsForDpi")
	findWindow             = user32.NewProc("FindWindowW")
	findWindowEx           = user32.NewProc("FindWindowExW")
	messageBox             = user32.NewProc("MessageBoxW")
)

const (
	gdiObjects  = 0
	userObjects = 1
	smallIconX  = 49
	taskbar     = "Shell_TrayWnd"
)

func EnableDPIAwareness() {
	perMonitorV2 := ^uintptr(3)
	if setDpiAwarenessContext.Find() == nil {
		setDpiAwarenessContext.Call(perMonitorV2)
	}
}

func failure(err error) error {
	if code, ok := err.(syscall.Errno); ok && code != 0 {
		return code
	}
	return syscall.EINVAL
}

func SystemTicks() (cpu.Ticks, error) {
	var idle, kernel, user windows.Filetime
	ok, _, err := getSystemTimes.Call(
		uintptr(unsafe.Pointer(&idle)), uintptr(unsafe.Pointer(&kernel)), uintptr(unsafe.Pointer(&user)))
	if ok == 0 {
		return cpu.Ticks{}, failure(err)
	}
	return cpu.Ticks{User: units(user), System: units(kernel) - units(idle), Idle: units(idle)}, nil
}

func units(t windows.Filetime) uint64 {
	return uint64(t.HighDateTime)<<32 | uint64(t.LowDateTime)
}

func ProcessTime() (time.Duration, error) {
	var creation, exit, kernel, user windows.Filetime
	if err := windows.GetProcessTimes(windows.CurrentProcess(), &creation, &exit, &kernel, &user); err != nil {
		return 0, err
	}
	return time.Duration((units(kernel) + units(user)) * 100), nil
}

type memoryCounters struct {
	size                       uint32
	pageFaultCount             uint32
	peakWorkingSetSize         uintptr
	workingSetSize             uintptr
	quotaPeakPagedPoolUsage    uintptr
	quotaPagedPoolUsage        uintptr
	quotaPeakNonPagedPoolUsage uintptr
	quotaNonPagedPoolUsage     uintptr
	pagefileUsage              uintptr
	peakPagefileUsage          uintptr
	privateUsage               uintptr
}

func Memory() (workingSet, private uint64, err error) {
	var counters memoryCounters
	counters.size = uint32(unsafe.Sizeof(counters))
	ok, _, callError := getProcessMemoryInfo.Call(
		uintptr(windows.CurrentProcess()), uintptr(unsafe.Pointer(&counters)), uintptr(counters.size))
	if ok == 0 {
		return 0, 0, failure(callError)
	}
	return uint64(counters.workingSetSize), uint64(counters.privateUsage), nil
}

func GDIObjects() int { return guiResources(gdiObjects) }

func UserObjects() int { return guiResources(userObjects) }

func guiResources(kind uintptr) int {
	count, _, _ := getGuiResources.Call(uintptr(windows.CurrentProcess()), kind)
	return int(count)
}

func KernelHandles() int {
	var count uint32
	getProcessHandleCount.Call(uintptr(windows.CurrentProcess()), uintptr(unsafe.Pointer(&count)))
	return int(count)
}

func TemporaryIconFiles() int {
	matches, _ := filepath.Glob(filepath.Join(os.TempDir(), "systray_temp_icon_*"))
	return len(matches)
}

func DarkTaskbar() (bool, error) {
	key, err := registry.OpenKey(registry.CURRENT_USER, ThemeKey, registry.QUERY_VALUE)
	if err == registry.ErrNotExist {
		return true, nil
	}
	if err != nil {
		return true, err
	}
	defer key.Close()
	light, _, err := key.GetIntegerValue(ThemeValue)
	if err == registry.ErrNotExist {
		return true, nil
	}
	if err != nil {
		return true, err
	}
	return light == 0, nil
}

func TaskbarDPI() (dpi int, found bool) {
	name, _ := windows.UTF16PtrFromString(taskbar)
	window, _, _ := findWindow.Call(uintptr(unsafe.Pointer(name)), 0)
	if window != 0 {
		if value, _, _ := getDpiForWindow.Call(window); value != 0 {
			return int(value), true
		}
	}
	value, _, _ := getDpiForSystem.Call()
	return int(value), window != 0
}

func SmallIconSize(dpi int) (int, error) {
	size, _, err := getSystemMetricsForDpi.Call(smallIconX, uintptr(dpi))
	if size == 0 {
		return 0, failure(err)
	}
	return int(size), nil
}

func Version() string {
	info := windows.RtlGetVersion()
	name := "10"
	if info.MajorVersion == 10 && info.BuildNumber >= 22000 {
		name = "11"
	}
	if info.ProductType != 1 {
		name = "Server"
	}
	return fmt.Sprintf("%s (сборка %d.%d.%d)", name, info.MajorVersion, info.MinorVersion, info.BuildNumber)
}

func MachineArchitecture() string {
	var process, native uint16
	if err := windows.IsWow64Process2(windows.CurrentProcess(), &process, &native); err != nil {
		return "неизвестна"
	}
	switch native {
	case 0x8664:
		return "amd64"
	case 0xAA64:
		return "arm64"
	}
	return fmt.Sprintf("0x%04x", native)
}

func ShowError(title, text string) {
	titlePointer, _ := windows.UTF16PtrFromString(title)
	textPointer, _ := windows.UTF16PtrFromString(text)
	messageBox.Call(0, uintptr(unsafe.Pointer(textPointer)), uintptr(unsafe.Pointer(titlePointer)), 0x10)
}
