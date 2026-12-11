import XCTest

@testable import KinhinKit

/// A runner user's private Flutter SDK follows the shared SDK's revision: a version change reaches the copy, an
/// unchanged SDK is not copied again, and a failed copy fails the script.
final class RunnerFlutterCopyRevisionTests: XCTestCase {
    private func bash(_ script: String) async throws -> ShellResult {
        try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 60)
    }

    /// Runs `toolchainHomeCopyScript` for runner 2 with the Linux branch forced on, the copy's owner step and the
    /// home lookup stubbed, and the copy's home, SDK and revision directory taken from the test's directory.
    /// `moveFails` makes every `mv` fail, as a full disk or a vanished directory would.
    private func runCopy(sdk: String, home: String, revisions: String, moveFails: Bool = false) async throws
        -> ShellResult
    {
        let move = moveFails ? "mv() { return 1; }" : "mv() { if [ \"$1\" = -T ]; then shift; fi; command mv \"$@\"; }"
        let script = """
            set -euo pipefail
            \(RunnerBootstrap.runnerUserPrelude)
            kinhin_sudo=""
            kinhin_template_home=/nonexistent-kinhin-template
            kinhin_flutter_sdk=\(RunnerBootstrap.shellQuote(sdk))
            kinhin_flutter_rev_dir=\(RunnerBootstrap.shellQuote(revisions))
            kinhin_home_of() { printf '%s' \(RunnerBootstrap.shellQuote(home)); }
            uname() { echo Linux; }
            chown() { :; }
            \(move)
            runner_group=staff
            \(RunnerBootstrap.toolchainHomeCopyScript(user: .init(index: 2)))
            """
        return try await bash(script)
    }

    func testARunnerFlutterCopyFollowsTheSDKRevision() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-flutter-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let sdk = dir.appendingPathComponent("sdk").path
        let home = dir.appendingPathComponent("home").path
        let revisions = dir.appendingPathComponent("revisions").path
        let copy = home + "/.kinhin-flutter"
        let revFile = revisions + "/kinhin-r2"
        let sentinel = copy + "/sentinel"
        let identity = "-c user.email=test@example.com -c user.name=test"

        _ = try await bash(
            """
            set -e
            mkdir -p \(RunnerBootstrap.shellQuote(sdk + "/bin")) \(RunnerBootstrap.shellQuote(home))
            printf '#!/bin/sh\\n' > \(RunnerBootstrap.shellQuote(sdk + "/bin/flutter"))
            chmod +x \(RunnerBootstrap.shellQuote(sdk + "/bin/flutter"))
            git -C \(RunnerBootstrap.shellQuote(sdk)) init -q
            git -C \(RunnerBootstrap.shellQuote(sdk)) add -A
            git -C \(RunnerBootstrap.shellQuote(sdk)) \(identity) commit -q -m one
            """)
        let first = try await bash("git -C \(RunnerBootstrap.shellQuote(sdk)) rev-parse HEAD").stdout
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Missing copy: made, and its revision recorded where runner users cannot write it.
        let made = try await runCopy(sdk: sdk, home: home, revisions: revisions)
        XCTAssertTrue(made.succeeded, made.stderr)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy + "/bin/flutter"))
        XCTAssertEqual(try readString(revFile), first)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: home + "/.kinhin-flutter.new"), "the staging copy was left")

        // Same revision: the copy is left alone.
        try "kept".write(toFile: sentinel, atomically: true, encoding: .utf8)
        let unchanged = try await runCopy(sdk: sdk, home: home, revisions: revisions)
        XCTAssertTrue(unchanged.succeeded, unchanged.stderr)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sentinel), "an unchanged SDK was copied again")

        // The shared SDK moves to a new version: the copy is replaced and records the new revision.
        _ = try await bash("git -C \(RunnerBootstrap.shellQuote(sdk)) \(identity) commit -q --allow-empty -m two")
        let second = try await bash("git -C \(RunnerBootstrap.shellQuote(sdk)) rev-parse HEAD").stdout
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertNotEqual(first, second)
        let moved = try await runCopy(sdk: sdk, home: home, revisions: revisions)
        XCTAssertTrue(moved.succeeded, moved.stderr)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sentinel), "a stale copy was kept")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy + "/bin/flutter"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: home + "/.kinhin-flutter.old"), "the old copy was left")
        XCTAssertEqual(try readString(revFile), second)
    }

    /// A copy that cannot be made fails the script, so the instance is reported as not updated, and the revision is
    /// not advanced.
    func testAFailedCopyFailsTheScriptAndKeepsTheRevision() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-flutter-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let sdk = dir.appendingPathComponent("sdk").path
        let home = dir.appendingPathComponent("home").path
        let revisions = dir.appendingPathComponent("revisions").path
        let revFile = revisions + "/kinhin-r2"
        _ = try await bash(
            """
            set -e
            mkdir -p \(RunnerBootstrap.shellQuote(sdk + "/bin")) \(RunnerBootstrap.shellQuote(home)) \(RunnerBootstrap.shellQuote(revisions))
            printf '#!/bin/sh\\n' > \(RunnerBootstrap.shellQuote(sdk + "/bin/flutter"))
            chmod +x \(RunnerBootstrap.shellQuote(sdk + "/bin/flutter"))
            git -C \(RunnerBootstrap.shellQuote(sdk)) init -q
            git -C \(RunnerBootstrap.shellQuote(sdk)) add -A
            git -C \(RunnerBootstrap.shellQuote(sdk)) -c user.email=test@example.com -c user.name=test commit -q -m one
            printf 'old\\n' > \(RunnerBootstrap.shellQuote(revFile))
            mkdir \(RunnerBootstrap.shellQuote(home + "/.kinhin-flutter"))
            """)
        let result = try await runCopy(sdk: sdk, home: home, revisions: revisions, moveFails: true)
        XCTAssertFalse(result.succeeded, "a failed copy reported success")
        XCTAssertTrue(result.stderr.contains("could not copy the Flutter SDK for kinhin-r2"), result.stderr)
        XCTAssertEqual(try readString(revFile), "old")
    }

    private func readString(_ path: String) throws -> String {
        try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
