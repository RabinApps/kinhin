import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What root does for the ephemeral users, against the fake system: who may ask, what is made and removed, and what
/// is refused. Nothing here runs as root.
final class EphemeralUserRootTests: XCTestCase {
    private var fixture: SandboxUserFixture!
    /// The installed group's id: the gid every ephemeral user is made in.
    private var group: UInt32 = 0

    override func setUpWithError() throws {
        fixture = try SandboxUserFixture()
        try fixture.install(users: 1)
        group = try XCTUnwrap(fixture.system.groupID(SandboxUserLayout.groupName))
    }

    override func tearDown() {
        fixture.remove()
    }

    private func root(effectiveUID: UInt32 = 0, callerUID: UInt32? = 501, hex: String = "0123abcd") -> EphemeralUserRoot
    {
        EphemeralUserRoot(
            layout: fixture.layout, system: fixture.system, effectiveUID: effectiveUID, callerUID: callerUID,
            randomHex: { hex })
    }

    private func refusal(_ body: () throws -> Any, containing text: String, line: UInt = #line) {
        XCTAssertThrowsError(_ = try body(), line: line) { error in
            XCTAssertTrue(error.localizedDescription.contains(text), error.localizedDescription, line: line)
        }
    }

    /// The fake records a user made in `users`; a record of another name is set by hand.
    private func plant(_ name: String, uid: UInt32, home: String) {
        fixture.system.change { $0.users[name] = SandboxAccountRecord(uid: uid, gid: group, home: home) }
    }

    func testCreateMakesAUserInTheRangeWithAPrivateHome() throws {
        let user = try root().create()
        XCTAssertEqual(user.name, "_kinhinrun0123abcd")
        XCTAssertEqual(user.uid, 400, "the first free id of 400...449")
        XCTAssertEqual(user.gid, group, "the installed group")
        XCTAssertEqual(user.home, "\(fixture.layout.root)/runs/_kinhinrun0123abcd")
        XCTAssertEqual(
            try fixture.system.userRecord(user.name), SandboxAccountRecord(uid: 400, gid: group, home: user.home))
        XCTAssertEqual(
            fixture.system.item(at: user.home), SandboxFileItem(kind: .directory, owner: 400, group: group, mode: 0o700)
        )
    }

    func testCreateSkipsAnIdAnotherAccountHolds() throws {
        fixture.system.change { $0.takenIDs = [400] }
        XCTAssertEqual(try root().create().uid, 401)
    }

    func testCreateSkipsANameThatIsTaken() throws {
        plant("_kinhinrun0123abcd", uid: 400, home: "/x")
        refusal({ try root(hex: "0123abcd").create() }, containing: "could not pick a free name")
    }

    func testOnlyRootMayAsk() {
        refusal({ try root(effectiveUID: 501).create() }, containing: "needs root")
    }

    func testOnlyTheInstallingUserMayAsk() {
        refusal({ try root(callerUID: 502).create() }, containing: "may use them")
        refusal({ try root(callerUID: nil).create() }, containing: "may use them")
    }

    func testRemoveTakesTheUserProcessesRecordAndHome() throws {
        let user = try root().create()
        try root().remove(name: user.name)
        XCTAssertNil(try fixture.system.userRecord(user.name))
        XCTAssertNil(fixture.system.item(at: user.home))
        XCTAssertTrue(fixture.system.performed.contains(.killProcesses(uid: user.uid)))
    }

    func testRemoveRefusesANameKinhinDoesNotMake() {
        let before = fixture.system.performed.count
        for name in ["_kinhinsb1", "root", "_kinhinrun0123ABCD", "_kinhinrun../etc"] {
            refusal({ try root().remove(name: name) }, containing: "is not a name kinhin makes")
        }
        XCTAssertEqual(fixture.system.performed.count, before, "nothing was changed")
    }

    func testRemoveNeverKillsAUserOutsideTheRange() {
        let home = "\(fixture.layout.root)/runs/_kinhinrun0123abcd"
        for uid: UInt32 in [0, 450, 501] {
            plant("_kinhinrun0123abcd", uid: uid, home: home)
            refusal({ try root().remove(name: "_kinhinrun0123abcd") }, containing: "not an ephemeral user kinhin made")
        }
        XCTAssertFalse(fixture.system.performed.contains { if case .killProcesses = $0 { true } else { false } })
    }

    func testRemoveRefusesARecordWithAHomeElsewhere() {
        plant("_kinhinrun0123abcd", uid: 400, home: "/Users/alex")
        refusal({ try root().remove(name: "_kinhinrun0123abcd") }, containing: "not an ephemeral user kinhin made")
        XCTAssertNotNil(try? fixture.system.userRecord("_kinhinrun0123abcd"), "left alone")
    }

    func testRunArgumentsNameTheUserForLaunchdAndSudo() throws {
        let user = try root().create()
        XCTAssertEqual(
            try root().runArguments(name: user.name),
            [
                "/bin/launchctl", "asuser", "400", "/usr/bin/sudo", "-n", "-H", "-u", user.name,
                "/bin/bash", "--noprofile", "--norc", "-s",
            ])
    }

    func testRunArgumentsRefuseAUserKinhinDidNotMake() {
        refusal({ try root().runArguments(name: "_kinhinrun0123abcd") }, containing: "not an ephemeral user")
        refusal({ try root().runArguments(name: "_kinhinsb1") }, containing: "not an ephemeral user")
    }

    func testProbePassesOnAFreshInstallAndFailsOnALeftoverHome() throws {
        try root().probe()
        let user = try root().create()
        refusal({ try root().probe() }, containing: "left from an earlier run")
        try root().remove(name: user.name)
        try root().probe()
    }

    func testProbeNeedsTheInstallingUser() {
        refusal({ try root(callerUID: 502).probe() }, containing: "may use them")
    }
}
