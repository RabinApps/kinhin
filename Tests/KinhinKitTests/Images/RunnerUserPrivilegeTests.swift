import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What a runner user in a shared guest can reach (`RunnerBootstrap+RunnerUser.swift`): how `kinhin_as` gets there
/// from a non-root SSH user, its own group and private home, the opt-in sudoers drop-in (`runner_user_sudo`), the
/// Docker group, the cache variables it inherits, and the scripts' registration order and download fallback.
final class RunnerUserPrivilegeTests: XCTestCase {
    private func linuxGiteaScript(sudo: Bool = false) -> String {
        RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: "T", labels: ["x"], name: "kinhin-1", runnerCount: 3,
            runnerUserSudo: sudo)
    }

    private func macGitHubScript(sudo: Bool = false) -> String {
        RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: true, name: "n",
            runnerCount: 2, runnerUserSudo: sudo)
    }

    // MARK: runuser through sudo (B1)

    /// A Tart Linux guest's SSH user is `admin`, not root, and `runuser` refuses callers that are not root, so
    /// `kinhin_as` must reach it through `$kinhin_sudo`. Runs the real prelude under bash with its own privilege
    /// check (`id -u`, this test process is not root): only `uname`, the home lookup and `sudo` itself are stubbed.
    /// `runuser` is not stubbed; it does not exist on macOS, so a direct call fails the test.
    func testLinuxKinhinAsReachesRunuserThroughSudoForANonRootCaller() async throws {
        try XCTSkipIf(getuid() == 0, "the privilege check needs a non-root caller")
        let script = """
            set -euo pipefail
            \(RunnerBootstrap.runnerUserPrelude)
            uname() { echo Linux; }
            kinhin_home_of() { printf '%s' "/home/$1"; }
            sudo() { printf 'sudo:%s\\n' "$1"; shift; printf '%s\\n' "$@"; }
            [ "$kinhin_sudo" = sudo ] || { echo "kinhin_sudo not set for a non-root caller" >&2; exit 1; }
            kinhin_as kinhin-r1 true
            """
        let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(result.succeeded, result.stderr)
        let lines = result.stdout.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.first, "sudo:runuser", "runuser must be run through sudo: \(lines)")
        XCTAssertEqual(Array(lines.dropFirst().prefix(3)), ["-u", "kinhin-r1", "--"], "\(lines)")
        XCTAssertTrue(
            RunnerBootstrap.runnerUserPrelude.contains("$kinhin_sudo runuser -u \"$kinhin_user\" -- \"$@\""))
    }

    // MARK: cache variables survive sudo (S7)

    /// The shared-cache exports reach the runner user as `env` assignments on both OSes, so sudo's `env_reset`
    /// (macOS `sudo -H -u`, and Linux's `sudo runuser`) cannot drop them. Unset variables are not invented.
    func testCacheExportsAreForwardedToTheRunnerUserOnBothOperatingSystems() async throws {
        try XCTSkipIf(getuid() == 0, "the Linux branch reaches runuser through sudo only for a non-root caller")
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-fwd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: cache)
        }
        let exports = RunnerBootstrap.cacheEnvExports(
            cacheEnvs: [
                ToolchainCacheEnv(variable: "NPM_CONFIG_CACHE", subdirectory: "npm"),
                ToolchainCacheEnv(variable: "GRADLE_USER_HOME", subdirectory: "gradle"),
            ], mountPath: cache.path)
        XCTAssertTrue(
            exports.contains("KINHIN_FORWARD_ENV=\"${KINHIN_FORWARD_ENV:-} NPM_CONFIG_CACHE GRADLE_USER_HOME\""),
            exports)
        for os in ["Darwin", "Linux"] {
            let script = """
                set -euo pipefail
                \(RunnerBootstrap.runnerUserPrelude)
                \(exports)
                unset GRADLE_USER_HOME
                uname() { echo \(os); }
                kinhin_home_of() { printf '%s' "/home/$1"; }
                id() { echo 601; }
                sudo() { printf '%s\\n' "$@"; }
                kinhin_as kinhin-r1 true
                """
            let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(result.succeeded, "\(os): \(result.stderr)")
            let lines = result.stdout.split(separator: "\n").map(String.init)
            // Each runner user gets its own subdirectory of the shared cache (a sibling's files are not writable).
            XCTAssertTrue(lines.contains("NPM_CONFIG_CACHE=\(cache.path)/npm/kinhin-r1"), "\(os): \(lines)")
            XCTAssertFalse(lines.contains { $0.hasPrefix("GRADLE_USER_HOME=") }, "\(os): unset variable forwarded")
            XCTAssertEqual(lines.last, "true", "\(os): the command must stay last: \(lines)")
        }
    }

    // MARK: own group, private home (S3, S4)

    func testEachRunnerUserGetsItsOwnGroupAndAPrivateHome() {
        let script = macGitHubScript()
        for index in 1...2 {
            let name = "kinhin-r\(index)"
            XCTAssertTrue(script.contains("useradd -m -U -s /bin/bash \(name)"), "Linux user group for \(index)")
            XCTAssertTrue(script.contains("dscl . -create /Groups/\(name) PrimaryGroupID \(600 + index)"), script)
            XCTAssertTrue(script.contains("dscl . -create /Users/\(name) PrimaryGroupID \(600 + index)"), script)
            XCTAssertTrue(script.contains("chown \(name):\(name) /Users/\(name)"), script)
            XCTAssertTrue(script.contains("chmod 0700 \"$(kinhin_home_of \(name))\""), "home not 0700 for \(index)")
        }
        XCTAssertFalse(script.contains("PrimaryGroupID 20"), "runner users must not share staff")
        XCTAssertFalse(script.contains(":staff"), "nothing is handed to the shared staff group")
        // macOS: the directory's group is the runner's own; the SSH user reads through an ACL entry.
        XCTAssertTrue(
            script.contains(
                "if [ \"$(uname -s)\" = Linux ]; then runner_group=\"$(id -gn)\"; else runner_group=kinhin-r2; fi"),
            script)
        XCTAssertTrue(
            script.contains(
                "chmod +a \"user:$(id -un) allow list,search,readattr,readextattr,readsecurity\" '/opt/actions-runner-2'"
            ), script)
        XCTAssertTrue(script.contains("$kinhin_sudo chmod -N '/opt/actions-runner-2'"), script)
        XCTAssertTrue(script.contains("dscl . -search /Groups PrimaryGroupID 602"), "GID collisions must be caught")
        XCTAssertTrue(script.contains("dscl . -search /Users UniqueID 602"), "UID collisions must be caught too")
    }

    // MARK: runner_user_sudo

    func testRunnerUserSudoOffRemovesAnyDropInAndWritesNone() {
        for script in [macGitHubScript(sudo: false), linuxGiteaScript(sudo: false)] {
            XCTAssertTrue(script.contains("$kinhin_sudo rm -f /etc/sudoers.d/kinhin-r2"), script)
            XCTAssertFalse(script.contains("NOPASSWD"), "no sudo by default")
            XCTAssertFalse(script.contains("visudo"), script)
        }
        // The default is off.
        XCTAssertEqual(
            RunnerBootstrap.registrationScript(
                configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: true, name: "n",
                runnerCount: 2),
            macGitHubScript(sudo: false))
    }

    func testRunnerUserSudoOnWritesAVisudoCheckedRootOwnedDropIn() throws {
        for script in [macGitHubScript(sudo: true), linuxGiteaScript(sudo: true)] {
            let stage = "\"$kinhin_template_home/.kinhin-sudoers-2\""
            XCTAssertTrue(
                script.contains("(umask 077; printf '%s ALL=(ALL) NOPASSWD: ALL\\n' kinhin-r2 > \(stage))"), script)
            let chown = try XCTUnwrap(script.range(of: "$kinhin_sudo chown 0:0 \(stage)"))
            let chmod = try XCTUnwrap(script.range(of: "$kinhin_sudo chmod 0440 \(stage)"))
            let check = try XCTUnwrap(script.range(of: "if ! $kinhin_sudo \"$kinhin_visudo\" -cf \(stage) >/dev/null"))
            let install = try XCTUnwrap(script.range(of: "$kinhin_sudo mv -f \(stage) /etc/sudoers.d/kinhin-r2"))
            // Owner and mode are fixed and the file checked before it lands in sudoers.d.
            XCTAssertLessThan(chown.lowerBound, check.lowerBound)
            XCTAssertLessThan(chmod.lowerBound, check.lowerBound)
            XCTAssertLessThan(check.lowerBound, install.lowerBound)
            XCTAssertFalse(script.contains("rm -f /etc/sudoers.d/kinhin-r2"), script)
            XCTAssertFalse(script.contains("chmod 0666"), script)
            XCTAssertFalse(script.contains("chmod 0644 /etc/sudoers.d"), script)
        }
    }

    func testRunnerUserSudoParsesAndReachesTheRoute() throws {
        let on = try ConfigLoader.parse("runner_user_sudo: true\n", host: .macOS())
        XCTAssertEqual(on.runnerUserSudo, true)
        XCTAssertTrue(RepoRoute.from(config: on).runnerUserSudo)
        let off = try ConfigLoader.parse("runner_user_sudo: false\n", host: .macOS())
        XCTAssertEqual(off.runnerUserSudo, false)
        XCTAssertFalse(RepoRoute.from(config: off).runnerUserSudo)
        let unset = try ConfigLoader.parse("labels: [macos]\n", host: .macOS())
        XCTAssertNil(unset.runnerUserSudo, "off unless asked for")
        XCTAssertFalse(RepoRoute.from(config: unset).runnerUserSudo)
    }

    func testTartRuntimeHonorsRunnerUserSudo() async throws {
        let runtime = TartRuntime(tart: FakeTart(), bootTimeout: { 300 })
        let forge = GitHubForge(
            credentials: .github(token: "tok", scope: "acme/widgets"), labels: ["self-hosted"], client: FakeGitHub())
        for sudo in [false, true] {
            let route = RepoRoute(
                repo: "acme/widgets", image: "img", ephemeral: true, bootTimeout: 300, runnerUserSudo: sudo)
            let script = try await runtime.registrationScript(
                forge: forge, token: "tok", name: "vm", runnerCount: 2, route: route, labels: nil)
            XCTAssertEqual(script.contains("NOPASSWD: ALL"), sudo, script)
        }
    }

    // MARK: Docker group

    func testLinuxRunnerUsersJoinTheDockerGroups() {
        let script = RunnerBootstrap.linuxGitHubRegistrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: true, name: "n",
            runnerCount: 2)
        for index in 1...2 {
            XCTAssertTrue(script.contains("$kinhin_sudo usermod -aG docker kinhin-r\(index)"), script)
            XCTAssertTrue(script.contains("$kinhin_sudo usermod -aG \"$kinhin_sock_group\" kinhin-r\(index)"), script)
        }
        XCTAssertTrue(script.contains("if getent group docker >/dev/null 2>&1; then"), script)
        XCTAssertTrue(script.contains("[ \"$kinhin_sock_group\" != root ]"), "never add a runner user to root's group")
    }

    // MARK: Gitea order (S6)

    /// Every Gitea runner registers before the first daemon starts: a daemon runs job code, and later runners'
    /// `register --token` would show in `ps`.
    func testIsolatedGiteaRegistersEveryRunnerBeforeAnyDaemonStarts() throws {
        let script = linuxGiteaScript()
        let lastRegister = try XCTUnwrap(
            script.range(of: "kinhin_as kinhin-r3 sh -c '\"$1\" register", options: .backwards))
        let firstDaemon = try XCTUnwrap(script.range(of: "daemon --config config.yaml"))
        XCTAssertLessThan(lastRegister.lowerBound, firstDaemon.lowerBound, script)
        XCTAssertEqual(script.components(separatedBy: "daemon --config config.yaml").count - 1, 3)
    }

    // MARK: JIT download fallback (S8)

    func testIsolatedJitBlockDownloadsTheRunnerWhenTheTemplateIsMissing() async throws {
        let block = RunnerBootstrap.isolatedJitRunnerBlock(
            user: .init(index: 2), encodedJitConfig: "abc", directory: "/opt/actions-runner-2",
            templateDirectory: "~/actions-runner", workFolder: "_work-2", pidFile: nil, runnerVersion: "2.325.0")
        let copy = "$kinhin_sudo cp -a \"$HOME\"/'actions-runner/.' '/opt/actions-runner-2'/"
        XCTAssertTrue(block.contains(copy + " 2>/dev/null || {"), block)
        XCTAssertTrue(block.contains("actions-runner-osx-arm64-2.325.0.tar.gz"), block)
        XCTAssertTrue(block.contains("actions-runner-linux-arm64-2.325.0.tar.gz"), block)
        let downloaded = "\"$kinhin_template_home/.kinhin-runner-download-2\"/."
        XCTAssertTrue(block.contains("$kinhin_sudo cp -a \(downloaded) '/opt/actions-runner-2'/"), block)
        let syntax = try await Shell().run(["/bin/bash", "-n", "-c", block], cwd: nil, timeout: 10)
        XCTAssertTrue(syntax.succeeded, syntax.stderr)

        // Without a version (containers, whose template is always baked) a missing template still stops the block.
        let container = RunnerBootstrap.isolatedJitRunnerBlock(
            user: .init(index: 2), encodedJitConfig: "abc", directory: "/opt/actions-runner-2",
            templateDirectory: "/opt/actions-runner", workFolder: nil, pidFile: nil)
        let containerCopy = "$kinhin_sudo cp -a '/opt/actions-runner/.' '/opt/actions-runner-2'/\n"
        XCTAssertTrue(container.contains(containerCopy), container)
        XCTAssertFalse(container.contains("kinhin-runner-download"), container)
    }

    func testScaleSetTartScriptCarriesTheDownloadFallback() async throws {
        let account = AccountConfig(
            name: "github", forge: .github, scope: "acme/widgets", labels: ["kinhin"], scaleSet: .init(name: "kinhin"))
        let listener = GitHubScaleSetListener(
            client: GitHubScaleSetClient(credentials: GitHubCredentials(token: "t", scope: "acme/widgets")),
            scaleSetIdSupplier: { 1 }, ownerName: "acme", pollInterval: .seconds(99))
        let forge = GitHubScaleSetForge(account: account, token: "token", client: FakeGitHub(), listener: listener)
        let runtime = TartRuntime(tart: FakeTart(), bootTimeout: { 300 })
        let route = RepoRoute(repo: "acme/widgets", image: "img", ephemeral: true, bootTimeout: 300)
        let names = FleetEngine.runnerNames(for: "vm", count: 2)
        let script = try await runtime.registrationScript(
            forge: forge, token: "", runnerTokens: Dictionary(uniqueKeysWithValues: names.map { ($0, "jit-\($0)") }),
            name: "vm", runnerCount: 2, route: route, labels: nil)
        XCTAssertTrue(
            script.contains("actions-runner-osx-arm64-\(RunnerVersionResolver.fallback.github).tar.gz"), script)
        XCTAssertFalse(script.contains("--jitconfig"), "the JIT config must not be passed as an argument")
    }

    // MARK: syntax

    func testScriptsWithEveryOptionAreValidBash() async throws {
        let scripts = [
            macGitHubScript(sudo: true), linuxGiteaScript(sudo: true),
            RunnerBootstrap.isolatedJitRunnerBlock(
                user: .init(index: 1), encodedJitConfig: "abc", directory: "/opt/actions-runner-1",
                templateDirectory: "~/actions-runner", workFolder: "_work-1", pidFile: nil, runnerVersion: "2.325.0",
                runnerUserSudo: true),
        ]
        for script in scripts {
            let syntax = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(syntax.succeeded, "bash -n: \(syntax.stderr)")
        }
    }
}
