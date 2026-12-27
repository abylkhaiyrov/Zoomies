import AppKit
import SwiftUI
import ZoomiesCore

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private unowned let host: any SettingsHost
    private var window: NSWindow?
    private var model: SettingsModel?

    init(host: any SettingsHost) {
        self.host = host
    }

    func show() {
        if let window {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = SettingsModel(host: host)
        let hosting = NSHostingController(rootView: SettingsView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "Zoomies Settings")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        self.model = model
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func refresh() {
        model?.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window?.delegate = nil
        window = nil
        model = nil
    }
}
