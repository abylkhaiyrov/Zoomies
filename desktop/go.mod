module github.com/abylkhaiyrov/Zoomies/desktop

go 1.27

require (
	fyne.io/systray v1.12.3
	github.com/abylkhaiyrov/Zoomies/art/tray v0.0.0
	golang.org/x/sys v0.51.0
)

require github.com/godbus/dbus/v5 v5.1.0 // indirect

replace github.com/abylkhaiyrov/Zoomies/art/tray => ../art/tray
