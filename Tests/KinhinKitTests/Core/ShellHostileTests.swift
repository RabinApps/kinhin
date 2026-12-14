import XCTest

@testable import KinhinKit

/// Children that misbehave on purpose: ignoring SIGTERM, leaving the group, holding pipes, writing without end.
final class ShellHostileTests: XCTestCase {
    private final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var pieces: [String] = []
        func add(_ piece: String) { lock.withLock { pieces.append(piece) } }
        var joined: String { lock.withLock { pieces.joined() } }
    }

    private func scratchFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-hostile-\(UUID().uuidString)")
    }

    private func pid(in file: URL) -> pid_t? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func isGone(_ pid: pid_t) async throws -> Bool {
        for _ in 0..<20 {
            if kill(pid, 0) != 0 { return true }
            try await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    /// The child dies on SIGTERM; its child traps it (and so does the `sleep` it execs into), and holds the pipes.
    private func stubbornGrandchild(pidFile: URL) -> [String] {
        let inner = "trap '' TERM; echo $$ > \(pidFile.path); exec sleep 30"
        return ["/bin/sh", "-c", "sh -c \"\(inner)\" & wait"]
    }

    // MARK: 1. a grandchild that traps SIGTERM

    func testTimeoutKillsAGrandchildThatTrapsSIGTERM() async throws {
        let pidFile = scratchFile()
        defer { try? FileManager.default.removeItem(at: pidFile) }
        let shell = Shell(killGracePeriod: 0.5, killsProcessGroup: true, drainPeriod: 10)
        let started = Date()
        let result = try await shell.run(stubbornGrandchild(pidFile: pidFile), cwd: nil, timeout: 0.7)
        XCTAssertEqual(result.exitCode, 124)
        XCTAssertLessThan(
            Date().timeIntervalSince(started), 5, "bounded by the grace period, not the grandchild's sleep")
        let grandchild = try XCTUnwrap(pid(in: pidFile))
        let gone = try await isGone(grandchild)
        XCTAssertTrue(gone, "the group was not killed after the grace period")
        if !gone { kill(grandchild, SIGKILL) }
    }

    func testCancellationKillsAGrandchildThatTrapsSIGTERM() async throws {
        let pidFile = scratchFile()
        defer { try? FileManager.default.removeItem(at: pidFile) }
        let shell = Shell(killGracePeriod: 0.5, killsProcessGroup: true, drainPeriod: 10)
        let argv = stubbornGrandchild(pidFile: pidFile)
        let started = Date()
        let task = Task { try await shell.run(argv, cwd: nil, timeout: 120) }
        try await Task.sleep(for: .milliseconds(700))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected CancellationError")
        } catch is CancellationError {}
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        let grandchild = try XCTUnwrap(pid(in: pidFile))
        let gone = try await isGone(grandchild)
        XCTAssertTrue(gone, "the group was not killed after the grace period")
        if !gone { kill(grandchild, SIGKILL) }
    }

    /// A grandchild that leaves the group cannot be reached; the run must still return, within the drain period.
    func testAGrandchildThatLeavesTheGroupDoesNotHangEitherShell() async throws {
        for shell in [
            Shell(killGracePeriod: 0.3, drainPeriod: 0.5),
            Shell(killGracePeriod: 0.3, killsProcessGroup: true, drainPeriod: 0.5),
        ] {
            let pidFile = scratchFile()
            defer { try? FileManager.default.removeItem(at: pidFile) }
            let started = Date()
            let result = try await shell.run(
                ["/bin/bash", "-c", "set -m; sleep 8 & echo $! > \(pidFile.path); echo done"], cwd: nil, timeout: 30)
            XCTAssertEqual(result.stdout, "done\n")
            XCTAssertLessThan(Date().timeIntervalSince(started), 4)
            if let leaver = pid(in: pidFile) { kill(leaver, SIGKILL) }
        }
    }

    // MARK: 2. normal exit while a grandchild holds the pipes

    func testNormalExitWithADaemonisedGrandchildReturnsWithinTheDrainPeriod() async throws {
        let started = Date()
        let result = try await Shell(killGracePeriod: 0.3, drainPeriod: 0.5).run(
            ["/bin/sh", "-c", "sleep 8 & echo out; echo err >&2; exit 3"], cwd: nil, timeout: 30)
        XCTAssertEqual(result.exitCode, 3)
        XCTAssertEqual(result.stdout, "out\n")
        XCTAssertEqual(result.stderr, "err\n")
        XCTAssertLessThan(Date().timeIntervalSince(started), 4)
    }

    func testAbandonedPipesDoNotLeakDescriptors() async throws {
        let shells = [
            Shell(killGracePeriod: 0.3, drainPeriod: 0.05),
            Shell(killGracePeriod: 0.3, killsProcessGroup: true, drainPeriod: 0.05),
        ]
        func openDescriptors() throws -> Int { try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count }
        let before = try openDescriptors()
        for run in 0..<60 {
            _ = try await shells[run % 2].run(
                ["/bin/sh", "-c", "sleep 2 & echo out; echo err >&2"], input: Data("in".utf8), cwd: nil, timeout: 30)
        }
        // The readers of the Linux build close their pipe a moment after being abandoned.
        try await Task.sleep(for: .milliseconds(500))
        let after = try openDescriptors()
        XCTAssertLessThan(after - before, 50, "\(after - before) descriptors left open by 200 runs")
    }

    // MARK: 3. endless output

    func testEndlessStdoutWithoutNewlinesIsStoppedAtTheLimit() async throws {
        let started = Date()
        do {
            _ = try await Shell.$outputLimit.withValue(200_000) {
                try await Shell(killGracePeriod: 0.5, killsProcessGroup: true, drainPeriod: 1).run(
                    ["/bin/sh", "-c", "yes | tr -d '\\n'"], cwd: nil, timeout: 60)
            }
            XCTFail("expected the limit to be enforced")
        } catch ShellError.outputLimitExceeded(let limit) {
            XCTAssertEqual(limit, 200_000)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    func testEndlessStderrIsStoppedAtTheLimit() async throws {
        let started = Date()
        do {
            _ = try await Shell.$outputLimit.withValue(100_000) {
                try await Shell().run(["/bin/sh", "-c", "exec yes >&2"], cwd: nil, timeout: 60)
            }
            XCTFail("expected the limit to be enforced")
        } catch ShellError.outputLimitExceeded {}
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    func testTheLimitCountsStdoutAndStderrTogether() async throws {
        do {
            _ = try await Shell.$outputLimit.withValue(100_000) {
                try await Shell().run(
                    ["/bin/sh", "-c", "head -c 60000 /dev/zero; head -c 60000 /dev/zero >&2"], cwd: nil, timeout: 30)
            }
            XCTFail("expected the limit to be enforced")
        } catch ShellError.outputLimitExceeded {}
    }

    func testOutputUnderTheLimitIsReturnedWhole() async throws {
        let result = try await Shell.$outputLimit.withValue(100_000) {
            try await Shell().run(["/bin/sh", "-c", "head -c 100000 /dev/zero | tr '\\0' a"], cwd: nil, timeout: 30)
        }
        XCTAssertEqual(result.stdout.count, 100_000)
    }

    func testRetainedOutputKeepsOnlyTheTailOfAHugeStream() async throws {
        let result = try await Shell.$retainedOutputBytes.withValue(1000) {
            try await Shell().run(
                ["/bin/sh", "-c", "head -c 5000000 /dev/zero | tr '\\0' a; echo END; echo ERR >&2"], cwd: nil,
                timeout: 60)
        }
        XCTAssertEqual(result.stdout.count, 1000)
        XCTAssertTrue(result.stdout.hasSuffix("aaaEND\n"))
        XCTAssertEqual(result.stderr, "ERR\n")
    }

    /// The streamed pieces must add up to the result's stdout, even for bytes that are not valid UTF-8.
    func testStreamedPiecesMatchTheResultForInvalidUTF8() async throws {
        let script =
            "printf 'a\\377b\\200\\200c\\342\\202'; sleep 0.1; printf '\\254z\\360\\237'; sleep 0.1; printf '\\230\\200!'"
        let collector = Collector()
        let result = try await Shell().run(
            ["/bin/sh", "-c", script], input: Data(), cwd: nil, timeout: 10, onStdout: { collector.add($0) })
        XCTAssertEqual(collector.joined, result.stdout)
    }

    func testAnIncompleteCharacterAtTheEndOfStdoutIsStillStreamed() async throws {
        let collector = Collector()
        let result = try await Shell().run(
            ["/bin/sh", "-c", "printf 'a\\342\\202'"], input: Data(), cwd: nil, timeout: 10,
            onStdout: { collector.add($0) })
        XCTAssertEqual(
            collector.joined, result.stdout, "bytes held back for a character that never completed were lost")
    }

    // MARK: 4. environment

    /// Documents the actual behaviour: a child inherits the daemon's whole environment, including any token
    /// variable. docs/security.md does not claim otherwise; this pins it so a change is a conscious one.
    func testChildInheritsTheCallersEnvironment() async throws {
        setenv("KINHIN_TOKEN_HOSTILE_TEST", "s3cret-value", 1)
        defer { unsetenv("KINHIN_TOKEN_HOSTILE_TEST") }
        let result = try await Shell().run(["/usr/bin/env"], cwd: nil, timeout: 10)
        XCTAssertTrue(result.stdout.contains("KINHIN_TOKEN_HOSTILE_TEST=s3cret-value"))
    }

    // MARK: 5. stdin nobody reads

    func testTimeoutReturnsForAChildThatNeverReadsALargeStdin() async throws {
        let started = Date()
        let result = try await Shell(killGracePeriod: 0.5).run(
            ["/bin/sleep", "30"], input: Data(repeating: 0x61, count: 4_000_000), cwd: nil, timeout: 0.5)
        XCTAssertEqual(result.exitCode, 124)
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testCancellationReturnsForAChildThatNeverReadsALargeStdin() async throws {
        let started = Date()
        let task = Task {
            try await Shell(killGracePeriod: 0.5).run(
                ["/bin/sleep", "30"], input: Data(repeating: 0x61, count: 4_000_000), cwd: nil, timeout: 60)
        }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected CancellationError")
        } catch is CancellationError {}
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }
}
