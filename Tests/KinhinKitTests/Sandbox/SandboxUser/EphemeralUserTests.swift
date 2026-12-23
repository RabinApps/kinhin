import XCTest

@testable import KinhinKit

/// The names, ids and homes of ephemeral users, and what is refused.
final class EphemeralUserTests: XCTestCase {
    private let layout = SandboxUserLayout.standard

    func testOnlyPrefixPlusEightLowercaseHexDigitsIsAName() {
        XCTAssertTrue(EphemeralUser.isValidName("_kinhinrun0123abcd"))
        XCTAssertFalse(EphemeralUser.isValidName("_kinhinrun0123ABCD"), "capitals")
        XCTAssertFalse(EphemeralUser.isValidName("_kinhinrun0123abc"), "too short")
        XCTAssertFalse(EphemeralUser.isValidName("_kinhinrun0123abcdx"), "too long")
        XCTAssertFalse(EphemeralUser.isValidName("_kinhinsb1"), "a pooled user")
        XCTAssertFalse(EphemeralUser.isValidName("root"))
        XCTAssertFalse(EphemeralUser.isValidName("_kinhinrun../../x"))
    }

    func testNameFromHexRefusesAnythingButEightHexDigits() {
        XCTAssertEqual(EphemeralUser.name(hex: "deadbeef"), "_kinhinrundeadbeef")
        XCTAssertNil(EphemeralUser.name(hex: "DEADBEEF"))
        XCTAssertNil(EphemeralUser.name(hex: "beef"))
    }

    func testAUserIsValidOnlyWithItsIdRangeGroupAndHomeUnderRuns() {
        let name = "_kinhinrun0123abcd"
        let home = "\(layout.root)/runs/\(name)"
        XCTAssertTrue(EphemeralUser(name: name, uid: 400, gid: 451, home: home).isValid(in: layout, group: 451))
        XCTAssertTrue(EphemeralUser(name: name, uid: 449, gid: 451, home: home).isValid(in: layout, group: 451))
        XCTAssertFalse(
            EphemeralUser(name: name, uid: 450, gid: 451, home: home).isValid(in: layout, group: 451),
            "the pool's range")
        XCTAssertFalse(EphemeralUser(name: name, uid: 0, gid: 451, home: home).isValid(in: layout, group: 451), "root")
        XCTAssertFalse(
            EphemeralUser(name: name, uid: 400, gid: 20, home: home).isValid(in: layout, group: 451),
            "another group")
        XCTAssertFalse(
            EphemeralUser(name: name, uid: 400, gid: 451, home: "/Users/alex").isValid(in: layout, group: 451),
            "a home elsewhere")
    }

    func testCreatesReportParsesAndRefusesOtherLines() throws {
        let name = "_kinhinrun0123abcd"
        let line = "3 \(name) 400 451 \(layout.root)/runs/\(name)"
        let user = try EphemeralUser.parse(line, layout: layout)
        XCTAssertEqual(user.uid, 400)
        XCTAssertEqual(user.slot, 3)
        let record = "\(name) 400 451 \(layout.root)/runs/\(name)"
        XCTAssertThrowsError(try EphemeralUser.parse(record, layout: layout), "no slot")
        XCTAssertThrowsError(try EphemeralUser.parse("03 \(record)", layout: layout))
        XCTAssertThrowsError(try EphemeralUser.parse("51 \(record)", layout: layout))
        XCTAssertThrowsError(try EphemeralUser.parse("3 \(name) 400 451", layout: layout))
        XCTAssertThrowsError(try EphemeralUser.parse("3 \(name) 400 451 /tmp/x", layout: layout))
        XCTAssertThrowsError(
            try EphemeralUser.parse("3 _kinhinsb1 400 451 \(layout.root)/runs/_kinhinsb1", layout: layout))
    }

    func testASlotRecordIsReadWithItsTrailingNewline() throws {
        let name = "_kinhinrun0123abcd"
        let user = try EphemeralUser.record("\(name) 400 451 \(layout.root)/runs/\(name)\n", slot: 2, layout: layout)
        let home = "\(layout.root)/runs/\(name)"
        XCTAssertEqual(user, EphemeralUser(name: name, uid: 400, gid: 451, home: home, slot: 2))
        XCTAssertEqual(user.recordText, "\(name) 400 451 \(home)\n")
    }
}
