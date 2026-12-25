import AppKit

if SingleInstance.handOver() { exit(0) }
let app = NSApplication.shared
let desk = Desk()
app.delegate = desk
app.setActivationPolicy(.regular)
app.run()
