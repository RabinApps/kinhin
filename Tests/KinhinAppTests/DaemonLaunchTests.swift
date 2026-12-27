import AppKit
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// Launch: attach to the daemon, or install it once setup is complete. Every way out of the process (the socket,
/// launchctl, the CLI, the Keychain, the support folder) is replaced.
@MainActor
final class DaemonLaunchTests: XCTestCase {
    private final class FakeInstaller: ShellRunning {
        let commands = Locked<[[String]]>([])
        let error: Error?
        init(error: Error? = nil) { self.error = error }
        func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
            commands.withLock { $0.append(argv) }
            if let error { throw error }
            return ShellResult(exitCode: 0, stdout: "daemon installed and started\n", stderr: "")
        }
    }

    private var dir: URL!
    private var url: URL!
    private var suite: String!
    private var prefs: UserDefaults!
    private var fleet: FleetController!
    private var installer: FakeInstaller!
    /// What each attach attempt answers, in order; nil once used up.
    private var answers: [FakeFleetServing?] = []
    private var retries: [Int] = []
    private let client = FakeFleetServing()

    override func setUp() async throws {
        try await super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-launch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("config.yaml")
        suite = "daemon-launch-\(UUID().uuidString)"
        prefs = UserDefaults(suiteName: suite)
        try "accounts:\n  - name: github\n    forge: github\n    scope: \"acme/widgets\"\n".write(
            to: url, atomically: true, encoding: .utf8)
        installer = FakeInstaller()
        fleet = FleetController()
        configure(fleet)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
        prefs.removePersistentDomain(forName: suite)
        fleet = nil
        try await super.tearDown()
    }

    private func configure(_ fleet: FleetController) {
        fleet.environment.configURL = url
        fleet.environment.isDaemonInstalled = { false }
        fleet.environment.createConfig = { false }
        fleet.environment.engineToken = { _ in "token" }
        fleet.environment.canRunOnThisHost = { _ in true }
        fleet.environment.daemonProbe = { false }
        fleet.environment.makeDaemonBackend = { [client] in client }
        fleet.environment.daemonAgentJobIsRunning = { false }
        fleet.environment.restartStaleDaemon = { false }
        fleet.environment.installableCLI = { URL(fileURLWithPath: "/Applications/kinhin.app/kinhin") }
        fleet.environment.isOnReadOnlyVolume = { _ in false }
        fleet.environment.shell = installer
        fleet.environment.daemonLastError = { nil }
        fleet.environment.attachDaemon = { [unowned self] count in
            retries.append(count)
            return answers.isEmpty ? nil : answers.removeFirst()
        }
    }

    private var installs: [[String]] { installer.commands.withLock { $0 } }

    func testARunningDaemonIsAttachedWithoutInstalling() async {
        answers = [client]
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .attached)
        XCTAssertTrue(installs.isEmpty)
    }

    private func autostart() throws -> Bool? { try GeneralConfigEditor.autostartSetting(at: url) }

    func testInstallingRunsTheBundledCLI() async {
        answers = [nil, client]
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .attached)
        XCTAssertEqual(installs, [["/Applications/kinhin.app/kinhin", "daemon", "install"]])
    }

    func testMigrationTurnsAutostartOffUnlessTheOldSwitchWasOn() async throws {
        let ok = await fleet.migrateAutoStart(in: prefs)
        XCTAssertTrue(ok)
        XCTAssertEqual(try autostart(), false)

        // Once: a key the user removes later stays removed.
        try "labels: [a]\n".write(to: url, atomically: true, encoding: .utf8)
        _ = await fleet.migrateAutoStart(in: prefs)
        XCTAssertNil(try autostart())
    }

    func testMigrationLeavesTheKeyAbsentWhenTheFleetReallyAutoStarts() async throws {
        AppPreferences.reset(in: prefs)
        prefs.set(true, forKey: AppPreferences.autoStartFleetKey)
        _ = await fleet.migrateAutoStart(in: prefs)
        XCTAssertNil(try autostart(), "the old switch was on")

        AppPreferences.reset(in: prefs)
        fleet.environment.isDaemonInstalled = { true }
        _ = await fleet.migrateAutoStart(in: prefs)
        XCTAssertNil(try autostart(), "an installed daemon already starts the fleet")

        AppPreferences.reset(in: prefs)
        fleet.environment.isDaemonInstalled = { false }
        answers = [client]
        _ = await fleet.migrateAutoStart(in: prefs)
        XCTAssertNil(try autostart(), "so does one run by hand")
    }

    func testMigrationKeepsAnExplicitKey() async throws {
        try "autostart: true\nlabels: [a]\n".write(to: url, atomically: true, encoding: .utf8)
        _ = await fleet.migrateAutoStart(in: prefs)
        XCTAssertEqual(try autostart(), true)
    }

    func testNothingIsInstalledWhenTheMigrationCannotBeWritten() async throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path) }
        let ok = await fleet.migrateAutoStart(in: prefs)
        XCTAssertFalse(ok)
        XCTAssertNotNil(fleet.problems[.launch])
        XCTAssertFalse(prefs.bool(forKey: AppPreferences.autoStartMigratedKey))
    }

    func testTheSettingsSwitchWritesTheConfigKey() throws {
        try "# mine\r\nlabels: [a]\r\n".write(to: url, atomically: true, encoding: .utf8)
        let model = AppSectionModel(prefs: prefs, updates: UpdateController())
        model.fleetController = fleet
        XCTAssertTrue(model.autoStartFleet, "absent means on")
        model.setAutoStartFleet(false)
        XCTAssertFalse(model.autoStartFleet)
        XCTAssertEqual(try autostart(), false)
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("# mine\r\n"), text)
    }

    func testADaemonStillStartingIsWaitedForNotReinstalled() async {
        fleet.environment.daemonAgentJobIsRunning = { true }
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .unavailable)
        XCTAssertEqual(retries, [0, FleetController.startingDaemonAttachRetries])
        XCTAssertTrue(installs.isEmpty)
        XCTAssertEqual(
            fleet.problems[.daemon], "The background daemon is still starting. Reopen kinhin in a minute.")
    }

    func testIncompleteSetupInstallsNothing() async {
        fleet.environment.engineToken = { _ in nil }
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .needsSetup)
        XCTAssertTrue(installs.isEmpty)
        XCTAssertNil(fleet.service)
    }

    func testAnUnreadableConfigNeedsSetupAndSaysWhy() async throws {
        try "- just\n- a list\n".write(to: url, atomically: true, encoding: .utf8)
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .needsSetup)
        XCTAssertNotNil(fleet.problems[.launch])
    }

    func testARunningDaemonWithAResetConfigStillOpensSetup() async throws {
        try "labels: [a]\n".write(to: url, atomically: true, encoding: .utf8)
        answers = [client]
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .needsSetup)
        XCTAssertNotNil(fleet.service)
    }

    func testADebugBuildSaysToRunTheDaemon() async {
        fleet.environment.installableCLI = { nil }
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .unavailable)
        XCTAssertTrue(installs.isEmpty)
        XCTAssertTrue(fleet.problems[.daemon]?.contains("`kinhin daemon`") == true)
        XCTAssertNotNil(fleet.service, "so the app reads not responding, and adopts a daemon started later")
        await fleet.refresh()
        XCTAssertNil(fleet.problems[.daemon], "a daemon that answers clears the problem")
    }

    func testNothingIsInstalledFromADiskImage() async {
        fleet.environment.isOnReadOnlyVolume = { _ in true }
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .unavailable)
        XCTAssertTrue(installs.isEmpty)
        XCTAssertTrue(fleet.problems[.daemon]?.contains("Applications") == true)
    }

    func testAFailedInstallShowsTheReason() async {
        installer = FakeInstaller(error: RPCError.timeout)
        fleet.environment.shell = installer
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .unavailable)
        XCTAssertEqual(
            fleet.problems[.daemon],
            "kinhin couldn't start its background daemon: \(RPCError.timeout.localizedDescription)")
    }

    func testAnInstalledDaemonThatNeverAnswersShowsItsLastError() async {
        fleet.environment.daemonLastError = { "no GitHub token in Keychain" }
        let result = await fleet.connectDaemon()
        XCTAssertEqual(result, .unavailable)
        XCTAssertEqual(
            fleet.problems[.daemon], "kinhin couldn't start its background daemon: no GitHub token in Keychain")
    }

    func testReattachingAfterADaemonResetInstallsNothing() async {
        let result = await fleet.connectDaemon(installs: false)
        XCTAssertEqual(result, .unavailable)
        XCTAssertTrue(installs.isEmpty)
    }

    func testLaunchNeverStartsTheFleetItself() async throws {
        let delegate = AppDelegate()
        configure(delegate.fleet)
        answers = [client, client]
        await delegate.launchFleet(defaults: prefs)
        XCTAssertTrue(delegate.fleet.service != nil)
        XCTAssertFalse(client.calls.contains("start"), "the daemon reads autostart itself")
    }

    func testSetupsStartFleetInstallsReloadsAndStarts() async {
        let delegate = AppDelegate()
        configure(delegate.fleet)
        answers = [nil, client]
        await delegate.finishSetup()
        XCTAssertEqual(installs.count, 1)
        XCTAssertTrue(client.calls.contains("reloadConfig"))
        let deadline = ContinuousClock.now + .seconds(5)
        while !client.calls.contains("start"), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(client.calls.contains("start"))
    }

    func testUninstallAsksStopsTheFleetThenRemovesTheAgent() async {
        fleet.service = client
        let suite = "daemon-uninstall-\(UUID().uuidString)"
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let model = AppSectionModel(prefs: prefs, updates: UpdateController())
        model.fleetController = fleet
        model.daemonShell = installer
        model.findDaemonCLI = { "/Applications/kinhin.app/kinhin" }
        model.confirmDaemonUninstall = { false }
        model.uninstallDaemon()
        XCTAssertFalse(model.daemonBusy)

        model.confirmDaemonUninstall = { true }
        model.uninstallDaemon()
        let deadline = ContinuousClock.now + .seconds(5)
        while model.daemonBusy, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(client.calls.contains("stop"))
        XCTAssertEqual(installs.map { Array($0.dropFirst()) }, [["daemon", "uninstall"]])
    }
}
