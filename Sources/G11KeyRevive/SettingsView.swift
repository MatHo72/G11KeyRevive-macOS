import G11Core
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(spacing: 0) {
            banners
            HStack(alignment: .top, spacing: 0) {
                KeyPanel(model: model).padding(20)
                Divider()
                Editor(model: model).padding(20).frame(width: 340, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
            Divider()
            footer.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .fixedSize()
    }

    @ViewBuilder private var banners: some View {
        if !model.canListen {
            Banner(text: "G11 KeyRevive can’t read the G-keys yet. Turn on G11 KeyRevive under Input Monitoring.",
                   button: "Open Settings") { model.openPrivacy("Privacy_ListenEvent") }
        }
        if !model.canPressKeys {
            Banner(text: "G11 KeyRevive can’t send keystrokes yet. Turn on G11 KeyRevive under Accessibility.",
                   button: "Open Settings") { model.openPrivacy("Privacy_Accessibility") }
        }
        if let p = model.fileProblem { Banner(text: p) }
        if let p = model.loginProblem { Banner(text: p) }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Circle().fill(model.status == .connected ? .green : .orange).frame(width: 8, height: 8)
                Text(statusText(model.status))
            }
            Spacer()
            Picker("Backlight", selection: Binding(get: { Int(model.light ?? 0) }, set: { model.engine.setLight(UInt8($0)) })) {
                Text("Off").tag(0)
                Text("Low").tag(1)
                Text("High").tag(2)
            }
            .pickerStyle(.segmented).fixedSize().disabled(model.light == nil)
            Toggle("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: model.setStartsAtLogin))
        }
    }
}

func statusText(_ s: Engine.Status) -> String {
    switch s {
    case .connected: return "G11 connected"
    case .disconnected: return "G11 not connected"
    case .noPermission: return "Waiting for permission"
    case .failed(let code): return "Can’t read the keyboard (\(code))"
    case .stopped: return "Stopped"
    }
}

private struct Banner: View {
    let text: String
    var button: String?
    var action: () -> Void = {}
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let button { Button(button, action: action) }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(.orange.opacity(0.12))
    }
}

// MARK: - Tangenterna, placerade som på tangentbordet

private struct KeyPanel: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Picker("Profile", selection: Binding(get: { model.profile }, set: model.engine.selectProfile)) {
                    ForEach(1...3, id: \.self) { Text("M\($0)").tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .frame(width: 106 * 2 + 8, alignment: .leading)
                .help("Profile. Switch here or with M1–M3 on the keyboard.")
                KeyCell(model: model, name: "MR")
            }
            ForEach(0..<3) { block in
                VStack(spacing: 8) {
                    ForEach(0..<2) { row in
                        HStack(spacing: 8) {
                            ForEach(1...3, id: \.self) { col in KeyCell(model: model, name: "G\(block * 6 + row * 3 + col)") }
                        }
                    }
                }
            }
        }
        .frame(width: 106 * 3 + 16)
    }
}

private struct KeyCell: View {
    @ObservedObject var model: Model
    let name: String

    var body: some View {
        let action = model.action(name), isSelected = model.selected == name
        Button { model.selected = name } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.caption).foregroundStyle(.secondary)
                Text(action.isComplete ? summary(action) : "–").font(.callout.weight(.medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(action.isComplete ? .primary : .tertiary)
            }
            .padding(.horizontal, 9)
            .frame(width: 106, height: 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(summary(action))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private func appName(_ path: String) -> String { URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent }
private func summary(_ a: Action) -> String {
    guard a.isComplete else { return "Nothing" }
    switch a {
    case .none: return "Nothing"
    case .keys(let k): return comboLabel(k)
    case .app(let p): return appName(p)
    case .shell(let s): return s
    }
}

// MARK: - Redigera vald tangent

private enum Kind: String, CaseIterable {
    case none = "Nothing", keys = "Press keys", app = "Open app", shell = "Run command"
    init(_ a: Action) {
        switch a {
        case .none: self = .none
        case .keys: self = .keys
        case .app: self = .app
        case .shell: self = .shell
        }
    }
    var empty: Action {
        switch self {
        case .none: return .none
        case .keys: return .keys([])
        case .app: return .app("")
        case .shell: return .shell("")
        }
    }
}

private struct Editor: View {
    @ObservedObject var model: Model

    var body: some View {
        let action = model.action(model.selected)
        VStack(alignment: .leading, spacing: 16) {
            Text(model.selected).font(.title2.weight(.semibold))
            Picker("Action", selection: Binding(get: { Kind(action) }, set: { kind in
                model.stopRecording()
                if kind != Kind(model.action(model.selected)) { model.setAction(kind.empty) }
            })) {
                ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .fixedSize()

            switch action {
            case .none: EmptyView()
            case .keys(let names): keysEditor(names)
            case .app(let path): appEditor(path)
            case .shell(let command): shellEditor(command)
            }

            Toggle("Same in all profiles", isOn: Binding(get: { model.sharedInAllProfiles }, set: { model.sharedInAllProfiles = $0 }))
            if !model.sharedInAllProfiles {
                Text("You’re only changing profile M\(model.profile).").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("Press a G-key on the keyboard to select it here.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func keysEditor(_ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: model.toggleRecording) {
                Text(model.recording ? "Press the keys now…" : names.isEmpty ? "Record" : comboLabel(names))
                    .font(.title3).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .tint(model.recording ? .accentColor : nil)
            HStack(spacing: 6) {
                ForEach(modifierOrder, id: \.self) { mod in
                    Toggle(modifierSymbols[mod]!, isOn: Binding(get: { splitKeys(names).modifiers.contains(mod) },
                                                               set: { _ in model.toggleModifier(mod) }))
                        .toggleStyle(.button)
                }
            }
            Text("Click the button and press the keys. For shortcuts macOS catches itself, such as ⌘ Space, record the key and turn on ⌘ here.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func appEditor(_ path: String) -> some View {
        HStack {
            if !path.isEmpty {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 28, height: 28)
                Text(appName(path)).lineLimit(1)
            }
            Button(path.isEmpty ? "Choose app…" : "Change…") {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.application]
                panel.directoryURL = URL(fileURLWithPath: "/Applications")
                if panel.runModal() == .OK, let url = panel.url { model.setAction(.app(url.path)) }
            }
        }
    }

    private func shellEditor(_ command: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Command", text: Binding(get: { command }, set: { model.setAction(.shell($0)) }),
                      prompt: Text("open https://example.com"), axis: .vertical)
                .labelsHidden().lineLimit(3...8).font(.body.monospaced()).textFieldStyle(.roundedBorder)
            Text("Runs in zsh.").font(.callout).foregroundStyle(.secondary)
        }
    }
}
