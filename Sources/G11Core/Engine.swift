// Motorn: lyssnar på G11, kör mappningar, byter profil och klarar att tangentbordet
// dras ur och sätts i. Allt körs på huvudtråden.

import ApplicationServices
import Foundation
import IOKit.hid

public final class Engine {
    public enum Status: Equatable {
        case stopped, noPermission, disconnected, connected, failed(String)
    }

    public var config: Config
    public private(set) var profile = 1
    public private(set) var light: UInt8?
    public private(set) var status: Status = .stopped {
        didSet { if status != oldValue { onStatus?(status) } }
    }

    public var onStatus: ((Status) -> Void)?
    public var onProfile: ((Int) -> Void)?
    public var onLight: ((UInt8?) -> Void)?
    /// Anropas för varje namngiven tangent. Returnera true för att hoppa över mappningen.
    public var onKey: ((String) -> Bool)?

    private struct Device { let ref: IOHIDDevice; var last: [UInt32: [UInt8]] = [:]; let savedLamps: UInt8? }
    private var manager: IOHIDManager?
    private var devices: [Device] = []
    private var retry: Timer?

    public init(config: Config) { self.config = config }

    // MARK: Start och stopp

    public static var canListen: Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }
    public static var canPressKeys: Bool { AXIsProcessTrusted() }

    public func start() {
        guard manager == nil else { return }
        guard Engine.canListen else {
            if status != .noPermission { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
            status = .noPermission
            scheduleRetry()
            return
        }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Bara G-tangentsgränssnittet: det vanliga tangentbordet läses aldrig.
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: logitechVID, kIOHIDProductIDKey: gKeyPID] as CFDictionary)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m, { ctx, _, _, d in
            Unmanaged<Engine>.fromOpaque(ctx!).takeUnretainedValue().connected(d)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { ctx, _, _, d in
            Unmanaged<Engine>.fromOpaque(ctx!).takeUnretainedValue().removed(d)
        }, me)
        IOHIDManagerRegisterInputReportCallback(m, { ctx, _, sender, _, id, report, length in
            guard let sender else { return }
            let d = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            Unmanaged<Engine>.fromOpaque(ctx!).takeUnretainedValue().report(d, id, bytes)
        }, me)
        // commonModes: tangenterna ska fungera även när en meny är öppen.
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let r = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else {
            IOHIDManagerUnscheduleFromRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            status = r == kIOReturnNotPermitted ? .noPermission : .failed(hexCode(r))
            scheduleRetry()
            return
        }
        manager = m
        status = devices.isEmpty ? .disconnected : .connected
    }

    /// Återställer tangentbordet och slutar lyssna.
    public func stop() {
        retry?.invalidate()
        retry = nil
        for d in devices {
            if let lamps = d.savedLamps { setMLamps(d.ref, lamps) }
            setGKeyEmulation(d.ref, on: true)
        }
        devices = []
        if let m = manager {
            IOHIDManagerUnscheduleFromRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil
        status = .stopped
    }

    private func scheduleRetry() {
        retry?.invalidate()
        retry = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in self?.start() }
    }

    // MARK: Profil och belysning

    public func selectProfile(_ n: Int) {
        guard (1...3).contains(n) else { return }
        profile = n
        updateLamps()
        onProfile?(n)
    }
    public func setLight(_ level: UInt8) {
        for d in devices { G11Core.setLight(d.ref, level) }
        refreshLight()
    }
    public func refreshLight() {
        light = devices.first.flatMap { readLEDs($0.ref)?.light }
        onLight?(light)
    }
    private func updateLamps() {
        for d in devices { setMLamps(d.ref, 1 << UInt8(profile - 1)) }
    }
    /// Tangentbordet glömmer inställningarna när det tappar strömmen, till exempel i viloläge.
    public func reapply() {
        for d in devices { setGKeyEmulation(d.ref, on: false) }
        updateLamps()
        refreshLight()
    }

    // MARK: Händelser från HID

    private func connected(_ d: IOHIDDevice) {
        guard !devices.contains(where: { $0.ref == d }) else { return }
        devices.append(Device(ref: d, savedLamps: readLEDs(d)?.mLamps))
        if manager != nil { status = .connected }
        // Vänta tills lyssningen är igång, annars kan tangentbordet ignorera kommandot.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.reapply() }
    }
    private func removed(_ d: IOHIDDevice) {
        devices.removeAll { $0.ref == d }
        if devices.isEmpty {
            status = .disconnected
            light = nil
            onLight?(nil)
        }
    }

    private func report(_ d: IOHIDDevice, _ id: UInt32, _ bytes: [UInt8]) {
        guard let i = devices.firstIndex(where: { $0.ref == d }) else { return }
        let prev = devices[i].last[id] ?? []
        devices[i].last[id] = bytes

        if id == gKeyReport {
            for key in newlyPressed(previous: prev, current: bytes) { pressed(key) }
        }
        for m in config.mappings where m.isRaw {
            if let want = m.report, want != id { continue }
            if let p = m.profile, p != profile { continue }
            if isNewPress(prev, bytes, byte: m.byte!, mask: m.mask!) { perform(m) }
        }
    }

    private func pressed(_ key: String) {
        if key == "LJUS" {
            // Tangentbordet ändrar ljuset självt; läs av resultatet strax efteråt.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.refreshLight() }
        }
        if onKey?(key) == true { return }
        let active = config.active(key, profile: profile)
        if active.isEmpty, ["M1", "M2", "M3"].contains(key), let n = Int(key.dropFirst()) {
            // Inte inifrån HID-callbacken: lampan styrs med ett synkront anrop.
            DispatchQueue.main.async { [weak self] in self?.selectProfile(n) }
            return
        }
        active.forEach(perform)
    }

    private func perform(_ m: Mapping) {
        // En handskriven rad får ha flera åtgärder samtidigt.
        if let k = m.keys { pressKeys(k) }
        if let a = m.app, !a.isEmpty { openApp(a) }
        if let s = m.shell, !s.isEmpty { runShell(s) }
    }
}
