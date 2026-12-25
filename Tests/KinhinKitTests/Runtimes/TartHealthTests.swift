import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class TartHealthTests: XCTestCase {
    // A real empty executable file so Paths.findExecutable succeeds and the
    // probe proceeds to the scripted shell.
    private var stubBinaryPath: String!

    override func setUpWithError() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-test-tart-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: url.path, contents: Data("#!/bin/sh\n".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        stubBinaryPath = url.path
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(atPath: stubBinaryPath)
    }

    private func result(_ code: Int32, stdout: String = "", stderr: String = "") -> ShellResult {
        ShellResult(exitCode: code, stdout: stdout, stderr: stderr)
    }

    /// What `Shell` returns for a child it stopped at the time limit.
    private static let timedOutResult = ShellResult(exitCode: 124, stdout: "", stderr: "", timedOut: true)

    /// The real shell, keeping each result.
    private struct RecordingShell: ShellRunning {
        let results = Locked<[ShellResult]>([])

        func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
            let result = try await Shell().run(argv, cwd: cwd, timeout: timeout)
            results.withLock { $0.append(result) }
            return result
        }
    }

    private func shell(
        version: ShellResult? = nil, versionThrows: Bool = false, log: ShellResult? = nil
    ) -> FakeShell {
        let shell = FakeShell()
        if versionThrows {
            // The probe catches launch failures itself, so model the throw
            // with the shared throw hook on a version-shaped argv match.
            shell.scriptedResponses = [
                ScriptedResponse(whenContainsThrowing: "--version", reason: "permission denied")
            ]
        } else {
            shell.scriptedResponses = [
                ScriptedResponse(
                    whenContainsAll: [stubBinaryPath, "--version"],
                    version ?? result(0, stdout: "tart version 2.32.1"))
            ]
        }
        if let log {
            shell.scriptedResponses.append(ScriptedResponse(whenContains: "show", log))
        }
        return shell
    }

    // MARK: Classification

    func testHealthyVersionOutput() async {
        let health = await TartHealthProbe(
            shell: shell(version: result(0, stdout: "tart version 2.33.0\n")), configuredPath: stubBinaryPath
        )
        .check()
        XCTAssertEqual(health, .healthy)
    }

    func testHealthyBareVersionOutput() async {
        // Tart 2.40+ prints just the version number for `--version`.
        let health = await TartHealthProbe(
            shell: shell(version: result(0, stdout: "2.40.1\n")), configuredPath: stubBinaryPath
        )
        .check()
        XCTAssertEqual(health, .healthy)
    }

    func testMissingBinary() async {
        // An override pointing at nothing guarantees "missing" regardless of host.
        let health = await TartHealthProbe(configuredPath: "/nonexistent/kinhin-test-tart").check()
        XCTAssertEqual(health, .missing)
    }

    func testKilledOnLaunchExit137() async {
        let health = await TartHealthProbe(shell: shell(version: result(137)), configuredPath: stubBinaryPath).check()
        XCTAssertEqual(health, .killedOnLaunch)
    }

    func testKilledOnLaunchRawSignal9() async {
        let health = await TartHealthProbe(shell: shell(version: result(9)), configuredPath: stubBinaryPath).check()
        XCTAssertEqual(health, .killedOnLaunch)
    }

    func testKilledOnLaunchViaAMFILogEvenWithPlainExitCode() async {
        let health = await TartHealthProbe(
            shell: shell(
                version: result(1, stderr: "Abort trap"),
                log: result(0, stdout: "AMFI: Code Signature Invalid: killing tart (platform 13)")
            ), configuredPath: stubBinaryPath
        ).check()
        XCTAssertEqual(health, .killedOnLaunch)
    }

    func testBrokenWithStderr() async {
        let health = await TartHealthProbe(
            shell: shell(version: result(1, stderr: "dyld: Library not loaded"), log: result(0)),
            configuredPath: stubBinaryPath
        ).check()
        guard case .broken(let reason) = health else {
            return XCTFail("expected .broken, got \(health)")
        }
        XCTAssertTrue(reason.contains("Library not loaded"))
    }

    func testATimedOutLaunchIsNotAGatekeeperKill() async {
        let fake = shell(version: Self.timedOutResult, log: result(0, stdout: "Timestamp               Ty Process"))
        let health = await TartHealthProbe(shell: fake, configuredPath: stubBinaryPath).check()
        XCTAssertEqual(health, .timedOut)
        XCTAssertTrue(TartHealthProbe.repairs(for: health).isEmpty, "a slow launch is no reason to reinstall")

        let runtime = TartRuntime(tart: FakeTart(), bootTimeout: { 1 }, tartPath: stubBinaryPath, healthShell: fake)
        let runtimeHealth = await runtime.health()
        XCTAssertEqual(runtimeHealth, .broken(TartHealthProbe.timedOutDetail))
    }

    func testATimedOutLaunchWithAMFIEvidenceIsAKill() async {
        let health = await TartHealthProbe(
            shell: shell(
                version: Self.timedOutResult,
                log: result(0, stdout: "kernel: AMFI: '/opt/homebrew/bin/tart' has no CMS blob")),
            configuredPath: stubBinaryPath
        ).check()
        XCTAssertEqual(health, .killedOnLaunch)
    }

    func testALogScanThatOnlyRepeatsItsPredicateIsNoEvidence() async {
        let echo =
            "Filtering the log data using \"eventMessage CONTAINS[c] 'tart' AND eventMessage CONTAINS[c] 'AMFI'\""
        let health = await TartHealthProbe(
            shell: shell(version: result(1, stderr: "boom"), log: result(0, stdout: echo + "\nTimestamp  Ty Process")),
            configuredPath: stubBinaryPath
        ).check()
        XCTAssertEqual(health, .broken("exited with code 1: boom"))
    }

    /// `log` writes its own arguments to the unified log, so a scan that counts them finds its own search every time.
    func testTheRealLogScanDoesNotFindItself() async throws {
        #if os(macOS)
            // Two scans: by the second, the first one's arguments are in the log.
            for _ in 0..<2 {
                let shell = RecordingShell()
                _ = await TartHealthProbe.systemLogMentionsAMFIKill(shell: shell, timeout: 60)
                let output = try XCTUnwrap(shell.results.withLock { $0.last })
                XCTAssertEqual(output.exitCode, 0, output.stderr)
                XCTAssertFalse(output.stdout.contains("log run noninteractively"), output.stdout)
            }
        #else
            throw XCTSkip("the unified log exists only on macOS")
        #endif
    }

    func testUnverifiableLaunchFallsBackToKilledOnLaunch() async {
        let health = await TartHealthProbe(
            shell: shell(versionThrows: true, log: nil), configuredPath: stubBinaryPath
        ).check()
        XCTAssertEqual(health, .killedOnLaunch)
    }

    func testRuntimeHealthAsksTheConfiguredTartPath() async {
        // The runtime's probe runs the configured binary on the injected shell, never a PATH lookalike.
        let fake = shell(version: result(0, stdout: "tart version 2.32.1"))
        let runtime = TartRuntime(tart: FakeTart(), bootTimeout: { 1 }, tartPath: stubBinaryPath, healthShell: fake)
        let health = await runtime.health()
        XCTAssertEqual(health, .ready)
        XCTAssertTrue(fake.calls.contains { $0.first == stubBinaryPath }, "\(fake.calls)")
    }

    // MARK: Repairs

    func testHealthyHasNoRepairs() {
        XCTAssertTrue(TartHealthProbe.repairs(for: .healthy).isEmpty)
    }

    func testMissingOffersOpenAIInstall() {
        let repairs = TartHealthProbe.repairs(for: .missing)
        XCTAssertEqual(repairs.count, 1)
        XCTAssertTrue(repairs[0].commands.contains(["brew", "install", "openai/tools/tart"]))
    }

    func testKilledOnLaunchReinstallsToPickUpAFixedBottle() {
        let repairs = TartHealthProbe.repairs(for: .killedOnLaunch)
        XCTAssertEqual(repairs.count, 1)
        XCTAssertTrue(repairs[0].title.lowercased().contains("reinstall"))
        XCTAssertTrue(repairs[0].commands.contains(["brew", "uninstall", "openai/tools/tart"]))
        XCTAssertTrue(repairs[0].commands.contains(["brew", "install", "openai/tools/tart"]))
        XCTAssertFalse(
            repairs.contains { $0.commandLine.contains("openai/cli") }, "no dead openai/cli rollback tap")
    }

    func testBrokenOffersReinstall() {
        let repairs = TartHealthProbe.repairs(for: .broken("boom"))
        XCTAssertEqual(repairs.count, 1)
        XCTAssertTrue(repairs[0].commands.contains(["brew", "install", "openai/tools/tart"]))
        XCTAssertFalse(repairs.contains { $0.commandLine.contains("openai/cli") })
    }

    func testCommandLineRendering() {
        let repair = TartHealthProbe.repairs(for: .missing)[0]
        XCTAssertEqual(
            repair.commandLine,
            "brew tap openai/tools && brew trust openai/tools && brew install openai/tools/tart"
        )
    }
}
