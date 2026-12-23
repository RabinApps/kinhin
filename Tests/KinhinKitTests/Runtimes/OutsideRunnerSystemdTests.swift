import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The helper's start on Linux, in a transient unit of the user's systemd, with its credential handed over through a
/// FIFO. A fake `systemd-run` reads the FIFO the way the unit would, so nothing here needs systemd.
final class OutsideRunnerSystemdTests: XCTestCase {
    private var top: URL!
    private let cli = URL(fileURLWithPath: "/opt/kinhin/kinhin")

    override func setUpWithError() throws {
        top = URL(fileURLWithPath: "/tmp").appendingPathComponent("kinhin-unit-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: top, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: top)  // scratch folder; a leftover is harmless
    }

    private func layout(_ name: String = "kinhin-bb-1") throws -> OutsideRunnerLayout {
        let directory = top.appendingPathComponent(name, isDirectory: true)
        try Paths.createPrivateDirectory(directory)
        return try OutsideRunnerLayout(directory: directory)
    }

    func testTheUnitIsNamedAfterTheInstanceAndAnUnsafeIDHasNone() {
        XCTAssertEqual(OutsideRunner.unitName(for: "kinhin-bb-3"), "kinhin-outside-kinhin-bb-3.service")
        XCTAssertEqual(OutsideRunner.unitName(for: "a.b_c-1"), "kinhin-outside-a.b_c-1.service")
        let tooLong = String(repeating: "a", count: 240)
        for unsafe in ["", "a b", "../x", "x;y", "x/y", "a\nb", "a$b", "a%i", "a\\x2d", tooLong] {
            XCTAssertNil(OutsideRunner.unitName(for: unsafe), unsafe)
        }
    }

    func testSystemdRunGetsItsOwnUnitAndNoSecret() throws {
        let layout = try layout()
        let root = layout.root.path
        let arguments = OutsideRunner.systemdRunArguments(
            systemdRun: "/usr/bin/systemd-run", unit: "kinhin-outside-kinhin-bb-1.service", layout: layout, cli: cli,
            environment: ["PATH": "/usr/bin:/bin", "HOME": "/home/ci"])
        XCTAssertEqual(
            arguments,
            [
                "/usr/bin/systemd-run", "--user", "--collect", "--quiet", "--unit",
                "kinhin-outside-kinhin-bb-1.service",
                "--property=KillMode=control-group", "--property=StandardInput=file:\(root)/start-input",
                "--property=StandardOutput=null", "--property=StandardError=append:\(root)/helper.log",
                "--working-directory=\(root)", "--setenv=HOME=/home/ci", "--setenv=PATH=/usr/bin:/bin", "--",
                "/opt/kinhin/kinhin", "__outside-runner", root,
            ])
        // Out of the runner's reach: its sandbox gets `control`.
        XCTAssertFalse(OutsideRunner.startInput(of: layout).path.hasPrefix(layout.control.path))
    }

    func testADollarInTheFolderReachesTheHelperAsOne() throws {
        let layout = try layout("kinhin$HOME")
        let arguments = OutsideRunner.systemdRunArguments(
            systemdRun: "/usr/bin/systemd-run", unit: "u.service", layout: layout, cli: cli, environment: [:])
        XCTAssertEqual(arguments.last, layout.root.path.replacingOccurrences(of: "$", with: "$$"))
        XCTAssertTrue(arguments.contains("--working-directory=\(layout.root.path)"), "a property is not expanded")
    }

    func testOnlyLinuxWithAUserSystemdStartsTheHelperInAUnit() async {
        let asked = Locked(0)
        func launcher(_ host: HostOS, answers: Bool) -> OutsideRunner.Launcher {
            OutsideRunner.Launcher(
                host: host, shell: FakeShell(),
                userSystemd: { _ in
                    asked.withLock { $0 += 1 }
                    return answers
                })
        }
        let onMac = await OutsideRunner.startsInUnit(launcher(.macOS, answers: true))
        XCTAssertFalse(onMac)
        XCTAssertEqual(asked.withLock { $0 }, 0, "a Mac does not even ask")
        let withSystemd = await OutsideRunner.startsInUnit(launcher(.linux, answers: true))
        XCTAssertTrue(withSystemd)
        let withoutSystemd = await OutsideRunner.startsInUnit(launcher(.linux, answers: false))
        XCTAssertFalse(withoutSystemd, "without it, the plain detached start")
    }

    func testTheProbeAsksTheUsersSystemd() async {
        let shell = FakeShell()
        let answers = await OutsideRunner.userSystemdAnswers(shell: shell, systemdRun: "/usr/bin/systemd-run")
        XCTAssertTrue(answers)
        XCTAssertEqual(shell.calls, [Daemon.systemctl + ["show-environment"]])
        let failing = FakeShell()
        failing.failAll = "Failed to connect to bus: No medium found"
        let failed = await OutsideRunner.userSystemdAnswers(shell: failing, systemdRun: "/usr/bin/systemd-run")
        XCTAssertFalse(failed)
        let untouched = FakeShell()
        let missing = await OutsideRunner.userSystemdAnswers(shell: untouched, systemdRun: nil)
        XCTAssertFalse(missing)
        XCTAssertEqual(untouched.calls, [])
    }

    func testTheCredentialGoesThroughTheFIFOAndNowhereElse() async throws {
        let layout = try layout()
        let shell = UnitShell(readsInput: true)
        let input = Data("kinhin-bb-1-r1\n{ws}||{r}|client|s3cr3t\n".utf8)
        try await OutsideRunner.launchUnit(layout, id: "kinhin-bb-1", input: input, cli: cli, shell: shell)
        try await waitUntil { shell.received == input }
        let arguments = try XCTUnwrap(shell.calls.first)
        XCTAssertFalse(arguments.joined(separator: " ").contains("s3cr3t"))
        XCTAssertTrue(arguments.contains("--unit"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: OutsideRunner.startInput(of: layout).path))
        var info = stat()
        XCTAssertEqual(lstat(layout.helperLog.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o600)
    }

    func testAUnitThatNeverReadsFailsTheStart() async throws {
        let layout = try layout()
        let shell = UnitShell(readsInput: false)
        do {
            try await OutsideRunner.launchUnit(
                layout, id: "kinhin-bb-1", input: Data("r\nb\n".utf8), cli: cli, shell: shell,
                patience: .milliseconds(200))
            XCTFail("a credential nobody took is a failed start")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("did not read its credential"), "\(error)")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: OutsideRunner.startInput(of: layout).path))
    }

