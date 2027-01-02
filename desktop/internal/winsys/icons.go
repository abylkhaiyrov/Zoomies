//go:build windows

package winsys

import (
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	createIconIndirect = user32.NewProc("CreateIconIndirect")
	destroyIcon        = user32.NewProc("DestroyIcon")
	createDIBSection   = gdi32.NewProc("CreateDIBSection")
	createBitmap       = gdi32.NewProc("CreateBitmap")
	deleteObject       = gdi32.NewProc("DeleteObject")
	shellNotifyIcon    = shell32.NewProc("Shell_NotifyIconW")
)

const (
	trayWindowClass = "SystrayClass"
	trayIconID      = 100
	notifyModify    = 1
	notifyIconFlag  = 2
)

type bitmapHeader struct {
	size          uint32
	width         int32
	height        int32
	planes        uint16
	bitCount      uint16
	compression   uint32
	sizeImage     uint32
	xPelsPerMeter int32
	yPelsPerMeter int32
	colorsUsed    uint32
	important     uint32
}

type iconInfo struct {
	icon     int32
	xHotspot uint32
	yHotspot uint32
	mask     windows.Handle
	color    windows.Handle
}

type notifyIconData struct {
	size            uint32
	window          windows.Handle
	id              uint32
	flags           uint32
	callbackMessage uint32
	icon            windows.Handle
	tip             [128]uint16
	state           uint32
	stateMask       uint32
	info            [256]uint16
	version         uint32
	infoTitle       [64]uint16
	infoFlags       uint32
	guid            windows.GUID
	balloonIcon     windows.Handle
}

func CreateIcon(size int, pixels []byte) (windows.Handle, error) {
	if size <= 0 || len(pixels) != size*size*4 {
		return 0, syscall.EINVAL
	}
	header := bitmapHeader{width: int32(size), height: -int32(size), planes: 1, bitCount: 32}
	header.size = uint32(unsafe.Sizeof(header))
	var bits *byte
	color, _, err := createDIBSection.Call(
		0, uintptr(unsafe.Pointer(&header)), 0, uintptr(unsafe.Pointer(&bits)), 0, 0)
	if color == 0 || bits == nil {
		return 0, failure(err)
	}
	defer deleteObject.Call(color)
	copy(unsafe.Slice(bits, len(pixels)), pixels)
	empty := make([]byte, ((size+15)/16)*2*size)
	mask, _, err := createBitmap.Call(uintptr(size), uintptr(size), 1, 1, uintptr(unsafe.Pointer(&empty[0])))
	if mask == 0 {
		return 0, failure(err)
	}
	defer deleteObject.Call(mask)
	info := iconInfo{icon: 1, mask: windows.Handle(mask), color: windows.Handle(color)}
	handle, _, err := createIconIndirect.Call(uintptr(unsafe.Pointer(&info)))
	if handle == 0 {
		return 0, failure(err)
	}
	return windows.Handle(handle), nil
}

func DestroyIcon(handle windows.Handle) {
	destroyIcon.Call(uintptr(handle))
}

func TrayWindow() (windows.Handle, error) {
	class, _ := windows.UTF16PtrFromString(trayWindowClass)
	own := windows.GetCurrentProcessId()
	var previous uintptr
	for {
		window, _, _ := findWindowEx.Call(0, previous, uintptr(unsafe.Pointer(class)), 0)
		if window == 0 {
			return 0, syscall.ENOENT
		}
		var process uint32
		if _, err := windows.GetWindowThreadProcessId(windows.HWND(window), &process); err == nil && process == own {
			return windows.Handle(window), nil
		}
		previous = window
	}
}

func SetTrayIcon(window, handle windows.Handle) error {
	data := notifyIconData{window: window, id: trayIconID, flags: notifyIconFlag, icon: handle}
	data.size = uint32(unsafe.Sizeof(data))
	ok, _, err := shellNotifyIcon.Call(notifyModify, uintptr(unsafe.Pointer(&data)))
	if ok == 0 {
		return failure(err)
	}
	return nil
}
