import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What root does for the ephemeral users, against the fake system: who may ask, what is made and removed, which slot
/// each run is given, and what is refused. Nothing here runs as root.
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

    private func slotPath(_ slot: Int) -> String {
        EphemeralUser.slotPath(slot, in: fixture.layout)
    }

    /// Writes a slot file as root would, with `contents`, owned by `owner` and mode `mode`.
    private func plantSlot(_ slot: Int, _ contents: String, owner: UInt32 = 0, mode: UInt16 = 0o600) {
        fixture.system.change {
            $0.items[self.slotPath(slot)] = SandboxFileItem(kind: .file, owner: owner, group: 0, mode: mode)
            $0.contents[self.slotPath(slot)] = Data(contents.utf8)
        }
    }

    /// The fake records a user made in `users`; a record of another name is set by hand.
    private func plant(_ name: String, uid: UInt32, home: String) {
        fixture.system.change { $0.users[name] = SandboxAccountRecord(uid: uid, gid: group, home: home) }
    }

    func testCreateMakesAUserInTheRangeWithAPrivateHomeAndARecordedSlot() throws {
        let user = try root().create()
        XCTAssertEqual(user.name, "_kinhinrun0123abcd")
        XCTAssertEqual(user.uid, 400, "the first free id of 400...449")
        XCTAssertEqual(user.gid, group, "the installed group")
        XCTAssertEqual(user.slot, 1, "the first free slot")
        XCTAssertEqual(user.home, "\(fixture.layout.root)/runs/_kinhinrun0123abcd")
        XCTAssertEqual(
            try fixture.system.userRecord(user.name), SandboxAccountRecord(uid: 400, gid: group, home: user.home))
        XCTAssertEqual(
            fixture.system.item(at: user.home), SandboxFileItem(kind: .directory, owner: 400, group: group, mode: 0o700)
        )
        XCTAssertEqual(
            fixture.system.item(at: slotPath(1)), SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o600),
            "the slot file is root's, and only root's")
        XCTAssertEqual(
            String(decoding: try fixture.system.read(slotPath(1)), as: UTF8.self), user.recordText)
    }

    func testCreateTakesTheNextFreeSlotAndSkipsAnIdAnotherAccountHolds() throws {
        plantSlot(1, "_kinhinrun11111111 400 \(group) \(fixture.layout.root)/runs/_kinhinrun11111111")
        fixture.system.change { $0.takenIDs = [400] }
        let user = try root().create()
        XCTAssertEqual(user.slot, 2)
        XCTAssertEqual(user.uid, 401)
    }

    func testCreateSkipsANameThatIsTakenAndReleasesTheSlot() throws {
        plant("_kinhinrun0123abcd", uid: 400, home: "/x")
        refusal({ try root(hex: "0123abcd").create() }, containing: "could not pick a free name")
        XCTAssertNil(fixture.system.item(at: slotPath(1)), "the slot is free again")
    }

    func testCreateRefusesWhenEverySlotIsInUse() throws {
        for slot in EphemeralUser.slots { plantSlot(slot, "x") }
        refusal({ try root().create() }, containing: "all 50 ephemeral user slots are in use")
    }

    func testOnlyRootMayAsk() {
        refusal({ try root(effectiveUID: 501).create() }, containing: "needs root")
    }

    func testOnlyTheInstallingUserMayAsk() {
        refusal({ try root(callerUID: 502).create() }, containing: "may use them")
        refusal({ try root(callerUID: nil).create() }, containing: "may use them")
    }

    func testRemoveTakesTheUserProcessesRecordHomeAndSlot() throws {
        let user = try root().create()
        try root().remove(slot: user.slot)
        XCTAssertNil(try fixture.system.userRecord(user.name))
        XCTAssertNil(fixture.system.item(at: user.home))
        XCTAssertNil(fixture.system.item(at: slotPath(user.slot)), "the slot is free")
        XCTAssertTrue(fixture.system.performed.contains(.killProcesses(uid: user.uid)))
    }

    func testRemoveOfAnEmptySlotDoesNothing() throws {
        let before = fixture.system.performed.count
        try root().remove(slot: 7)
        XCTAssertEqual(fixture.system.performed.count, before, "nothing was changed")
    }

    func testRemoveRefusesASlotOutsideTheRange() {
        for slot in [0, 51, -1] {
            refusal({ try root().remove(slot: slot) }, containing: "is not one kinhin uses")
        }
    }

    func testRemoveRefusesASlotFileThatIsNotRoots() throws {
        let user = try root().create()
        plantSlot(user.slot, user.recordText, owner: 501)
        let before = fixture.system.performed.count
        refusal({ try root().remove(slot: user.slot) }, containing: "is not kinhin's")
        XCTAssertEqual(fixture.system.performed.count, before, "nothing was changed")
    }

    func testRemoveRefusesARecordTheSlotDoesNotHold() throws {
        // A record that names a user of another name, or a garbled line, is never acted on.
        plantSlot(5, "_kinhinsb1 400 \(group) \(fixture.layout.root)/runs/_kinhinsb1")
        let before = fixture.system.performed.count
        refusal({ try root().remove(slot: 5) }, containing: "is not one kinhin makes")
        plantSlot(6, "not a record")
        refusal({ try root().remove(slot: 6) }, containing: "not recorded in a form kinhin reads")
        XCTAssertEqual(fixture.system.performed.count, before, "nothing was changed")
    }

    func testRemoveNeverKillsAUserOutsideTheRange() {
        let home = "\(fixture.layout.root)/runs/_kinhinrun0123abcd"
        for uid: UInt32 in [0, 450, 501] {
            plant("_kinhinrun0123abcd", uid: uid, home: home)
            plantSlot(1, "_kinhinrun0123abcd 400 \(group) \(home)")
            refusal({ try root().remove(slot: 1) }, containing: "not an ephemeral user kinhin made")
        }
        XCTAssertFalse(fixture.system.performed.contains { if case .killProcesses = $0 { true } else { false } })
    }

    func testRemoveRefusesARecordWithAHomeElsewhere() {
        plant("_kinhinrun0123abcd", uid: 400, home: "/Users/alex")
        plantSlot(1, "_kinhinrun0123abcd 400 \(group) /Users/alex")
        refusal({ try root().remove(slot: 1) }, containing: "is not one kinhin makes")
        XCTAssertNotNil(try? fixture.system.userRecord("_kinhinrun0123abcd"), "left alone")
    }

    func testRunArgumentsNameTheUserTheSlotRecords() throws {
        let user = try root().create()
        XCTAssertEqual(
            try root().runArguments(slot: user.slot),
            [
                "/bin/launchctl", "asuser", "400", "/usr/bin/sudo", "-n", "-H", "-u", user.name,
                "/bin/bash", "--noprofile", "--norc", "-s",
            ])
    }

    func testRunArgumentsRefuseASlotWithNoEphemeralUser() throws {
        refusal({ try root().runArguments(slot: 1) }, containing: "no ephemeral user is in slot 1")
        refusal({ try root().runArguments(slot: 0) }, containing: "is not one kinhin uses")
        // A slot that is only claimed, not yet written, holds no user.
        try fixture.system.perform(.claim(path: slotPath(2)))
        refusal({ try root().runArguments(slot: 2) }, containing: "no ephemeral user is in slot 2")
    }

    func testRunArgumentsRefuseASlotFileThatIsNotRootOnlyOrNamesAnotherUser() throws {
        let user = try root().create()
        plantSlot(user.slot, user.recordText, mode: 0o644)
        refusal({ try root().runArguments(slot: user.slot) }, containing: "no ephemeral user is in slot")
        plantSlot(user.slot, "_kinhinrun0123abcd 401 \(group) \(user.home)")
        refusal({ try root().runArguments(slot: user.slot) }, containing: "not an ephemeral user kinhin made")
    }

    func testProbePassesOnAFreshInstallAndFailsOnALeftoverHome() throws {
        try root().probe()
        let user = try root().create()
        refusal({ try root().probe() }, containing: "left from an earlier run")
        try root().remove(slot: user.slot)
        try root().probe()
    }

    func testProbeNeedsTheInstallingUser() {
        refusal({ try root(callerUID: 502).probe() }, containing: "may use them")
    }
    /// The helper's operands are checked before anything runs: only a canonical slot number is taken, and a refused
    /// operand changes nothing and runs nothing.
    func testTheHelperRefusesAnOperandThatIsNotACanonicalSlot() throws {
        let user = try root().create()
        let before = fixture.system.performed.count
        for operand in ["01", "+1", "1x", "../x", "_kinhinrun0123abcd", "0", "51", ""] {
            var execCalled = false
            for command in ["remove", "run"] {
                let output = EphemeralUserCommand.run(
                    [command, operand], root: root(),
                    exec: { _ in
                        execCalled = true
                        return "unused"
                    })
                XCTAssertEqual(output.exitCode, 1, "\(command) \(operand)")
                XCTAssertTrue(output.stderr.contains("is not an ephemeral user slot"), output.stderr)
            }
            XCTAssertFalse(execCalled, "nothing was run for \(operand)")
        }
        XCTAssertEqual(fixture.system.performed.count, before, "nothing was changed")
        XCTAssertNotNil(try fixture.system.userRecord(user.name), "the user is still there")
    }

    func testTheHelperCreatePrintsTheSlotFirst() throws {
        let output = EphemeralUserCommand.run(["create"], root: root(), exec: { _ in "unused" })
        XCTAssertEqual(output.exitCode, 0)
        let home = "\(fixture.layout.root)/runs/_kinhinrun0123abcd"
        XCTAssertEqual(output.stdout, "1 _kinhinrun0123abcd 400 \(group) \(home)\n")
    }
}
