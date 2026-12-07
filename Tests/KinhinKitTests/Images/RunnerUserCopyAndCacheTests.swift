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
}
