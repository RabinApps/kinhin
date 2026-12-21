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
        let line = "\(name) 400 451 \(layout.root)/runs/\(name)"
        XCTAssertEqual(try EphemeralUser.parse(line, layout: layout).uid, 400)
        XCTAssertThrowsError(try EphemeralUser.parse("\(name) 400 451", layout: layout))
        XCTAssertThrowsError(try EphemeralUser.parse("\(name) 400 451 /tmp/x", layout: layout))
        XCTAssertThrowsError(
            try EphemeralUser.parse("_kinhinsb1 400 451 \(layout.root)/runs/_kinhinsb1", layout: layout))
    }
}
