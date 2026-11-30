import AppKit

// An AppKit entry point: Jott has no Dock icon and no scenes, just one panel
// that the delegate owns.
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
