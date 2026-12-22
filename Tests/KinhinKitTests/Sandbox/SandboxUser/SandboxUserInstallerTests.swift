import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class SandboxUserInstallerTests: XCTestCase {
    private var fixture: SandboxUserFixture!

    override func setUpWithError() throws {
        fixture = try SandboxUserFixture()
    }

    override func tearDown() {
        fixture.remove()
    }

    private func refusal(_ body: () throws -> Any, containing text: String, line: UInt = #line) {
        XCTAssertThrowsError(_ = try body(), line: line) { error in
            XCTAssertTrue(error.localizedDescription.contains(text), error.localizedDescription, line: line)
        }
    }

    func testInstallCreatesHiddenPoolUsersInTheirOwnGroupAndTheRuleLast() throws {
        fixture.system.change { $0.takenIDs = [450, 452] }
        let plan = try fixture.installer.installPlan(owner: fixture.owner, users: 2)
        try fixture.installer.run(plan)
        XCTAssertEqual(try fixture.system.groupID("_kinhinsb"), 451)
        let first = try XCTUnwrap(fixture.system.userRecord("_kinhinsb1"))
        XCTAssertEqual(first.uid, 453)
        XCTAssertEqual(first.gid, 451, "their own group, not staff")
        XCTAssertEqual(first.home, "\(fixture.layout.root)/_kinhinsb1")
        XCTAssertEqual(try fixture.system.userRecord("_kinhinsb2")?.uid, 454)
        XCTAssertEqual(
            fixture.system.item(at: first.home ?? ""),
            SandboxFileItem(kind: .directory, owner: 453, group: 451, mode: 0o700))
        XCTAssertEqual(fixture.system.item(at: fixture.layout.lock(1))?.owner, 501)
        XCTAssertEqual(fixture.system.item(at: fixture.layout.manifest)?.mode, 0o644)
        guard case .sudoers = plan.steps.last else { return XCTFail("the rule goes last") }
        XCTAssertEqual(plan.steps.count { if case .sudoers = $0 { true } else { false } }, 1)
    }

    func testDryRunPrintsThePlanAndChangesNothing() throws {
        let plan = try fixture.installer.installPlan(owner: fixture.owner, users: 1)
        XCTAssertTrue(fixture.system.performed.isEmpty)
        let text = plan.steps.map(\.description).joined(separator: "\n")
        XCTAssertTrue(text.contains("/usr/bin/dscl . -create /Users/_kinhinsb1 UniqueID 451"), text)
        XCTAssertTrue(text.contains("IsHidden 1"), text)
        XCTAssertTrue(text.contains("Password *"), text)
        XCTAssertTrue(text.contains("UserShell /usr/bin/false"), text)
        XCTAssertTrue(text.contains("mode 0440"), text)
        XCTAssertTrue(text.contains("alex ALL = (root) NOPASSWD"), text)
    }

    func testRefusesNamesItDidNotCreate() throws {
        fixture.system.change { $0.users["_kinhinsb3"] = SandboxAccountRecord(uid: 600, gid: 20, home: "/x") }
        refusal(
            { try fixture.installer.installPlan(owner: fixture.owner, users: 1) }, containing: "did not create")
        fixture.system.change {
            $0.users = [:]
            $0.groups["_kinhinsb"] = 20
        }
        refusal(
            { try fixture.installer.installPlan(owner: fixture.owner, users: 1) }, containing: "did not create")
        fixture.system.change {
            $0.groups = [:]
            $0.items[self.fixture.layout.sudoersFile] = SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o440)
        }
        refusal(
            { try fixture.installer.installPlan(owner: fixture.owner, users: 1) }, containing: "did not create")
        XCTAssertTrue(fixture.system.performed.isEmpty)
    }

    func testAChangedAccountOrAnotherOwnerIsRefused() throws {
        try fixture.install(users: 1)
        refusal(
            { try fixture.installer.installPlan(owner: .init(name: "sam", uid: 502), users: 1) },
            containing: "installed for alex")
        fixture.system.change { $0.users["_kinhinsb1"]?.home = "/Users/alex" }
        refusal(
            { try fixture.installer.installPlan(owner: fixture.owner, users: 1) }, containing: "not as kinhin created")
    }

    func testInstallAgainRepairsAndAddsUsers() throws {
        try fixture.install(users: 1)
        let plan = try fixture.installer.installPlan(owner: fixture.owner, users: 2)
        XCTAssertFalse(plan.steps.contains(where: { if case .createGroup = $0 { true } else { false } }))
        let created = plan.steps.compactMap { step -> String? in
            if case .createUser(let name, _, _, _) = step { return name }
            return nil
        }
        XCTAssertEqual(created, ["_kinhinsb2"], "a whole record is left alone")
        refusal({ try fixture.installer.installPlan(owner: fixture.owner, users: 9) }, containing: "1 to 8")
    }

    /// A fresh Mac is a fresh install; a Mac with kinhin's setup for the same owner is updated in place: its
    /// group and users are kept, and only what is missing or changed is written.
    func testAnExistingSetupIsUpdatedInPlaceAndAFreshOneIsNot() throws {
        XCTAssertFalse(try fixture.installer.installPlan(owner: fixture.owner, users: 1).update)
        try fixture.install(users: 1)
        let plan = try fixture.installer.installPlan(owner: fixture.owner, users: 1)
        XCTAssertTrue(plan.update)
        XCTAssertFalse(plan.steps.contains { if case .createGroup = $0 { true } else { false } })
        XCTAssertFalse(plan.steps.contains { if case .createUser = $0 { true } else { false } })
        XCTAssertTrue(
            plan.steps.contains {
                if case .file(let path, _, _, _, _) = $0 { path == fixture.layout.manifest } else { false }
            })
    }

    func testInstallAgainWithoutANumberKeepsThePool() throws {
        try fixture.install(users: 4)
        XCTAssertEqual(try fixture.installer.installPlan(owner: fixture.owner).users, 4)
    }

    /// Cut off between two `dscl` calls, a record lacks fields; installing again completes it.
    func testAHalfWrittenUserIsCompleted() throws {
        try fixture.install(users: 1)
        fixture.system.change { $0.users["_kinhinsb1"] = SandboxAccountRecord(uid: 451, gid: nil, home: nil) }
        try fixture.installer.run(try fixture.installer.installPlan(owner: fixture.owner))
        XCTAssertEqual(try fixture.system.userRecord("_kinhinsb1")?.home, try fixture.accounts.first?.home)
    }

    func testUninstallRemovesExactlyWhatInstallMadeAndTheRuleFirst() throws {
        try fixture.install(users: 2)
        let plan = try fixture.installer.uninstallPlan()
        XCTAssertEqual(plan.steps.first, .removeFile(path: fixture.layout.sudoersFile))
        XCTAssertTrue(plan.notes.isEmpty, "\(plan.notes)")
        try fixture.installer.run(plan)
        XCTAssertNil(try fixture.system.userRecord("_kinhinsb1"))
        XCTAssertNil(try fixture.system.userRecord("_kinhinsb2"))
        XCTAssertNil(try fixture.system.groupID("_kinhinsb"))
        XCTAssertEqual(
            fixture.system.state.withLock { Array($0.items.keys) }, [fixture.layout.passwdFile], "nothing else is left")
        XCTAssertEqual(try fixture.installer.uninstallPlan().steps, [])
    }

    func testUninstallLeavesWhatSomeoneElseChanged() throws {
        try fixture.install(users: 1)
        fixture.system.change {
            $0.users["_kinhinsb1"] = SandboxAccountRecord(uid: 700, gid: 20, home: "/Users/other")
            $0.contents[self.fixture.layout.sudoersFile] = Data("someone ALL = ALL\n".utf8)
            $0.members["_kinhinsb"] = ["sam"]
        }
        let plan = try fixture.installer.uninstallPlan()
        XCTAssertFalse(plan.steps.contains(.removeFile(path: fixture.layout.sudoersFile)))
        XCTAssertFalse(plan.steps.contains(.deleteUser(name: "_kinhinsb1")))
        XCTAssertFalse(plan.steps.contains(.killProcesses(uid: 451)))
        XCTAssertFalse(plan.steps.contains(.deleteGroup(name: "_kinhinsb")))
        XCTAssertEqual(plan.notes.count, 3, "\(plan.notes)")
    }

    func testUninstallWaitsForARunningTask() throws {
        try fixture.install(users: 1)
        let slot = try SandboxUserSlot.take(from: fixture.accounts)
        refusal({ try fixture.installer.uninstallPlan() }, containing: "a task is running")
        withExtendedLifetime(slot) {}
    }

    func testAManifestAnyoneElseCouldWriteOrWithOddValuesIsNotTrusted() throws {
        try fixture.install(users: 1)
        let manifest = fixture.layout.manifest
        let good = try XCTUnwrap(fixture.system.item(at: manifest))
        for bad in [
            SandboxFileItem(kind: .file, owner: 501, group: 0, mode: 0o644),
            SandboxFileItem(kind: .file, owner: 0, group: 0, mode: 0o666),
            SandboxFileItem(kind: .other, owner: 0, group: 0, mode: 0o644),
        ] {
            fixture.system.change { $0.items[manifest] = bad }
            refusal(
                { try SandboxUserManifest.load(fixture.layout, system: fixture.system) as Any }, containing: "trusted")
        }
        fixture.system.change { $0.items[manifest] = good }
        for text in [
            #"{"version":1,"owner":"ALL","ownerUID":501,"gid":450,"users":[{"index":1,"uid":451}]}"#,
            #"{"version":1,"owner":"alex","ownerUID":501,"gid":450,"users":[{"index":1,"uid":0}]}"#,
            #"{"version":1,"owner":"alex","ownerUID":501,"gid":20,"users":[{"index":1,"uid":451}]}"#,
            #"{"version":1,"owner":"alex","ownerUID":501,"gid":450,"users":[{"index":1,"uid":501}]}"#,
            #"{"version":1,"owner":"alex","ownerUID":501,"gid":450,"users":[{"index":99,"uid":451}]}"#,
            #"{"version":1,"owner":"alex","ownerUID":501,"gid":450,"users":[]}"#,
        ] {
            fixture.system.change { $0.contents[manifest] = Data(text.utf8) }
            refusal(
                { try SandboxUserManifest.load(fixture.layout, system: fixture.system) as Any }, containing: "manifest")
        }
    }

    func testOwnerComesFromSudoAndMustAgree() throws {
        let current = SandboxInstallOwner(name: "me", uid: 501)
        let ids: [String: UInt32] = ["alex": 501]
        func resolve(_ uid: UInt32, _ environment: [String: String]) throws -> SandboxInstallOwner {
            try SandboxInstallOwner.resolve(
                effectiveUID: uid, environment: environment, current: current, lookup: { ids[$0] })
        }
        XCTAssertEqual(try resolve(501, ["SUDO_USER": "root"]), current, "not under sudo")
        XCTAssertEqual(
            try resolve(0, ["SUDO_USER": "alex", "SUDO_UID": "501"]), SandboxInstallOwner(name: "alex", uid: 501))
        XCTAssertThrowsError(try resolve(0, [:]))
        XCTAssertThrowsError(try resolve(0, ["SUDO_USER": "alex", "SUDO_UID": "502"]))
        XCTAssertThrowsError(try resolve(0, ["SUDO_USER": "root", "SUDO_UID": "0"]))
    }

    private func passwd(_ fixture: SandboxUserFixture) throws -> String {
        String(decoding: try fixture.system.read(fixture.layout.passwdFile), as: UTF8.self)
    }

    /// A run without `launchd` can name its own user only from this file.
    func testTheUsersAreListedInThePasswdFileAndTakenOutAgain() throws {
        let fixture = try SandboxUserFixture()
        defer { fixture.remove() }
        let before = try passwd(fixture)
        try fixture.install()
        try fixture.install()  // Again: no line twice.
        XCTAssertEqual(
            try passwd(fixture),
            before + (try fixture.accounts).map { SandboxUserInstaller.passwdLine($0) + "\n" }.joined())
        XCTAssertEqual(
            SandboxUserInstaller.detachProblems(
                try XCTUnwrap(SandboxUserManifest.load(fixture.layout, system: fixture.system)), fixture.layout,
                system: fixture.system), [])
        try fixture.installer.run(try fixture.installer.uninstallPlan())
        XCTAssertEqual(try passwd(fixture), before)
    }

    func testThePasswdFileIsNeverRewrittenWithoutItsOtherLines() throws {
        let fixture = try SandboxUserFixture()
        defer { fixture.remove() }
        fixture.system.change { $0.contents[fixture.layout.passwdFile] = nil }
        XCTAssertThrowsError(try fixture.install())
        fixture.system.change {
            $0.contents[fixture.layout.passwdFile] = Data("_kinhinsb1:*:999:999::/tmp:/bin/sh\n".utf8)
        }
        XCTAssertThrowsError(try fixture.install()) { error in
            XCTAssertTrue(error.localizedDescription.contains("differently"), error.localizedDescription)
        }
        XCTAssertTrue(fixture.system.performed.isEmpty)
    }

    /// A rule that cannot be read must not be deleted on the chance it is kinhin's. A non-root dry run cannot read the
    /// root-only file, so there it is shown as removed.
    func testAnUnreadableSudoersRuleIsLeftInPlaceUnlessADryRunTrustsIt() throws {
        try fixture.install(users: 1)
        fixture.system.change { $0.contents[self.fixture.layout.sudoersFile] = nil }
        let real = try fixture.installer.uninstallPlan()
        XCTAssertFalse(real.steps.contains(.removeFile(path: fixture.layout.sudoersFile)))
        XCTAssertTrue(real.notes.contains { $0.contains("could not be read") }, "\(real.notes)")
        let dry = try fixture.installer.uninstallPlan(trustUnreadableSudoers: true)
        XCTAssertTrue(dry.steps.contains(.removeFile(path: fixture.layout.sudoersFile)))
    }

    func testUninstallLeavesAnAccountWhoseGroupChanged() throws {
        try fixture.install(users: 1)
        fixture.system.change { $0.users["_kinhinsb1"]?.gid = 20 }
        let plan = try fixture.installer.uninstallPlan()
        XCTAssertFalse(plan.steps.contains(.deleteUser(name: "_kinhinsb1")))
        XCTAssertFalse(plan.steps.contains(.killProcesses(uid: 451)))
        XCTAssertTrue(plan.notes.contains { $0.contains("no longer") }, "\(plan.notes)")
    }
}

