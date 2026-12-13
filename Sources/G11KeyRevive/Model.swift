import AppKit
import G11Core
import ServiceManagement

final class Model: ObservableObject {
    @Published private(set) var config: Config
    @Published var selected = "G1" { didSet { if selected != oldValue { stopRecording() } } }
    @Published private(set) var profile = 1
    @Published private(set) var light: UInt8?
    @Published private(set) var status: Engine.Status = .stopped
    @Published private(set) var canListen = true
    @Published private(set) var canPressKeys = true
    @Published private(set) var recording = false
    @Published private(set) var fileProblem: String?
    @Published private(set) var startsAtLogin = false
    @Published private(set) var loginProblem: String?
    /// Tangenter som ställs in var för sig i varje profil.
    @Published private var perProfile: Set<String>

    let engine: Engine
    /// Sätts av fönstret: när det är aktivt väljer G-tangenterna ruta i stället för att köras.
    var isEditing: () -> Bool = { false }
    private let url: URL
    private var pendingSave: DispatchWorkItem?
    private var monitor: Any?

    init(url: URL = Config.defaultURL) {
        self.url = url
        var loaded = Config(), problem: String?
        if FileManager.default.fileExists(atPath: url.path) {
            do { loaded = try Config.load(url) } catch {
                // Spara undan filen så att en ändring i appen inte skriver över den.
                let stamp = Int(Date().timeIntervalSince1970)
                let backup = url.deletingLastPathComponent().appendingPathComponent("config.broken-\(stamp).json")
                do {
                    try FileManager.default.copyItem(at: url, to: backup)
                    problem = "The settings file couldn’t be read. A copy was saved as \(backup.lastPathComponent)."
                } catch {
                    problem = "The settings file couldn’t be read or copied: \(error.localizedDescription)"
                }
            }
        }
        config = loaded
        fileProblem = problem
        perProfile = Set((gKeyNames + ["MR"]).filter(loaded.isPerProfile))
        engine = Engine(config: loaded)
        engine.onStatus = { [weak self] in self?.status = $0 }
        engine.onProfile = { [weak self] in self?.profile = $0 }
        engine.onLight = { [weak self] in self?.light = $0 }
        engine.onKey = { [weak self] key in
            guard let self, self.isEditing(), gKeyNames.contains(key) || key == "MR" else { return false }
            self.selected = key
            return true
        }
        refreshSystemState()
    }

    // MARK: Mappningar

    func action(_ key: String) -> Action { config.action(key, profile: profile) }
    func setAction(_ action: Action) {
        config.set(action, for: selected, profile: perProfile.contains(selected) ? profile : nil)
        changed()
    }
    var sharedInAllProfiles: Bool {
        get { !perProfile.contains(selected) }
        set {
            if newValue {
                let current = action(selected)
                perProfile.remove(selected)
                config.set(current, for: selected, profile: nil)
            } else {
                perProfile.insert(selected)
                config.splitPerProfile(selected)
            }
            changed()
        }
    }

    private func changed() {
        engine.config = config
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
    func saveNow() {
        guard let work = pendingSave else { return }
        work.cancel()
        pendingSave = nil
        do { try config.save(url); fileProblem = nil } catch {
            fileProblem = "Couldn’t save: \(error.localizedDescription)"
        }
    }

    // MARK: Spela in en tangentkombination

    func toggleRecording() { recording ? stopRecording() : startRecording() }
    private func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recording else { return event }
            let held: [(NSEvent.ModifierFlags, String)] = [(.control, "ctrl"), (.option, "alt"), (.shift, "shift"), (.command, "cmd")]
            let mods = held.filter { event.modifierFlags.contains($0.0) }.map(\.1)
            self.setAction(.keys(mods + [keyName(for: event.keyCode)]))
            self.stopRecording()
            return nil
        }
    }
    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { recording = false }
    }
    func toggleModifier(_ mod: String) {
        guard case .keys(let names) = action(selected) else { return }
        var (mods, key) = splitKeys(names)
        if mods.remove(mod) == nil { mods.insert(mod) }
        setAction(.keys(modifierOrder.filter(mods.contains) + (key.map { [$0] } ?? [])))
    }

    // MARK: Behörigheter och autostart

    func refreshSystemState() {
        func update<T: Equatable>(_ path: ReferenceWritableKeyPath<Model, T>, _ v: T) {
            if self[keyPath: path] != v { self[keyPath: path] = v }
        }
        update(\.canListen, Engine.canListen)
        update(\.canPressKeys, Engine.canPressKeys)
        update(\.startsAtLogin, SMAppService.mainApp.status == .enabled)
    }
    func setStartsAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginProblem = SMAppService.mainApp.status == .requiresApproval
                ? "Allow G11 KeyRevive in System Settings > General > Login Items." : nil
        } catch { loginProblem = error.localizedDescription }
        refreshSystemState()
    }
    func openPrivacy(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

#if DEBUG
extension Model {
    func showForSnapshot() { status = .connected; light = 2; canListen = true; canPressKeys = true; selected = "G4" }
}
#endif
