import AppKit
import ApplicationServices
import G11Core
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private lazy var model = Model()
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var poll: Timer?
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "G11 KeyRevive")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        model.isEditing = { [weak self] in NSApp.isActive && self?.window?.isKeyWindow == true }
        let onStatus = model.engine.onStatus, onProfile = model.engine.onProfile
        model.engine.onStatus = { [weak self] in onStatus?($0); self?.updateIcon() }
        model.engine.onProfile = { [weak self] in onProfile?($0); self?.updateIcon() }

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.model.engine.reapply() }
        }
        // Återställ tangentbordet även om processen avslutas utifrån.
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume()
            signalSources.append(src)
        }

        model.engine.start()
        if !Engine.canPressKeys {
            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        }
        updateIcon()
        model.refreshSystemState()
        if !model.canListen || !model.canPressKeys || !FileManager.default.fileExists(atPath: Config.defaultURL.path) {
            showSettings()
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        model.saveNow()
        model.engine.stop()
    }
    /// Öppnas appen igen visas fönstret, även om ikonen inte får plats i menyraden.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    // MARK: Menyraden

    private func updateIcon() {
        guard let button = statusItem?.button else { return }
        button.title = "M\(model.engine.profile)"
        button.appearsDisabled = model.engine.status != .connected
        button.toolTip = statusText(model.engine.status)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        model.refreshSystemState()
        if model.engine.status == .connected { model.engine.refreshLight() }
        menu.removeAllItems()
        menu.addItem(withTitle: statusText(model.engine.status), action: nil, keyEquivalent: "").isEnabled = false
        if !model.canPressKeys || !model.canListen {
            item(menu, "Permission needed…", #selector(showSettings))
        }
        menu.addItem(.separator())
        for n in 1...3 {
            let i = item(menu, "Profile M\(n)", #selector(pickProfile))
            i.tag = n
            i.state = model.profile == n ? .on : .off
        }
        menu.addItem(.separator())
        let lightMenu = NSMenu()
        for (n, title) in ["Off", "Low", "High"].enumerated() {
            let i = item(lightMenu, title, #selector(pickLight))
            i.tag = n
            i.state = model.light == UInt8(n) ? .on : .off
        }
        let lightItem = menu.addItem(withTitle: "Backlight", action: nil, keyEquivalent: "")
        lightItem.submenu = lightMenu
        lightItem.isEnabled = model.light != nil
        menu.addItem(.separator())
        item(menu, "Settings…", #selector(showSettings), ",")
        menu.addItem(withTitle: "Quit G11 KeyRevive", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }
    @discardableResult
    private func item(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }
    @objc private func pickProfile(_ sender: NSMenuItem) { model.engine.selectProfile(sender.tag) }
    @objc private func pickLight(_ sender: NSMenuItem) { model.engine.setLight(UInt8(sender.tag)) }

    // MARK: Inställningsfönstret

    @objc private func showSettings() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "G11 KeyRevive"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        model.refreshSystemState()
        poll?.invalidate()
        poll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.model.refreshSystemState() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ note: Notification) {
        poll?.invalidate()
        poll = nil
        model.stopRecording()
        model.saveNow()
    }
    func windowDidResignKey(_ note: Notification) { model.stopRecording() }

    /// Syns inte i en menyradsapp, men behövs för att ⌘C, ⌘V och ⌘W ska fungera i fönstret.
    private func buildMainMenu() {
        let main = NSMenu()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let file = NSMenu(title: "File")
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        for sub in [NSMenu(title: "G11 KeyRevive"), file, edit] {
            let i = NSMenuItem()
            i.submenu = sub
            main.addItem(i)
        }
        NSApp.mainMenu = main
    }
}

#if DEBUG
func renderSnapshot(config: String, to path: String) {
    let model = Model(url: URL(fileURLWithPath: config))
    model.showForSnapshot()
    let view = NSHostingView(rootView: SettingsView(model: model).background(Color(nsColor: .windowBackgroundColor)))
    let w = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
    w.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
#endif
