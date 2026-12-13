// g11ctl – användarnivå-drivrutin för Logitech G11 på macOS.
// Läser råa HID-rapporter via IOHIDManager (ingen kext) och översätter
// G-/M-tangenter till tangenttryckningar eller skalkommandon.
//
// Kommandon:
//   g11ctl list [--all]            lista Logitech-enheter + HID-rapportbeskrivning
//   g11ctl watch [--all]           visa råa rapporter och vilka bitar som ändras
//   g11ctl run [config.json]        kör utan app, enligt config
//   g11ctl light [0|1|2]           visa eller ändra belysningen

import Foundation
import G11Core
import IOKit.hid

// G11 = 0xc225. 0xc221 är det vanliga tangentbordet och medieknapparna i samma hölje.
let g11PIDs: Set<Int> = [gKeyPID, 0xc221]

func hex(_ bytes: [UInt8]) -> String {
    bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
}
func label(_ d: IOHIDDevice) -> String {
    String(format: "%@ pid=0x%04x usagePage=0x%02x usage=0x%02x loc=0x%x",
           strProp(d, "Product"), intProp(d, "ProductID"),
           intProp(d, "PrimaryUsagePage"), intProp(d, "PrimaryUsage"),
           intProp(d, "LocationID"))
}
func isG11(_ d: IOHIDDevice) -> Bool {
    g11PIDs.contains(intProp(d, "ProductID")) || strProp(d, "Product").contains("G11")
}
func isPlainKeyboard(_ d: IOHIDDevice) -> Bool {
    intProp(d, "PrimaryUsagePage") == 0x01 && intProp(d, "PrimaryUsage") == 0x06
}

// MARK: - Rapport-kontext

final class Ctx {
    let dev: IOHIDDevice
    let name: String
    let onReport: (Ctx, UInt32, [UInt8]) -> Void
    var last: [UInt32: [UInt8]] = [:]
    init(dev: IOHIDDevice, name: String, onReport: @escaping (Ctx, UInt32, [UInt8]) -> Void) {
        self.dev = dev; self.name = name; self.onReport = onReport
    }
}

let reportCallback: IOHIDReportCallback = { context, _, _, _, reportID, report, length in
    guard let context = context else { return }
    let ctx = Unmanaged<Ctx>.fromOpaque(context).takeUnretainedValue()
    let bytes = Array(UnsafeBufferPointer(start: report, count: length))
    ctx.onReport(ctx, reportID, bytes)
}

// Managern måste leva lika länge som processen, annars kan enheterna stängas under oss.
var retainedManager: IOHIDManager?

func openDevices(all: Bool) -> [IOHIDDevice] {
    let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    retainedManager = m
    IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: logitechVID] as CFDictionary)
    let r = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
    if r != kIOReturnSuccess {
        fputs("IOHIDManagerOpen misslyckades (0x\(String(r, radix: 16))). " +
              "Ge terminalen behörighet i Systeminställningar > Integritet och säkerhet > Inmatningsövervakning.\n", stderr)
    }
    let set = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []
    return set.filter { all || isG11($0) }.sorted { label($0) < label($1) }
}

func attach(_ devs: [IOHIDDevice], handler: @escaping (Ctx, UInt32, [UInt8]) -> Void) {
    for d in devs {
        let ctx = Ctx(dev: d, name: label(d), onReport: handler)
        let ptr = Unmanaged.passRetained(ctx).toOpaque()      // läcker med flit: lever så länge processen
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
        IOHIDDeviceRegisterInputReportCallback(d, buf, 256, reportCallback, ptr)
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }
}

// MARK: - Kommandon

func cmdList(all: Bool) {
    let devs = openDevices(all: all)
    if devs.isEmpty { print("Hittade inga matchande enheter. Prova --all."); return }
    for d in devs {
        print("== \(label(d))")
        print("   tillverkare: \(strProp(d, "Manufacturer"))  transport: \(strProp(d, "Transport"))")
        for k in ["MaxInputReportSize", "MaxOutputReportSize", "MaxFeatureReportSize"] {
            print("   \(k)=\(intProp(d, k))")
        }
        if let desc = IOHIDDeviceGetProperty(d, "ReportDescriptor" as CFString) as? Data {
            print("   rapportbeskrivning (\(desc.count) byte):")
            print("   " + hex([UInt8](desc)))
        } else {
            print("   (ingen rapportbeskrivning tillgänglig)")
        }
    }
}

