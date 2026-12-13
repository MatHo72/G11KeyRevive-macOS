// G11 KeyRevive – menyradsapp för Logitech G11.

import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

#if DEBUG
// Ritar inställningsfönstret till en PNG utan att röra tangentbordet: G11KeyRevive --snapshot config.json ut.png
if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 2 {
    renderSnapshot(config: CommandLine.arguments[i + 1], to: CommandLine.arguments[i + 2])
    exit(0)
}
#endif

app.setActivationPolicy(.accessory)   // ingen ikon i Dock
app.run()
