import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

// .accessory = no Dock icon, no app menu bar — this lives entirely in the
// menu bar (status item) and its own windows, like a proper background utility.
app.setActivationPolicy(.accessory)

app.run()
