import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Per-runner copies and shared-cache directories, run for real in a scratch directory as the user running the test
/// (`kinhin_as` runs the command directly): a copy is published only with its links already re-pointed.
final class RunnerUserCopyAndCacheTests: XCTestCase {
    private func bash(_ script: String) async throws -> ShellResult {
        try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 20)
    }

    private func scratch() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-copy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Resolve /var → /private/var, so the paths the script prints match the ones the test builds.
        return dir.resolvingSymlinksInPath()
    }

    /// The prelude as the current user, with `kinhin_as USER CMD…` running CMD directly.
    private func prelude(home: String) -> String {
        """
        set -euo pipefail
        HOME=\(RunnerBootstrap.shellQuote(home))
        \(RunnerBootstrap.runnerUserPrelude)
        kinhin_sudo=""
        kinhin_flutter_sdk=/nonexistent-kinhin-flutter
        uname() { echo Darwin; }
        kinhin_as() { shift; "$@"; }
        """
    }

    // MARK: symlinks re-pointed before publication (4821144954)

    /// A link into the template home already points at the runner's home when the copy appears; when re-pointing
    /// fails, no copy appears, so the next run's existence check copies (and re-points) again.
    func testCopyIsPublishedOnlyWithItsLinksRepointed() async throws {
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let fileManager = FileManager.default
        let template = dir.appendingPathComponent("template")
        let runner = dir.appendingPathComponent("runner")
        let versions = template.appendingPathComponent("fvm/versions/3.24.0")
        try fileManager.createDirectory(at: versions, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: runner, withIntermediateDirectories: true)
        try fileManager.createSymbolicLink(
            atPath: template.appendingPathComponent("fvm/default").path, withDestinationPath: versions.path)
        let quote = RunnerBootstrap.shellQuote
        let ok = runner.appendingPathComponent("fvm").path
        let bad = runner.appendingPathComponent("fvm-bad").path
        let script = """
            \(prelude(home: template.path))
            kinhin_copy_private \(quote(template.path + "/fvm")) \(quote(ok)) "$(id -un)" \
              \(quote(template.path)) \(quote(runner.path))
            kinhin_as() { return 1; }
            if kinhin_copy_private \(quote(template.path + "/fvm")) \(quote(bad)) "$(id -un)" \
              \(quote(template.path)) \(quote(runner.path)); then
              echo "a copy whose links could not be re-pointed was published" >&2; exit 1
            fi
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(
            try fileManager.destinationOfSymbolicLink(atPath: ok + "/default"),
            runner.appendingPathComponent("fvm/versions/3.24.0").path)
        XCTAssertFalse(fileManager.fileExists(atPath: bad), "published before its links were re-pointed")
        XCTAssertFalse(fileManager.fileExists(atPath: bad + ".kinhin-partial"), "staging left behind")
    }

    // MARK: cache directories another runner made (4821144944)

    /// A runner's cache directory that is already there is used only when it is a real directory that runner owns:
    /// an earlier runner's job could have made it in the sticky parent before this runner's block ran.
    func testCacheDirectoryOwnedByAnotherUserOrASymlinkIsRefused() async throws {
        try XCTSkipIf(hostIsLinux, "simulates a macOS guest with BSD stat")
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let fileManager = FileManager.default
        let gradle = dir.appendingPathComponent("cache/gradle")
        // Made by the user running the test, so owned by it and not by `kinhin-r9`.
        try fileManager.createDirectory(
            at: gradle.appendingPathComponent("kinhin-r9"), withIntermediateDirectories: true)
        try fileManager.createSymbolicLink(
            atPath: gradle.appendingPathComponent("kinhin-r8").path, withDestinationPath: dir.path)
        try fileManager.createDirectory(
            at: gradle.appendingPathComponent(NSUserName()), withIntermediateDirectories: true)
        let quote = RunnerBootstrap.shellQuote
        let script = """
            \(prelude(home: dir.path))
            KINHIN_CACHE_MOUNT=\(quote(dir.appendingPathComponent("cache").path))
            GRADLE_USER_HOME=\(quote(gradle.path))
            KINHIN_FORWARD_ENV="$KINHIN_FORWARD_ENV GRADLE_USER_HOME"
            for intruded in kinhin-r9 kinhin-r8; do
              if kinhin_cache_dirs "$intruded" 2>/dev/null; then
                echo "$intruded: a cache directory it does not own was accepted" >&2; exit 1
              fi
            done
            kinhin_cache_dirs "$(id -un)"
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let setup = RunnerBootstrap.runnerDirectorySetupScript(
            user: .init(index: 2), directory: "/opt/actions-runner-2", template: nil)
        XCTAssertTrue(setup.contains("kinhin_cache_dirs kinhin-r2 || exit 1"), setup)
        XCTAssertTrue(RunnerBootstrap.runnerUserPrelude.contains("$kinhin_sudo mkdir \"$kinhin_cdir\""))
    }

    // MARK: fvm with the shared cache (4821144946)

    /// With `FVM_CACHE_PATH` on the shared cache, the runner's own subdirectory gets the baked SDK and the global
    /// version, re-pointed at its copy; a `versions` or `default` someone else planted is not copied.
    func testRunnerFvmCacheHasTheBakedSdkAndGlobalVersion() async throws {
        try XCTSkipIf(hostIsLinux, "simulates a macOS guest with BSD stat")
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let fileManager = FileManager.default
        let fvm = dir.appendingPathComponent("cache/fvm")
        let sdk = fvm.appendingPathComponent("versions/3.24.0/bin")
        try fileManager.createDirectory(at: sdk, withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: sdk.appendingPathComponent("flutter"))
        try fileManager.createSymbolicLink(
            atPath: fvm.appendingPathComponent("default").path,
            withDestinationPath: fvm.appendingPathComponent("versions/3.24.0").path)
        let quote = RunnerBootstrap.shellQuote
        let script = """
            \(prelude(home: dir.path))
            KINHIN_CACHE_MOUNT=\(quote(dir.appendingPathComponent("cache").path))
            FVM_CACHE_PATH=\(quote(fvm.path))
            KINHIN_FORWARD_ENV="$KINHIN_FORWARD_ENV FVM_CACHE_PATH"
            kinhin_cache_dirs "$(id -un)"
            kinhin_owner_of() { case "$1" in */versions|*/default) echo intruder ;; *) stat -f %Su "$1" ;; esac; }
            mkdir "$FVM_CACHE_PATH/other"
            kinhin_fvm_cache other
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let own = fvm.appendingPathComponent(NSUserName())
        XCTAssertTrue(fileManager.fileExists(atPath: own.appendingPathComponent("versions/3.24.0/bin/flutter").path))
        XCTAssertEqual(
            try fileManager.destinationOfSymbolicLink(atPath: own.appendingPathComponent("default").path),
            own.appendingPathComponent("versions/3.24.0").path)
        let other = fvm.appendingPathComponent("other")
        // A missing link throws: nil means no `default` was made.
        let planted = try? fileManager.destinationOfSymbolicLink(atPath: other.appendingPathComponent("default").path)
        XCTAssertNil(planted, "a planted default was linked")
        XCTAssertFalse(fileManager.fileExists(atPath: other.appendingPathComponent("versions").path))
    }
}
