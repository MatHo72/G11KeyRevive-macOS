import XCTest
@testable import G11Core

final class ConfigTests: XCTestCase {
    let copy = Action.keys(["cmd", "c"]), undo = Action.keys(["cmd", "z"])

    func testProfileSpecificBeatsShared() {
        let c = Config(mappings: [.init(name: "G1", action: copy), .init(name: "g1", profile: 2, action: undo)])
        XCTAssertEqual(c.action("G1", profile: 1), copy)
        XCTAssertEqual(c.action("G1", profile: 2), undo)
        XCTAssertEqual(c.active("G1", profile: 2).count, 1)
    }

    func testChangingOneProfileKeepsTheOthers() {
        var c = Config(mappings: [.init(name: "G1", action: copy)])
        c.set(.none, for: "G1", profile: 2)
        XCTAssertEqual((1...3).map { c.action("G1", profile: $0) }, [copy, .none, copy])
        c.set(undo, for: "G1", profile: nil)
        XCTAssertEqual(c.mappings, [.init(name: "G1", action: undo)])
    }

    func testSaveRoundTripDropsDraftsAndKeepsRawMappings() throws {
        let raw = try JSONDecoder().decode(Mapping.self, from: Data(#"{"name":"egen","report":2,"byte":1,"mask":1,"shell":"true"}"#.utf8))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("g11ctl-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let c = Config(mappings: [raw, .init(name: "G10", action: copy), .init(name: "G2", action: undo),
                                  .init(name: "G3", action: .shell(" ")), .init(name: "G4", action: .keys(["cmd"]))])
        try c.save(url)
        XCTAssertEqual(try Config.load(url).mappings.map(\.name), ["G2", "G10", "egen"])
    }

    func testKeysFromRecordedReports() {
        let idle: [UInt8] = [2, 0, 0, 0, 0, 0, 0, 0, 0]
        // Uppmätta rapporter; byte 4 bit 0 är brus.
        XCTAssertEqual(newlyPressed(previous: idle, current: [2, 4, 0, 0, 1, 0, 0, 0, 0]), ["G13"])
        XCTAssertEqual(newlyPressed(previous: idle, current: [2, 0, 0, 0, 0, 0, 0, 0, 0x40]), ["G18"])
        XCTAssertEqual(newlyPressed(previous: idle, current: [2, 0, 0, 0, 1, 0, 0, 0x40, 0]), ["MR"])
        XCTAssertEqual(newlyPressed(previous: [2, 4, 0, 0, 1, 0, 0, 0, 0], current: [2, 4, 0, 0, 0, 0, 0, 0, 0]), [])
        let positions = Set(g11Keys.values.map { "\($0.byte)/\($0.mask)" })
        XCTAssertEqual(positions.count, g11Keys.count)
    }

    func testKeyNamesRoundTrip() {
        for code in [0, 10, 49, 76, 110, 123] as [CGKeyCode] { XCTAssertEqual(keyCode(for: keyName(for: code)), code) }
    }
}