final class SandboxUninstallTests: XCTestCase {
    private func fixture() throws -> SandboxUserFixture { try SandboxUserFixture() }

    func testRootRunsTheCLIDirectly() {
        XCTAssertEqual(
            SandboxUninstall.command(
                subcommand: ["sandbox", "uninstall"], executable: "/opt/kinhin", effectiveUID: 0, interactive: false,
                bundledApp: false),
            ["/opt/kinhin", "sandbox", "uninstall"])
    }

    func testATerminalLetsSudoPrompt() {
        XCTAssertEqual(
            SandboxUninstall.command(
                subcommand: ["sandbox", "uninstall"], executable: "/opt/kinhin", effectiveUID: 501,
                interactive: true, bundledApp: false),
            ["/usr/bin/sudo", "/opt/kinhin", "sandbox", "uninstall"])
    }

    func testACLIWithoutATerminalFailsFastWithSudoDashN() {
        XCTAssertEqual(
            SandboxUninstall.command(
                subcommand: ["sandbox", "uninstall"], executable: "/opt/kinhin", effectiveUID: 501,
                interactive: false, bundledApp: false),
            ["/usr/bin/sudo", "-n", "/opt/kinhin", "sandbox", "uninstall"])
    }

    func testTheAppAsksForAdministratorRightsWithAppleScript() {
        let argv = SandboxUninstall.command(
            subcommand: ["sandbox", "uninstall"], executable: "/Applications/kinhin.app/Contents/Resources/bin/kinhin",
            effectiveUID: 501, interactive: false, bundledApp: true)
        XCTAssertEqual(argv.first, "/usr/bin/osascript")
        XCTAssertTrue(argv.contains { $0.contains("with administrator privileges") }, "\(argv)")
        XCTAssertEqual(argv.last, "'/Applications/kinhin.app/Contents/Resources/bin/kinhin' sandbox uninstall")
    }

