// Tangentnamn i config.json och hur tangenttryck skickas.

import AppKit
import CoreGraphics

/// Namnen följer amerikansk layout: de anger tangentens plats, inte tecknet den skriver.
public let keyCodes: [String: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "section": 10,
    "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
    "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
    "return": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43,
    "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
    "delete": 51, "escape": 53,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
    "f9": 101, "f10": 109, "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113,
    "f16": 106, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
    "left": 123, "right": 124, "down": 125, "up": 126,
    "home": 115, "end": 119, "pageup": 116, "pagedown": 121, "forwarddelete": 117, "help": 114,
    "kp0": 82, "kp1": 83, "kp2": 84, "kp3": 85, "kp4": 86, "kp5": 87, "kp6": 88, "kp7": 89,
    "kp8": 91, "kp9": 92, "kp.": 65, "kp*": 67, "kp+": 69, "kp/": 75, "kp-": 78,
    "kpenter": 76, "kp=": 81, "kpclear": 71,
]
private let keyNames = Dictionary(uniqueKeysWithValues: keyCodes.map { ($0.value, $0.key) })

/// Ordningen är den macOS visar dem i: ⌃⌥⇧⌘.
public let modifierOrder = ["ctrl", "alt", "shift", "cmd"]
let modifierFlags: [String: CGEventFlags] = [
    "cmd": .maskCommand, "shift": .maskShift, "alt": .maskAlternate, "ctrl": .maskControl,
]

/// Tangenter utan namn i tabellen sparas som "code:NN".
public func keyName(for code: CGKeyCode) -> String { keyNames[code] ?? "code:\(code)" }
public func keyCode(for name: String) -> CGKeyCode? {
    let n = name.lowercased()
    if n.hasPrefix("code:") { return CGKeyCode(n.dropFirst(5)) }
    return keyCodes[n]
}

/// Delar upp ["cmd", "c"] i modifierare och tangent.
public func splitKeys(_ names: [String]) -> (modifiers: Set<String>, key: String?) {
    var mods: Set<String> = [], key: String?
    for n in names.map({ $0.lowercased() }) {
        if modifierFlags[n] != nil { mods.insert(n) } else { key = n }
    }
    return (mods, key)
}

/// Piltangenter m.fl. har extra flaggor på riktiga tangentbord. Utan dem
/// reagerar till exempel Mission Control inte på ctrl+pil.
func implicitFlags(_ code: CGKeyCode) -> CGEventFlags {
    switch code {
    case 123...126: return [.maskSecondaryFn, .maskNumericPad]
    case 114...117, 119, 121, 96...101, 103, 105...107, 109, 111, 113, 118, 120, 122, 64, 79, 80, 90:
        return .maskSecondaryFn
    case 65, 67, 69, 71, 75, 76, 78, 81...89, 91, 92: return .maskNumericPad
    default: return []
    }
}

func pressKeys(_ names: [String]) {
    let (mods, key) = splitKeys(names)
    guard let key else { return }
    guard let code = keyCode(for: key) else { fputs("okänd tangent: \(key)\n", stderr); return }
    let flags = mods.reduce(into: implicitFlags(code)) { $0.formUnion(modifierFlags[$1]!) }
    for down in [true, false] {
        if let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) {
            e.flags = flags
            e.post(tap: .cghidEventTap)
        }
    }
}

func runShell(_ cmd: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/zsh")
    p.arguments = ["-c", cmd]
    do { try p.run() } catch { fputs("kunde inte köra kommandot: \(error.localizedDescription)\n", stderr) }
}

func openApp(_ path: String) {
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init()) { _, error in
        if let error { fputs("kunde inte öppna \(path): \(error.localizedDescription)\n", stderr) }
    }
}
