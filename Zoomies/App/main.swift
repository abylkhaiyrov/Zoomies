import AppKit

// The delegate is held by this top-level constant because `NSApplication.delegate` is weak.
let delegate = AppDelegate()
let application = NSApplication.shared
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