    func testAFailedSystemdRunFailsTheStart() async throws {
        let layout = try layout()
        let shell = FakeShell()
        shell.failAll = "Unit kinhin-outside-kinhin-bb-1.service already exists."
        do {
            try await OutsideRunner.launchUnit(
                layout, id: "kinhin-bb-1", input: Data("r\nb\n".utf8), cli: cli, shell: shell)
            XCTFail("systemd-run failed")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("already exists"), "\(error)")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: OutsideRunner.startInput(of: layout).path))
    }

    func testAnUnsafeIDStartsNoUnit() async throws {
        let layout = try layout()
        let shell = FakeShell()
        do {
            try await OutsideRunner.launchUnit(layout, id: "a b", input: Data(), cli: cli, shell: shell)
            XCTFail("an unsafe id names no unit")
        } catch {}
        XCTAssertEqual(shell.calls, [])
    }

    func testStopEndsTheInstancesUnit() async {
        let shell = FakeShell()
        await OutsideRunner.stopUnit(id: "kinhin-bb-1", shell: shell)
        XCTAssertEqual(shell.calls, [Daemon.systemctl + ["stop", "kinhin-outside-kinhin-bb-1.service"]])
        let unsafe = FakeShell()
        await OutsideRunner.stopUnit(id: "../x", shell: unsafe)
        XCTAssertEqual(unsafe.calls, [])
    }

    func testTheHelperGetsOnlyTheKeptEnvironment() {
        let kept = OutsideRunner.helperEnvironment([
            "PATH": "/usr/bin", "HOME": "/home/ci", "KINHIN_SUPPORT_DIR": "/s", "AWS_SECRET_ACCESS_KEY": "x",
            "SSH_AUTH_SOCK": "/tmp/agent",
        ])
        XCTAssertEqual(kept, ["PATH": "/usr/bin", "HOME": "/home/ci", "KINHIN_SUPPORT_DIR": "/s"])
    }
}

/// `systemd-run` as far as stdin goes: the unit it starts opens the FIFO its arguments name and reads it to the end.
private final class UnitShell: ShellRunning, Sendable {
    private let state = Locked<(calls: [[String]], received: Data?)>(([], nil))
    private let readsInput: Bool

    init(readsInput: Bool) { self.readsInput = readsInput }

    var calls: [[String]] { state.withLock { $0.calls } }
    var received: Data? { state.withLock { $0.received } }

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        state.withLock { $0.calls.append(argv) }
        let prefix = "--property=StandardInput=file:"
        if readsInput, let fifo = argv.first(where: { $0.hasPrefix(prefix) })?.dropFirst(prefix.count) {
            let path = String(fifo)
            let state = state
            Thread.detachNewThread {
                let fd = systemOpen(path, O_RDONLY | O_CLOEXEC)
                guard fd >= 0 else { return }
                defer { _ = systemClose(fd) }
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 256)
                while true {
                    let count = buffer.withUnsafeMutableBytes { systemRead(fd, $0.baseAddress, $0.count) }
                    guard count > 0 else { break }
                    data.append(contentsOf: buffer[0..<count])
                }
                state.withLock { $0.received = data }
            }
        }
        return ShellResult(exitCode: 0, stdout: "", stderr: "")
    }
}