func cmdWatch(all: Bool) {
    // Hoppa över det vanliga tangentbordet (usage 1/6) så att watch inte loggar det man skriver.
    let devs = openDevices(all: all).filter { all || !isPlainKeyboard($0) }
    if devs.isEmpty { print("Hittade inga matchande enheter. Prova --all."); exit(1) }
    print("Lyssnar på \(devs.count) gränssnitt. Tryck på G-/M-tangenter. Ctrl+C avslutar.")
    for d in devs { print("  - \(label(d))") }
    attach(devs) { ctx, id, bytes in
        print("[\(ctx.name)] id=\(id) len=\(bytes.count): \(hex(bytes))")
        let prev = ctx.last[id] ?? [UInt8](repeating: 0, count: bytes.count)
        for i in 0..<bytes.count {
            let p: UInt8 = i < prev.count ? prev[i] : 0
            let diff = p ^ bytes[i]
            if diff == 0 { continue }
            for bit in 0..<8 where diff & (1 << UInt8(bit)) != 0 {
                let down = bytes[i] & (1 << UInt8(bit)) != 0
                print(String(format: "    byte %d mask 0x%02x %@", i, 1 << bit, down ? "NER" : "UPP"))
            }
        }
        ctx.last[id] = bytes
    }
    CFRunLoopRun()
}

func cmdRun(configPath: String?) {
    let local = URL(fileURLWithPath: "config.json")
    let url = configPath.map { URL(fileURLWithPath: $0) }
        ?? (FileManager.default.fileExists(atPath: local.path) ? local : Config.defaultURL)
    let cfg: Config
    do { cfg = try Config.load(url) } catch {
        fputs("Kunde inte läsa/tolka \(url.path). Se config.example.json.\n", stderr); exit(1)
    }
    for m in cfg.mappings where m.byte == nil || m.mask == nil {
        if g11Keys[m.name?.uppercased() ?? ""] == nil { fputs("Okänt namn, hoppas över: \(m.name ?? "?")\n", stderr) }
    }
    if !Engine.canPressKeys {
        fputs("Varning: saknar Hjälpmedel-behörighet, så tangenttryck kan inte skickas. " +
              "Lägg till terminalen under Integritet och säkerhet > Hjälpmedel.\n", stderr)
    }

    let engine = Engine(config: cfg)
    engine.onStatus = { status in
        switch status {
        case .connected: print("G11 ansluten.")
        case .disconnected: print("Väntar på G11 …")
        case .noPermission: print("Saknar Inmatningsövervakning för terminalen. Väntar …")
        case .failed(let code): print("Kunde inte öppna HID (\(code)). Försöker igen …")
        case .stopped: print("Tangentbordet återställt.")
        }
    }
    engine.onProfile = { print("Profil \($0)") }
    engine.onKey = { print("\($0) ned"); return false }

    var signalSources: [DispatchSourceSignal] = []
    for sig in [SIGINT, SIGTERM] {
        signal(sig, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        src.setEventHandler { engine.stop(); exit(0) }
        src.resume()
        signalSources.append(src)
    }
    print("\(cfg.mappings.count) mappningar från \(url.path). Ctrl+C avslutar.")
    engine.start()
    withExtendedLifetime((engine, signalSources)) { CFRunLoopRun() }
}

func cmdLight(level: String?) {
    let devs = openDevices(all: false).filter { intProp($0, "ProductID") == gKeyPID }
    guard let d = devs.first else { fputs("Hittade ingen G11.\n", stderr); exit(1) }
    if let level {
        guard let n = UInt8(level), n <= 2 else { fputs("Ange 0, 1 eller 2.\n", stderr); exit(1) }
        if !setLight(d, n) { exit(1) }
    }
    guard let s = readLEDs(d) else { exit(1) }
    let lit = ["M1", "M2", "M3", "MR"].enumerated().filter { s.mLamps & (1 << UInt8($0.offset)) != 0 }.map { $0.element }
    print("Belysning: \(s.light) av 2. Tända M-lampor: \(lit.isEmpty ? "inga" : lit.joined(separator: ", "))")
}

// MARK: - Main

setvbuf(stdout, nil, _IOLBF, 0)   // radbuffra även när utskriften går till fil/pipe
let args = Array(CommandLine.arguments.dropFirst())
let all = args.contains("--all")
let pos = args.filter { !$0.hasPrefix("--") }
switch pos.first {
case "list": cmdList(all: all)
case "watch": cmdWatch(all: all)
case "light": cmdLight(level: pos.dropFirst().first)
case "run": cmdRun(configPath: pos.dropFirst().first)
default:
    print("""
    g11ctl – G11-drivrutin för macOS
      g11ctl list  [--all]
      g11ctl watch [--all]
      g11ctl run [config.json]
      g11ctl light [0|1|2]
    """)
}
