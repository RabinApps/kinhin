import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Reviewer findings on per-runner Unix users: no root write through a runner-controlled symlink, a buildx builder
/// and shared-cache directories each runner user can use, a sudoers stage an interrupted run cannot wedge, entry-wise
/// PATH rewriting, the session variables a job expects, and an unset HOME.
final class RunnerUserReviewFindingsTests: XCTestCase {
    private func bash(_ script: String) async throws -> ShellResult {
        try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 20)
    }

    private func scratch() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-review-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The prelude with `uname`, `sudo`, `launchctl` and the home lookup stubbed, as the user running the test.
    private func prelude(os: String, home: String) -> String {
        """
        set -euo pipefail
        HOME=\(RunnerBootstrap.shellQuote(home))
        \(RunnerBootstrap.runnerUserPrelude)
        kinhin_sudo=""
        kinhin_flutter_sdk=/nonexistent-kinhin-flutter
        uname() { echo \(os); }
        kinhin_home_of() { printf '%s' "/home/$1"; }
        sudo() { printf '%s\\n' "$@"; }
        launchctl() { shift 2; "$@"; }
        """
    }

    // MARK: R1: symlinks in the runner's home

    /// A symlink anywhere on a target path in the runner's home stops the copy before root writes through it.
    func testNoSymlinkRefusesALinkOnTheTargetPath() async throws {
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let home = dir.appendingPathComponent("home")
        try FileManager.default.createDirectory(
            at: home.appendingPathComponent(".local"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            atPath: home.appendingPathComponent(".local/share").path, withDestinationPath: "/etc")
        let script = """
            \(prelude(os: "Darwin", home: dir.path))
            kinhin_no_symlink \(RunnerBootstrap.shellQuote(home.path)) .config/mise
            if kinhin_no_symlink \(RunnerBootstrap.shellQuote(home.path)) .local/share/mise 2>/dev/null; then
              echo "a symlinked parent was accepted" >&2; exit 1
            fi
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let copy = RunnerBootstrap.toolchainHomeCopyScript(user: .init(index: 2))
        let check = try XCTUnwrap(copy.range(of: "kinhin_no_symlink \"$kinhin_user_home\" \"$kinhin_rel\""))
        let write = try XCTUnwrap(copy.range(of: "kinhin_copy_private \"$kinhin_template_home/$kinhin_rel\""))
        XCTAssertLessThan(check.lowerBound, write.lowerBound)
        XCTAssertTrue(copy.contains("kinhin_no_symlink \"$kinhin_user_home\" .kinhin-flutter"), copy)
    }

    /// A template copy over a runner-owned directory with no `config.sh` starts from an empty directory.
    func testTemplateCopyRemovesTheOldDirectoryFirst() throws {
        let setup = RunnerBootstrap.runnerDirectorySetupScript(
            user: .init(index: 2), directory: "/opt/actions-runner-2", template: "/opt/actions-runner")
        let remove = try XCTUnwrap(setup.range(of: "$kinhin_sudo rm -rf '/opt/actions-runner-2'\n"))
        let copy = try XCTUnwrap(setup.range(of: "$kinhin_sudo cp -a '/opt/actions-runner/.' '/opt/actions-runner-2'/"))
        XCTAssertLessThan(remove.lowerBound, copy.lowerBound)
    }

    // MARK: R2: buildx builder per runner user

    func testBuildxInstancesAndContextsAreCopiedButNotDockerCredentials() {
        let paths = RunnerBootstrap.toolchainHomePaths
        // `printf kinhin | shasum -a 256`: Docker names a context's directories by the SHA-256 of its name.
        let kinhinContext = "8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3"
        XCTAssertEqual(RunnerBootstrap.dockerContextDirectory, kinhinContext)
        XCTAssertTrue(paths.contains(".docker/buildx/instances/kinhin"), "\(paths)")
        XCTAssertTrue(paths.contains(".docker/contexts/meta/\(kinhinContext)"), "\(paths)")
        XCTAssertTrue(paths.contains(".docker/contexts/tls/\(kinhinContext)"), "\(paths)")
        for whole in [".docker", ".docker/config.json", ".docker/contexts", ".docker/contexts/tls", ".docker/buildx"] {
            XCTAssertFalse(paths.contains(whole), "\(whole) holds other contexts' keys or registry credentials")
        }
    }

    /// Only the `kinhin` context reaches the runner's home: another context's TLS client key stays in the template.
    func testCopyLeavesOtherDockerContextsKeysInTheTemplate() async throws {
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let template = dir.appendingPathComponent("template")
        let contexts = template.appendingPathComponent(".docker/contexts")
        let kinhin = RunnerBootstrap.dockerContextDirectory
        let fileManager = FileManager.default
        for sub in ["meta/\(kinhin)", "meta/other", "tls/other/docker"] {
            try fileManager.createDirectory(
                at: contexts.appendingPathComponent(sub), withIntermediateDirectories: true)
        }
        try Data("{}".utf8).write(to: contexts.appendingPathComponent("meta/\(kinhin)/meta.json"))
        try Data("secret".utf8).write(to: contexts.appendingPathComponent("tls/other/docker/key.pem"))
        let runnerHome = dir.appendingPathComponent("runner")
        try fileManager.createDirectory(at: runnerHome, withIntermediateDirectories: true)
        let script = """
            \(prelude(os: "Darwin", home: template.path))
            kinhin_home_of() { printf '%s' \(RunnerBootstrap.shellQuote(runnerHome.path)); }
            kinhin_as() { shift; "$@"; }
            runner_group="$(id -gn)"
            \(RunnerBootstrap.toolchainHomeCopyScript(user: .init(index: 2)))
            """.replacingOccurrences(of: "kinhin-r2:", with: "$(id -un):")
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let copied = runnerHome.appendingPathComponent(".docker/contexts")
        XCTAssertTrue(fileManager.fileExists(atPath: copied.appendingPathComponent("meta/\(kinhin)/meta.json").path))
        XCTAssertFalse(fileManager.fileExists(atPath: copied.appendingPathComponent("meta/other").path))
        XCTAssertFalse(fileManager.fileExists(atPath: copied.appendingPathComponent("tls/other").path))
    }

    // MARK: R3: shared caches

    func testEachRunnerUserGetsItsOwnSharedCacheDirectory() async throws {
        try XCTSkipIf(hostIsLinux, "simulates a macOS guest with BSD stat")
        let exports = RunnerBootstrap.cacheEnvExports(
            cacheEnvs: [ToolchainCacheEnv(variable: "GRADLE_USER_HOME", subdirectory: "gradle")],
            mountPath: "/mnt/cache")
        XCTAssertTrue(exports.hasSuffix("KINHIN_CACHE_MOUNT=\"/mnt/cache\""), exports)
        let setup = RunnerBootstrap.runnerDirectorySetupScript(
            user: .init(index: 2), directory: "/opt/actions-runner-2", template: nil)
        XCTAssertTrue(setup.contains("kinhin_cache_dirs kinhin-r2 || exit 1"), setup)
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let gradle = dir.appendingPathComponent("cache/gradle")
        try FileManager.default.createDirectory(at: gradle, withIntermediateDirectories: true)
        // The directories are real and owned by the user running the test, which stands in for the runner user;
        // `sudo` (and so `kinhin_as`) only prints its arguments.
        let script = """
            \(prelude(os: "Darwin", home: dir.path))
            KINHIN_CACHE_MOUNT=\(RunnerBootstrap.shellQuote(dir.appendingPathComponent("cache").path))
            GRADLE_USER_HOME=\(RunnerBootstrap.shellQuote(gradle.path))
            KINHIN_FORWARD_ENV="$KINHIN_FORWARD_ENV GRADLE_USER_HOME"
            kinhin_cache_dirs "$(id -un)"
            kinhin_as "$(id -un)" true
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let lines = result.stdout.split(separator: "\n").map(String.init)
        let own = gradle.appendingPathComponent(NSUserName()).path
        XCTAssertTrue(lines.contains("GRADLE_USER_HOME=\(own)"), "\(lines)")
        var isDirectory: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: own, isDirectory: &isDirectory) && isDirectory.boolValue)
        let mode = try FileManager.default.attributesOfItem(atPath: gradle.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o1777, "the shared parent is world-writable and sticky")
    }

    // MARK: R5: sudoers stage

    func testSudoersStageLeftByAnInterruptedRunIsRemovedFirst() throws {
        let script = RunnerBootstrap.runnerUserSudoersScript(.init(index: 2), sudo: true)
        let stage = "\"$kinhin_template_home/.kinhin-sudoers-2\""
        let remove = try XCTUnwrap(script.range(of: "$kinhin_sudo rm -f \(stage)\n"))
        let write = try XCTUnwrap(script.range(of: "(umask 077; printf"))
        XCTAssertLessThan(remove.lowerBound, write.lowerBound)
    }

    // MARK: R6, R8, R9: environment

    /// PATH is rewritten entry by entry: only entries under the template home move, not one that merely contains
    /// it; session variables are forwarded and moved to the runner's home.
    func testPathAndSessionVariablesAreRewrittenEntryByEntry() async throws {
        let script = """
            \(prelude(os: "Linux", home: "/home/admin"))
            kinhin_sudo=sudo
            PATH=/home/admin/bin:/x/home/admin/bin:/home/admin2/bin:/usr/bin
            JAVA_HOME=/home/admin/.local/share/mise/installs/java/21
            LANG=C.UTF-8
            export JAVA_HOME LANG
            unset ANDROID_HOME
            kinhin_as kinhin-r1 true
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let lines = result.stdout.split(separator: "\n").map(String.init)
        let expectedPath = "PATH=/home/kinhin-r1/bin:/x/home/admin/bin:/home/admin2/bin:/usr/bin"
        XCTAssertTrue(lines.contains(expectedPath), "\(lines)")
        XCTAssertTrue(lines.contains("JAVA_HOME=/home/kinhin-r1/.local/share/mise/installs/java/21"), "\(lines)")
        XCTAssertTrue(lines.contains("LANG=C.UTF-8"), "\(lines)")
        XCTAssertFalse(lines.contains { $0.hasPrefix("ANDROID_HOME=") }, "unset variables are not invented")
    }

    func testUnsetHomeIsTakenFromTheUserDatabase() async throws {
        let script = """
            set -euo pipefail
            unset HOME
            \(RunnerBootstrap.runnerUserPrelude)
            printf '%s' "$kinhin_template_home"
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(result.stdout, NSHomeDirectoryForUser(NSUserName()))
    }

    // MARK: R7, R11

    func testIsolatedContainerJitMakesNoWorkDirectoryOrPidFile() throws {
        let block = RunnerBootstrap.isolatedJitRunnerBlock(
            user: .init(index: 2), encodedJitConfig: "abc", directory: "/opt/actions-runner-2",
            templateDirectory: "/opt/actions-runner", workFolder: nil, pidFile: nil)
        XCTAssertFalse(block.contains("/opt/work-2"), block)
        XCTAssertFalse(block.contains(".pid"), block)
    }

    func testFvmCacheIsCopiedAndItsLinksRepointed() {
        XCTAssertTrue(RunnerBootstrap.toolchainHomePaths.contains("fvm"))
        let copy = RunnerBootstrap.toolchainHomeCopyScript(user: .init(index: 2))
        XCTAssertTrue(copy.contains("\"$kinhin_template_home\" \"$kinhin_user_home\""), copy)
        XCTAssertTrue(RunnerBootstrap.runnerUserPrelude.contains("sh -c 'find \"$1\" -type l"))
    }

    /// Every isolated runner's directory, cache directories included, is prepared before any runner starts, so a
    /// running runner cannot pre-create another runner's cache directory during that runner's setup.
    func testEveryRunnerDirectoryIsPreparedBeforeAnyRunnerStarts() throws {
        let runners = (1...2).map { index in
            RunnerBootstrap.IsolatedJitRunner(
                user: .init(index: index), encodedJitConfig: "cfg\(index)", directory: "/opt/actions-runner-\(index)",
                templateDirectory: "/opt/actions-runner", workFolder: nil, pidFile: nil)
        }
        let script = RunnerBootstrap.isolatedJitRunnersBlock(runners)
        let lastSetup = try XCTUnwrap(script.range(of: "kinhin_cache_dirs kinhin-r2", options: .backwards))
        let firstStart = try XCTUnwrap(script.range(of: "runner_pid=$!"))
        XCTAssertLessThan(lastSetup.upperBound, firstStart.lowerBound, script)
    }

    /// fvm's cache is on the shared cache by default, so a runner's copy of the baked SDK is made from it.
    func testFvmCacheDefaultsToTheSharedCacheAndIsForwarded() {
        let prelude = RunnerBootstrap.runnerUserPrelude
        XCTAssertTrue(prelude.contains("FVM_CACHE_PATH=\"$KINHIN_CACHE_MOUNT/fvm\""), prelude)
        XCTAssertTrue(prelude.contains("KINHIN_FORWARD_ENV:-} FVM_CACHE_PATH"), prelude)
    }
}