    func testTheAppleScriptQuotesAnApostropheInThePath() {
        let argv = SandboxUninstall.command(
            subcommand: ["sandbox", "uninstall"], executable: "/tmp/me's app/kinhin", effectiveUID: 501,
            interactive: false, bundledApp: true)
        XCTAssertEqual(argv.last, "'/tmp/me'\\''s app/kinhin' sandbox uninstall")
    }

    func testResolveExecutableFindsTheBundledCLIBesideTheApp() {
        let app = "/Applications/kinhin.app/Contents/MacOS/kinhin"
        let cli = "/Applications/kinhin.app/Contents/Resources/bin/kinhin"
        XCTAssertEqual(
            SandboxUninstall.resolveExecutable(
                executable: URL(fileURLWithPath: app), bundledResource: nil,
                isExecutable: { $0 == cli }, search: { nil }), cli)
    }

    func testResolveExecutableUsesTheRunningCLIOrThePATHCopy() {
        let cli = "/usr/local/bin/kinhin"
        XCTAssertEqual(
            SandboxUninstall.resolveExecutable(
                executable: URL(fileURLWithPath: cli), bundledResource: nil, isExecutable: { $0 == cli },
                search: { nil }), cli)
        XCTAssertEqual(
            SandboxUninstall.resolveExecutable(
                executable: nil, bundledResource: nil, isExecutable: { _ in false },
                search: { "/opt/homebrew/bin/kinhin" }), "/opt/homebrew/bin/kinhin")
    }

