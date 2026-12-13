// Visar tangenter som de heter på användarens eget tangentbord (t.ex. "+" och "å" på svenskt).

import Carbon
import G11Core

private let specialLabels: [String: String] = [
    "return": "↩", "tab": "⇥", "space": "Space", "delete": "⌫", "forwarddelete": "⌦", "escape": "Esc",
    "left": "←", "right": "→", "up": "↑", "down": "↓",
    "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟", "help": "Help",
    "kpenter": "⌤", "kpclear": "⌧",
]
let modifierSymbols = ["ctrl": "⌃", "alt": "⌥", "shift": "⇧", "cmd": "⌘"]

func keyLabel(_ name: String) -> String {
    let n = name.lowercased()
    if let s = specialLabels[n] { return s }
    if n.hasPrefix("kp") { return "Num " + n.dropFirst(2) }
    if n.count > 1, n.hasPrefix("f"), Int(n.dropFirst()) != nil { return n.uppercased() }
    return keyCode(for: n).flatMap(characterOnCurrentLayout) ?? n.uppercased()
}

func comboLabel(_ names: [String]) -> String {
    let (mods, key) = splitKeys(names)
    return modifierOrder.filter(mods.contains).map { modifierSymbols[$0]! }.joined() + (key.map(keyLabel) ?? "")
}

private func characterOnCurrentLayout(_ code: CGKeyCode) -> String? {
    guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
          let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
    let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
    var dead: UInt32 = 0, length = 0
    var chars = [UniChar](repeating: 0, count: 4)
    let r = data.withUnsafeBytes { buf in
        UCKeyTranslate(buf.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self), code,
                       UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                       OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
    }
    guard r == noErr, length > 0 else { return nil }
    let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    return s.isEmpty ? nil : s.uppercased()
}
