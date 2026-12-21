import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let overlay = MainActor.assumeIsolated { Overlay() }
app.delegate = overlay
app.run()
