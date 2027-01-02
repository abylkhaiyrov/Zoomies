//go:build windows

package winsys

import (
	"bytes"
	"encoding/binary"
	"os"
	"path/filepath"
	"runtime"
	"sync"
	"testing"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

var (
	getIconInfo = user32.NewProc("GetIconInfo")
	getObject   = gdi32.NewProc("GetObjectW")
	loadImage   = user32.NewProc("LoadImageW")
)

type bitmapObject struct {
	kind, width, height, widthBytes int32
	planes, bitsPixel               uint16
	bits                            uintptr
}

func iconWidth(t *testing.T, handle windows.Handle) int {
	t.Helper()
	var info iconInfo
	if ok, _, err := getIconInfo.Call(uintptr(handle), uintptr(unsafe.Pointer(&info))); ok == 0 {
		t.Fatal(err)
	}
	defer deleteObject.Call(uintptr(info.mask))
	defer deleteObject.Call(uintptr(info.color))
	var bitmap bitmapObject
	getObject.Call(uintptr(info.color), unsafe.Sizeof(bitmap), uintptr(unsafe.Pointer(&bitmap)))
	return int(bitmap.width)
}

func TestSystemLoadRisesWhenEveryProcessorIsBusy(t *testing.T) {
	before, err := SystemTicks()
	if err != nil {
		t.Fatal(err)
	}
	var workers sync.WaitGroup
	deadline := time.Now().Add(3 * time.Second)
	for range runtime.NumCPU() {
		workers.Add(1)
		go func() {
			defer workers.Done()
			for time.Now().Before(deadline) {
			}
		}()
	}
	workers.Wait()
	after, err := SystemTicks()
	if err != nil {
		t.Fatal(err)
	}
	busy := float64(after.User - before.User + after.System - before.System)
	total := busy + float64(after.Idle-before.Idle)
	t.Logf("load %.0f%% on %d processors", 100*busy/total, runtime.NumCPU())
	if busy/total < 0.7 {
		t.Errorf("load %.2f", busy/total)
	}
	spent, err := ProcessTime()
	if err != nil || spent < time.Second {
		t.Error(spent, err)
	}
}

func TestProcessCountersAreReadable(t *testing.T) {
	workingSet, private, err := Memory()
	if err != nil || workingSet < 1<<20 || private < 1<<20 {
		t.Error(workingSet, private, err)
	}
	if KernelHandles() == 0 {
		t.Error("no handles")
	}
	t.Logf("Windows %s, machine %s", Version(), MachineArchitecture())
}

func TestSmallIconSizeFollowsTheScale(t *testing.T) {
	EnableDPIAwareness()
	for dpi, want := range map[int]int{96: 16, 120: 20, 144: 24, 168: 28, 192: 32} {
		size, err := SmallIconSize(dpi)
		if err != nil || size != want {
			t.Errorf("%d dpi: %d %v, want %d", dpi, size, err, want)
		}
	}
	dpi, found := TaskbarDPI()
	t.Logf("taskbar found: %v, dpi %d", found, dpi)
}

func TestThemeIsReadFromTheRegistry(t *testing.T) {
	if os.Getenv("ZOOMIES_CI") == "" {
		t.Skip("changes the taskbar theme, so it runs on CI only")
	}
	key, _, err := registry.CreateKey(registry.CURRENT_USER, ThemeKey, registry.SET_VALUE|registry.QUERY_VALUE)
	if err != nil {
		t.Fatal(err)
	}
	defer key.Close()
	original, _, missing := key.GetIntegerValue(ThemeValue)
	defer func() {
		if missing == nil {
			key.SetDWordValue(ThemeValue, uint32(original))
		} else {
			key.DeleteValue(ThemeValue)
		}
	}()
	for light, dark := range map[uint32]bool{0: true, 1: false} {
		if err := key.SetDWordValue(ThemeValue, light); err != nil {
			t.Fatal(err)
		}
		got, err := DarkTaskbar()
		if err != nil || got != dark {
			t.Errorf("light=%d: dark=%v %v", light, got, err)
		}
	}
}

func TestIconsHaveTheRequestedSizeAndDoNotLeak(t *testing.T) {
	for _, size := range []int{16, 20, 24, 32} {
		handle, err := CreateIcon(size, make([]byte, size*size*4))
		if err != nil {
			t.Fatal(err)
		}
		if width := iconWidth(t, handle); width != size {
			t.Errorf("size %d: width %d", size, width)
		}
		DestroyIcon(handle)
	}
	gdi, user := GDIObjects(), UserObjects()
	host := &Host{}
	frames := make([][]byte, 10)
	for i := range frames {
		frames[i] = make([]byte, 16*16*4)
	}
	for range 200 {
		if err := host.Upload(16, frames); err != nil {
			t.Fatal(err)
		}
	}
	host.Close()
	t.Logf("GDI %d -> %d, USER %d -> %d", gdi, GDIObjects(), user, UserObjects())
	if GDIObjects() > gdi+2 || UserObjects() > user+2 {
		t.Error("handles grew")
	}
	if _, err := CreateIcon(16, nil); err == nil {
		t.Error("accepted missing pixels")
	}
}

func TestDefaultSizeLoadingStretchesASmallIcon(t *testing.T) {
	var file bytes.Buffer
	pixels := make([]byte, 16*16*4)
	mask := make([]byte, 16*4)
	header := bitmapHeader{size: 40, width: 16, height: 32, planes: 1, bitCount: 32}
	length := uint32(40 + len(pixels) + len(mask))
	for _, part := range []any{
		[]uint16{0, 1, 1}, []byte{16, 16, 0, 0}, []uint16{1, 32}, []uint32{length, 22}, header, pixels, mask,
	} {
		if err := binary.Write(&file, binary.LittleEndian, part); err != nil {
			t.Fatal(err)
		}
	}
	path := filepath.Join(t.TempDir(), "small.ico")
	if err := os.WriteFile(path, file.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}
	name, _ := windows.UTF16PtrFromString(path)
	const imageIcon, fromFile, defaultSize = 1, 0x10, 0x40
	handle, _, err := loadImage.Call(0, uintptr(unsafe.Pointer(name)), imageIcon, 0, 0, fromFile|defaultSize)
	if handle == 0 {
		t.Fatal(err)
	}
	defer DestroyIcon(windows.Handle(handle))
	t.Logf("a 16 px .ico loaded the way systray loads it is %d px wide", iconWidth(t, windows.Handle(handle)))
}
