import XCTest

@testable import KinhinKit

/// The reaper against real Seatbelt sandboxes made with `sandbox-exec`, so it needs no `srt`.
final class SandboxReaperTests: XCTestCase {
    private var base: URL!
    private var directory: SandboxTaskDirectory!
    private var reaper: SandboxReaper!
    private var processes: [Process] = []

    override func setUp() async throws {
        #if !os(macOS)
            throw XCTSkip("Seatbelt is macOS only")
        #endif
        base = TaskTestDates.temporaryDirectory()
        directory = SandboxTaskDirectory(root: base.appendingPathComponent("run", isDirectory: true))
        try directory.create()
        reaper = SandboxReaper(directory: directory)
    }

    override func tearDown() {
        for process in processes where process.isRunning { process.terminate() }
        processes = []
        // Scratch directory; a leftover is harmless.
        if let base { try? FileManager.default.removeItem(at: base) }
    }

    private func resolved(_ url: URL) -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(url.path, &buffer) != nil else { return url.path }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// Starts `argv` denied the reading of `denied`, and returns once it has printed its first line.
    private func spawn(denying denied: [URL], _ argv: [String]) throws -> (Process, String) {
        let rules = denied.map { "(deny file-read-data (literal \"\(resolved($0))\"))" }.joined()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        process.arguments = ["-p", "(version 1)(allow default)\(rules)"] + argv
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        processes.append(process)
        let line = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        return (process, line.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private let sleeper = ["/bin/sh", "-c", "echo up; exec sleep 30"]

    func testADetachedChildOfTheRunIsFoundAndKilled() throws {
        try reaper.prepare()
        // The parent exits at once; the child starts its own session, so no process group reaches it.
        let (parent, line) = try spawn(
            denying: [reaper.outside],
            [
                "/usr/bin/perl", "-MPOSIX", "-e",
                """
                $| = 1; if (my $c = fork) { print "$c\\n"; exit }
                POSIX::setsid(); close STDOUT; sleep 30
                """,
            ])
        parent.waitUntilExit()
        let child = try XCTUnwrap(pid_t(line), line)
        defer { kill(child, SIGKILL) }
        XCTAssertEqual(kill(child, 0), 0, "positive control")
        // The child may not have called setsid yet; it is the same sandbox either way.
        XCTAssertEqual(reaper.reap(), [child])
        for _ in 0..<100 where kill(child, 0) == 0 { usleep(20_000) }
        XCTAssertNotEqual(kill(child, 0), 0, "the child survived")
    }

    func testOtherProcessesAreLeftAlone() throws {
        let (older, _) = try spawn(denying: [directory.outsideMarker.deletingLastPathComponent()], sleeper)
        usleep(1_100_000)
        try reaper.prepare()
        // Unsandboxed: reads both markers.
        let (plain, _) = try spawn(denying: [], sleeper)
        // Another run's sandbox: reads neither.
        let (other, _) = try spawn(denying: [reaper.inside, reaper.outside], sleeper)
        XCTAssertEqual(reaper.reap(), [])
        for process in [older, plain, other] { XCTAssertTrue(process.isRunning) }
    }

    /// Each of these is unsandboxed for a moment, then sandboxed like another run's process.
    func testAProcessStillEnteringItsSandboxIsLeftAlone() async throws {
        try reaper.prepare()
        let reaper = try XCTUnwrap(reaper)
        let reaping = Task.detached {
            var ended: [pid_t] = []
            while !Task.isCancelled { ended += reaper.reap() }
            return ended
        }
        for _ in 0..<300 {
            let (process, _) = try spawn(
                denying: [reaper.inside, reaper.outside], ["/bin/sh", "-c", "echo up"])
            process.waitUntilExit()
            XCTAssertEqual(process.terminationReason, .exit)
        }
        reaping.cancel()
        let ended = await reaping.value
        XCTAssertEqual(ended, [])
    }

    func testAProcessOlderThanTheRunIsLeftAlone() throws {
        try Data().write(to: reaper.outside)
        let (older, _) = try spawn(denying: [reaper.outside], sleeper)
        usleep(100_000)
        try reaper.prepare()
        XCTAssertEqual(reaper.reap(), [])
        XCTAssertTrue(older.isRunning)
    }

    func testWithoutMarkersNothingIsTouched() throws {
        let (process, _) = try spawn(denying: [], sleeper)
        XCTAssertEqual(reaper.reap(), [])
        XCTAssertTrue(process.isRunning)
    }

    func testTheSweepEndsTheProcessesOfARunWhoseOwnerDied() throws {
        try reaper.prepare()
        try Data().write(to: directory.root.appendingPathComponent(TaskSecretFiles.ownerLockName))
        let (left, _) = try spawn(denying: [reaper.outside], sleeper)
        TaskSecretFiles.sweep(base)
        left.waitUntilExit()
        XCTAssertEqual(left.terminationReason, .uncaughtSignal)
    }
}
