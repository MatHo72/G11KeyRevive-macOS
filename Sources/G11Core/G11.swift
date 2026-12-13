// G11-protokollet (PID 0xc225, rapport-ID 2).
// Uppmätt med 'g11ctl watch' på en riktig G11; samma layout som lg_g15_event i Linux hid-lg-g15.c.

import Foundation
import IOKit.hid

public let logitechVID = 0x046d
public let gKeyPID = 0xc225   // gränssnittet med G-/M-tangenter, belysning och M-lampor
public let gKeyReport: UInt32 = 2

public func strProp(_ d: IOHIDDevice, _ k: String) -> String {
    (IOHIDDeviceGetProperty(d, k as CFString) as? String) ?? "?"
}
public func intProp(_ d: IOHIDDevice, _ k: String) -> Int {
    (IOHIDDeviceGetProperty(d, k as CFString) as? Int) ?? -1
}
func hexCode(_ r: IOReturn) -> String { "0x" + String(UInt32(bitPattern: r), radix: 16) }

/// Tangentnamn -> position i rapport 2. Byte 0 är rapport-ID.
/// (Byte 4 mask 0x01 flimrar slumpmässigt och hör inte till någon tangent.)
public let g11Keys: [String: (byte: Int, mask: Int)] = [
    "G1": (1, 0x01), "G2": (2, 0x02), "G3": (3, 0x04), "G4": (4, 0x08), "G5": (5, 0x10), "G6": (6, 0x20),
    "G7": (2, 0x01), "G8": (3, 0x02), "G9": (4, 0x04), "G10": (5, 0x08), "G11": (6, 0x10), "G12": (7, 0x20),
    "G13": (1, 0x04), "G14": (2, 0x08), "G15": (3, 0x10), "G16": (4, 0x20), "G17": (5, 0x40), "G18": (8, 0x40),
    "M1": (6, 0x01), "M2": (7, 0x02), "M3": (8, 0x04), "MR": (7, 0x40),
    "LJUS": (1, 0x80),   // belysningsknappen; biten kommer från Linux-drivrutinen
]
public let gKeyNames = (1...18).map { "G\($0)" }

/// Vilka namngivna tangenter som gick från uppe till nere mellan två rapporter.
public func newlyPressed(previous: [UInt8], current: [UInt8]) -> [String] {
    g11Keys.filter { isNewPress(previous, current, byte: $0.value.byte, mask: $0.value.mask) }.map(\.key).sorted()
}
func isNewPress(_ prev: [UInt8], _ cur: [UInt8], byte: Int, mask: Int) -> Bool {
    guard byte >= 0, byte < cur.count else { return false }
    let was = (byte < prev.count ? Int(prev[byte]) : 0) & mask != 0
    return !was && Int(cur[byte]) & mask != 0
}

/// Tangentbordet skickar som standard F1–F12 för G1–G12 och 1–6 för G13–G18.
/// Output report 2 anger vilken HID-tangentkod varje G-tangent ska skicka; 0 = ingen.
let defaultGKeyCodes: [UInt8] = Array(0x3a...0x45) + Array(0x1e...0x23)

@discardableResult
func setGKeyEmulation(_ d: IOHIDDevice, on: Bool) -> Bool {
    let report = [UInt8(gKeyReport)] + (on ? defaultGKeyCodes : [UInt8](repeating: 0, count: 18))
    let r = IOHIDDeviceSetReport(d, kIOHIDReportTypeOutput, CFIndex(gKeyReport), report, report.count)
    if r != kIOReturnSuccess {
        fputs("Kunde inte ändra G-tangenternas F-tangentläge (\(hexCode(r))).\n", stderr)
    }
    return r == kIOReturnSuccess
}

// Feature report 2 (4 byte inkl. rapport-ID):
//   läsa:   02 <belysning 0–2> <LCD, saknas på G11> <M-lampor, inverterade bitar M1 M2 M3 MR>
//   skriva: 02 01 <belysning> 00   eller   02 04 <inverterade M-lampor> 00

public struct LEDState: Equatable {
    public var light: UInt8
    public var mLamps: UInt8   // bit 0–3 = M1, M2, M3, MR
}

public func readLEDs(_ d: IOHIDDevice) -> LEDState? {
    var buf = [UInt8](repeating: 0, count: 4)
    buf[0] = UInt8(gKeyReport)
    var len: CFIndex = buf.count
    let r = IOHIDDeviceGetReport(d, kIOHIDReportTypeFeature, CFIndex(gKeyReport), &buf, &len)
    guard r == kIOReturnSuccess, len == 4 else {
        fputs("Kunde inte läsa belysningen (\(hexCode(r)), \(len) byte).\n", stderr)
        return nil
    }
    return LEDState(light: buf[1], mLamps: ~buf[3] & 0x0f)
}

private func writeFeature(_ d: IOHIDDevice, _ what: UInt8, _ value: UInt8) -> Bool {
    let report: [UInt8] = [UInt8(gKeyReport), what, value, 0]
    let r = IOHIDDeviceSetReport(d, kIOHIDReportTypeFeature, CFIndex(gKeyReport), report, report.count)
    if r != kIOReturnSuccess { fputs("Kunde inte ändra lamporna (\(hexCode(r))).\n", stderr) }
    return r == kIOReturnSuccess
}
@discardableResult
public func setLight(_ d: IOHIDDevice, _ level: UInt8) -> Bool { writeFeature(d, 0x01, level) }
@discardableResult
public func setMLamps(_ d: IOHIDDevice, _ lamps: UInt8) -> Bool { writeFeature(d, 0x04, ~lamps) }
