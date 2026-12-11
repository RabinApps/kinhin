import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ShellTests: XCTestCase {
    func testShellCapturesStdout() async throws {
        let result = try await Shell().run(["/bin/echo", "kinhin-test-123"], cwd: nil, timeout: 10)
        XCTAssertTrue(result.succeeded)
        XCTAssertTrue(result.stdout.contains("kinhin-test-123"))
    }

    func testShellCapturesStderrAndExitCode() async throws {
        let result = try await Shell().run(["/bin/sh", "-c", "echo oops >&2; exit 3"], cwd: nil, timeout: 10)
        XCTAssertEqual(result.exitCode, 3)
        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.stderr.contains("oops"))
    }

    /// Regression: the result used to be read while a pipe's last chunk was still in flight, so a short stderr line
    /// from a fast-exiting child could come back empty under load. Many concurrent short children reproduce it.
    func testShellNeverLosesShortStderrUnderConcurrency() async throws {
        let shell = Shell()
        let lost = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<16 {
                group.addTask {
                    var missing = 0
                    for _ in 0..<250 {
                        let result = try? await shell.run(
                            ["/bin/sh", "-c", "echo fail-marker-line >&2; exit 1"], cwd: nil, timeout: 30)
                        if result?.stderr.contains("fail-marker-line") != true { missing += 1 }
                    }
                    return missing
                }
            }
            var total = 0
            for await count in group { total += count }
            return total
        }
        XCTAssertEqual(lost, 0, "stderr was missing from \(lost) of 4000 runs")
    }

    /// Regression: on Linux each run left its pipes' read ends open, until a long-lived process ran out.
    func testShellRunsDoNotLeakDescriptors() async throws {
        let shell = Shell()
        let before = try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count
        for _ in 0..<100 {
            _ = try await shell.run(
                ["/bin/sh", "-c", "cat; echo err >&2"], input: Data("in".utf8), cwd: nil, timeout: 30)
        }
        let after = try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count
        // Other work in this process may open a few of its own; a leak adds at least one per run.
        XCTAssertLessThan(after - before, 50, "\(after - before) descriptors left open by 100 runs")
    }

    func testShellTimeoutReturns124() async throws {
        let result = try await Shell().run(["/bin/sleep", "5"], cwd: nil, timeout: 0.5)
        XCTAssertEqual(result.exitCode, 124, "watchdog must mark timed-out processes")
    }

    /// A child that traps SIGTERM must still be killed once the grace period
    /// passes, instead of hanging the caller for its whole lifetime.
    func testShellKillsChildThatIgnoresSIGTERM() async throws {
        let clock = ContinuousClock()
        let elapsed = try await clock.measure {
            let result = try await Shell(killGracePeriod: 0.5).run(
                ["/bin/sh", "-c", "trap '' TERM; while :; do sleep 1; done"], cwd: nil, timeout: 0.5)
            XCTAssertEqual(result.exitCode, 124)
        }
        XCTAssertLessThan(elapsed, .seconds(10), "SIGKILL escalation must end a SIGTERM-ignoring child")
    }

    /// Cancelling the surrounding task terminates the still-running child and
    /// throws CancellationError promptly — the caller never waits out the
    /// child's own timeout. This is what lets a detached engine lifecycle
    /// exit at once instead of sitting out a registration script.
    func testShellCancellationTerminatesRunningChild() async throws {
        let clock = ContinuousClock()
        let started = Date()
        let elapsed = try await clock.measure {
            do {
                // Child would run 60s; its own timeout is even longer.
                let task = Task {
                    try await Shell().run(["/bin/sleep", "60"], cwd: nil, timeout: 120)
                }
                // Wait until the child is actually running so the cancel
                // lands on a live process, not a not-yet-launched one.
                try await Task.sleep(for: .milliseconds(300))
                task.cancel()
                _ = try await task.value
                XCTFail("expected CancellationError")
            } catch is CancellationError {
                // expected
            }
        }
        XCTAssertLessThan(elapsed, .seconds(10), "cancellation must terminate the child, not wait it out")
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    /// Pin the not-cancelled path: the command finishing normally (even well
    /// before any timeout) keeps its exit code — cancellation handling must
    /// not turn late completions into CancellationError.
    func testShellNormalCompletionUnaffectedByCancellationHandler() async throws {
        let result = try await Shell().run(["/bin/sh", "-c", "sleep 0.3; echo done"], cwd: nil, timeout: 30)
        XCTAssertTrue(result.succeeded)
        XCTAssertTrue(result.stdout.contains("done"))
    }

    func testShellLaunchFailureThrows() async {
        do {
            _ = try await Shell().run(["/nonexistent/binary-xyz"], cwd: nil, timeout: 5)
            XCTFail("expected launch failure")
        } catch let error as ShellError {
            guard case .launchFailed = error else { return XCTFail("wrong error") }
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }

    /// A background child holds the pipes open after its parent is gone, or while the parent waits for it: cancelling
    /// reaches the whole group.
    func testCancellingAProcessGroupShellStopsTheChildsChildren() async throws {
        for script in ["sleep 60 & wait", "sleep 60 &"] {
            let started = Date()
            let task = Task {
                try await Shell.processGroup.run(["/bin/sh", "-c", script], cwd: nil, timeout: 120)
            }
            try await Task.sleep(for: .milliseconds(300))
            task.cancel()
            do {
                _ = try await task.value
                XCTFail("expected CancellationError: \(script)")
            } catch is CancellationError {
                // expected
            }
            XCTAssertLessThan(Date().timeIntervalSince(started), 10, script)
        }
    }

    func testOutputPastTheLimitStopsTheChild() async throws {
        let started = Date()
        do {
            _ = try await Shell.$outputLimit.withValue(100_000) {
                try await Shell().run(["/bin/sh", "-c", "exec yes"], cwd: nil, timeout: 60)
            }
            XCTFail("expected the limit to be enforced")
        } catch ShellError.outputLimitExceeded(let limit) {
            XCTAssertEqual(limit, 100_000)
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 20)
    }

    func testRetainedOutputLimitStreamsEverythingButKeepsOnlyTheCap() async throws {
        let streamed = Mutex(0)
        let result = try await Shell.$retainedOutputLimit.withValue(1_000) {
            try await Shell().run(
                ["/bin/sh", "-c", "head -c 50000 /dev/zero | tr '\\0' a"], input: Data(), cwd: nil, timeout: 60,
                onStdout: { chunk in streamed.withLock { $0 += chunk.utf8.count } })
        }
        XCTAssertEqual(streamed.withLock { $0 }, 50_000)
        XCTAssertEqual(result.stdout.utf8.count, 1_000)
    }
}