    func testRunSkipsTheCommandWhenNothingIsInstalled() async throws {
        let fixture = try fixture()
        defer { fixture.remove() }
        let shell = FakeShell()
        let line = try await SandboxUninstall.run(
            installer: fixture.installer, shell: shell, executable: "/opt/kinhin", effectiveUID: 501,
            interactive: false, bundledApp: false)
        XCTAssertEqual(line, "no sandbox users installed")
        XCTAssertTrue(shell.calls.isEmpty, "\(shell.calls)")
    }

    func testRunRunsTheResolvedCLIWithSudoDashN() async throws {
        let fixture = try fixture()
        defer { fixture.remove() }
        try fixture.install(users: 1)
        let shell = FakeShell()
        let line = try await SandboxUninstall.run(
            installer: fixture.installer, shell: shell, executable: "/opt/kinhin", effectiveUID: 501,
            interactive: false, bundledApp: false)
        XCTAssertEqual(line, "removed the sandbox users")
        XCTAssertEqual(shell.calls, [["/usr/bin/sudo", "-n", "/opt/kinhin", "sandbox", "uninstall"]])
    }

    func testRunReportsAFailedUninstall() async throws {
        let fixture = try fixture()
        defer { fixture.remove() }
        try fixture.install(users: 1)
        let shell = FakeShell()
        shell.failAll = "a task is running as _kinhinsb1"
        do {
            _ = try await SandboxUninstall.run(
                installer: fixture.installer, shell: shell, executable: "/opt/kinhin", effectiveUID: 501,
                interactive: false, bundledApp: false)
            XCTFail("a failed uninstall must throw")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("a task is running"), error.localizedDescription)
        }
    }

    func testRunWithoutACLIReportsWhatToRun() async throws {
        let fixture = try fixture()
        defer { fixture.remove() }
        try fixture.install(users: 1)
        let shell = FakeShell()
        do {
            _ = try await SandboxUninstall.run(
                installer: fixture.installer, shell: shell, executable: nil, effectiveUID: 501, interactive: false,
                bundledApp: false)
            XCTFail("a missing CLI must throw")
        } catch {
            XCTAssertTrue(
                error.localizedDescription.contains("could not find the kinhin CLI"), error.localizedDescription)
        }
        XCTAssertTrue(shell.calls.isEmpty, "\(shell.calls)")
    }
}
