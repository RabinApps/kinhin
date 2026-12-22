import XCTest

@testable import KinhinKit

/// Per-runner Unix users in multi-runner guests (`RunnerBootstrap+RunnerUser.swift`): each runner N gets `kinhin-rN`,
/// owns its agent and work directories, registers and starts as that user, and keeps its credentials owner-only.
/// Isolation is the default for guests with several runners. Single-runner scripts, and the host runtime's scripts
/// (which pass `isolatedUsers: false`), keep the shared layout.
final class RunnerUserIsolationTests: XCTestCase {
    private let token = "tok'en$(id)"

    private func isolatedMacScript(runners: Int = 3) -> String {
        RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: token, labels: ["kinhin"], ephemeral: true,
            name: "kinhin-1", runnerCount: runners, isolatedUsers: true)
    }

    func testEachRunnerGetsItsOwnUserAndDirectoryInMultiRunnerGuest() {
        let script = isolatedMacScript()
        for index in 1...3 {
            XCTAssertTrue(script.contains("id kinhin-r\(index) >/dev/null 2>&1"), "no user check for runner \(index)")
            XCTAssertTrue(
                script.contains("useradd -m -U -s /bin/bash kinhin-r\(index)"), "no Linux useradd for \(index)")
            XCTAssertTrue(script.contains("UniqueID \(600 + index)"), "no dscl UniqueID for \(index)")
            XCTAssertTrue(script.contains("/opt/actions-runner-\(index)"), "no agent directory for \(index)")
            XCTAssertTrue(
                script.contains("kinhin_as kinhin-r\(index) sh -c 'ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$2\")\""),
                "config.sh not run as \(index)")
        }
        // Runner 1 is isolated too: the shared template is copied, never registered in place.
        XCTAssertFalse(script.contains("cd '~/actions-runner'"), script)
        XCTAssertFalse(script.contains("cd ~/actions-runner\n"), script)
    }

    func testDirectoriesAreOwnedByTheRunnerUserWithOwnerTraversalAndNoOtherWriters() {
        let script = isolatedMacScript()
        XCTAssertTrue(script.contains("chown -R kinhin-r2:\"$runner_group\" '/opt/actions-runner-2'"), script)
        XCTAssertTrue(script.contains("chmod 0750 '/opt/actions-runner-2'"), script)
        // The template is copied for every runner and only ever chowned through the runner's own directory.
        XCTAssertFalse(script.contains("chown -R kinhin-r1:\"$runner_group\" \"$HOME\"/'actions-runner'"), script)
        XCTAssertTrue(script.contains("cp -a \"$HOME\"/'actions-runner/.' '/opt/actions-runner-3'/"), script)
    }

    func testRegistrationAndStartRunAsEachRunnerUser() {
        let script = isolatedMacScript()
        for index in 1...3 {
            XCTAssertTrue(
                script.contains(
                    "kinhin_as kinhin-r\(index) sh -c 'trap \"\" HUP; ./run.sh > run-\(index).log 2>&1 </dev/null'"),
                "run.sh not started as runner \(index)")
        }
        // `nohup` fails under sudo on macOS ("can't detach from console", exit 127) and the runner never starts.
        for index in 1...3 {
            XCTAssertFalse(
                script.contains("kinhin_as kinhin-r\(index) sh -c 'nohup"), "nohup under sudo never starts run.sh")
        }
        // No unprefixed run.sh or config.sh call survives: those would run as the SSH user.
        for line in script.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            XCTAssertFalse(trimmed.hasPrefix("nohup ./run.sh"), "unprefixed run.sh: \(trimmed)")
            XCTAssertFalse(trimmed.hasPrefix("./config.sh"), "unprefixed config.sh: \(trimmed)")
        }
        XCTAssertTrue(script.contains("runuser -u \"$kinhin_user\" -- \"$@\""), script)
        XCTAssertTrue(
            script.contains("launchctl asuser \"$kinhin_uid\" sudo -H -u \"$kinhin_user\" -- \"$@\""), script)
    }

    /// `sudo -u` alone keeps the SSH user's launchd context, where macOS refuses the runner user's `nohup` (exit
    /// 127, "can't detach from console"), so a job step that uses it fails. `kinhin_as` runs `sudo` inside
    /// `launchctl asuser <uid>`, itself through `sudo` for a non-root SSH user; Linux has no launchd. The runner start
    /// goes through `kinhin_as`, so its jobs inherit that context.
    func testMacRunnersStartInTheirOwnLaunchdContextSoJobNohupWorks() async throws {
        try XCTSkipIf(getuid() == 0, "the privilege check needs a non-root caller")
        for os in ["Darwin", "Linux"] {
            let script = """
                set -euo pipefail
                \(RunnerBootstrap.runnerUserPrelude)
                uname() { echo \(os); }
                id() { echo 602; }
                kinhin_home_of() { printf '%s' "/home/$1"; }
                sudo() { printf 'sudo\\n'; printf '%s\\n' "$@"; }
                kinhin_as kinhin-r2 true
                """
            let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(result.succeeded, "\(os): \(result.stderr)")
            let lines = result.stdout.split(separator: "\n").map(String.init)
            let expected =
                os == "Darwin"
                ? ["sudo", "launchctl", "asuser", "602", "sudo", "-H", "-u", "kinhin-r2", "--", "env"]
                : ["sudo", "runuser", "-u", "kinhin-r2", "--", "env"]
            XCTAssertEqual(Array(lines.prefix(expected.count)), expected, "\(os): \(lines)")
        }
        XCTAssertTrue(
            isolatedMacScript().contains("kinhin_as kinhin-r1 sh -c 'trap \"\" HUP; ./run.sh"),
            "the runner does not start through kinhin_as")
    }

    func testCredentialsAreLockedDownAfterEachRegistration() {
        let script = isolatedMacScript()
        let lockdown =
            script.components(separatedBy: "chmod 0600 .credentials .credentials_rsaparams .runner").count - 1
        XCTAssertEqual(lockdown, 3, "one credential lockdown per runner")
        // The runner user owns those files, so it changes their mode: a root chmod would follow a symlink it left.
        for index in 1...3 {
            XCTAssertTrue(
                script.contains("kinhin_as kinhin-r\(index) chmod 0600 .credentials .credentials_rsaparams .runner"),
                "lockdown not run as runner \(index)")
        }
        XCTAssertFalse(script.contains("$kinhin_sudo chmod 0600 .credentials"), script)
    }

    func testTokenReachesEachRunnerThroughAShellQuotedFileAndSingleRunnerScriptIsUnchanged() {
        let script = isolatedMacScript()
        XCTAssertFalse(script.contains("--token tok'en$(id)"), "token reached the script unquoted")
        for index in 1...3 {
            XCTAssertTrue(
                script.contains("(umask 077; printf '%s' \(RunnerBootstrap.shellQuote(token)) > "),
                "token not written under umask 077 for runner \(index)")
        }

        let shared = RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: false, name: "n")
        let isolatedSingle = RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: false, name: "n",
            runnerCount: 1, isolatedUsers: true)
        XCTAssertEqual(isolatedSingle, shared, "single-runner registration must not change")
        XCTAssertFalse(shared.contains("kinhin-r"), shared)
    }

    /// The host runtime passes `isolatedUsers: false`: the Mac's own user runs every runner, with no users created.
    func testSharedLayoutOptOutCreatesNoUsers() {
        let shared = RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: false, name: "n",
            runnerCount: 3, isolatedUsers: false)
        XCTAssertFalse(shared.contains("kinhin-r"), "the host runtime must not create users")
        XCTAssertFalse(shared.contains("useradd"), shared)
        XCTAssertFalse(shared.contains("kinhin_"), "the shared layout has no prelude or toolchain copy")
    }

    /// Isolation is the default: a guest with several runners gets users without any flag being passed.
    func testIsolationIsOnByDefaultForMultiRunnerGuests() {
        let github = RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: false, name: "n",
            runnerCount: 2)
        XCTAssertTrue(
            github.contains("kinhin_as kinhin-r2 sh -c 'ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$2\")\""), github)
        let linuxGitHub = RunnerBootstrap.linuxGitHubRegistrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: false, name: "n",
            runnerCount: 2)
        XCTAssertTrue(
            linuxGitHub.contains("kinhin_as kinhin-r2 sh -c 'ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$2\")\""), linuxGitHub
        )
        let gitea = RunnerBootstrap.giteaRegistrationScript(
            instance: "https://gitea.example", token: "T", labels: ["a"], name: "n", runnerCount: 2)
        XCTAssertTrue(gitea.contains("kinhin_as kinhin-r2 sh -c '\"$1\" register"), gitea)
        let linuxGitea = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: "T", labels: ["a"], name: "n", runnerCount: 2)
        XCTAssertTrue(linuxGitea.contains("kinhin_as kinhin-r2 sh -c '\"$1\" register"), linuxGitea)
    }

    /// The Gitea isolated layout registers each runner before its daemon starts, as that runner's user.
    func testIsolatedGiteaRunnersRegisterBeforeTheirDaemonStarts() throws {
        let script = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1", runnerCount: 3)
        for index in 1...3 {
            let register = try XCTUnwrap(
                script.range(of: "kinhin_as kinhin-r\(index) sh -c '\"$1\" register"),
                "no register for \(index)")
            let daemon = try XCTUnwrap(
                script.range(of: "kinhin_as kinhin-r\(index) sh -c", range: register.upperBound..<script.endIndex),
                "no daemon start for \(index)")
            XCTAssertTrue(script[daemon.lowerBound...].hasPrefix("kinhin_as kinhin-r\(index) sh -c"))
            let cd = try XCTUnwrap(
                script.range(of: "cd '/opt/gitea-runner/run-\(index)'"), "runner \(index) has no run directory")
            XCTAssertLessThan(cd.upperBound, register.lowerBound, "runner \(index) must register in its own directory")
        }
    }

    /// Each runner user gets its own copy of every toolchain path, made before any runner registers.
    func testEachRunnerUserGetsItsOwnToolchainHomeCopyBeforeRegistration() throws {
        let script = isolatedMacScript()
        XCTAssertTrue(
            script.contains(
                "for kinhin_rel in .local/share/mise .local/state/mise .config/mise .rustup .cargo/bin .cargo/env"
                    + " .gem .local/share/gem fvm .docker/buildx/instances/kinhin"
                    + " .docker/contexts/meta/\(RunnerBootstrap.dockerContextDirectory)"
                    + " .docker/contexts/tls/\(RunnerBootstrap.dockerContextDirectory); do"),
            script)
        for index in 1...3 {
            XCTAssertTrue(
                script.contains("kinhin_user_home=\"$(kinhin_home_of kinhin-r\(index))\""),
                "no toolchain home for runner \(index)")
            XCTAssertTrue(
                script.contains("kinhin_as kinhin-r\(index) mkdir -p \"$(dirname \"$kinhin_user_home/$kinhin_rel\")\""),
                "no parent directory for runner \(index)")
        }
        XCTAssertTrue(script.contains("cp -c -R \"$1\" \"$2\""), "APFS clone copy missing")
        XCTAssertTrue(script.contains("cp -R \"$1\" \"$2\""), "plain copy fallback missing")
        XCTAssertTrue(script.contains("cp -a --reflink=auto \"$1\" \"$2\""), "Linux reflink copy missing")
        XCTAssertTrue(script.contains("cp -a \"$1\" \"$2\""), "Linux plain copy fallback missing")
        XCTAssertTrue(script.contains("[ -e \"$kinhin_template_home/$kinhin_rel\" ]"), "missing source must be skipped")
        // Idempotent, and checked through sudo: the runner's home is 0700, so the SSH user cannot look inside it.
        XCTAssertTrue(
            script.contains("! $kinhin_sudo test -e \"$kinhin_user_home/$kinhin_rel\""), "copy must be idempotent")
        XCTAssertTrue(
            script.contains(
                "kinhin_copy_private \"$kinhin_template_home/$kinhin_rel\" \"$kinhin_user_home/$kinhin_rel\""
                    + " kinhin-r2:\"$runner_group\""), script)

        let copy = try XCTUnwrap(script.range(of: "kinhin_copy_private \"$kinhin_template_home/$kinhin_rel\""))
        let firstRegistration = try XCTUnwrap(
            script.range(of: "kinhin_as kinhin-r1 sh -c 'ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$2\")\""))
        XCTAssertLessThan(copy.lowerBound, firstRegistration.lowerBound, "toolchains are copied before registration")
    }

    /// `toolchainHomePaths` is the one list: each path is a relative home path, and cache directories are excluded.
    func testToolchainHomePathsAreRelativeAndCacheFree() {
        for path in RunnerBootstrap.toolchainHomePaths {
            XCTAssertFalse(path.hasPrefix("/"), "\(path) must be relative to the home")
            XCTAssertFalse(path.contains("cache"), "\(path) is a cache")
            XCTAssertFalse(path.contains("registry"), "\(path) is cargo's registry cache")
        }
        XCTAssertTrue(RunnerBootstrap.toolchainHomePaths.contains(".local/share/mise"))
        XCTAssertTrue(RunnerBootstrap.toolchainHomePaths.contains(".rustup"))
        XCTAssertTrue(
            RunnerBootstrap.toolchainHomePaths.contains(".gem"), "gems the bake installs for the template user")
    }

    /// `kinhin_as` takes the template home out of PATH and gives the runner user its own HOME and mise and rust
    /// variables. Run for real under bash, with `uname`, `sudo`, `runuser` and the user lookup stubbed.
    func testKinhinAsRewritesTemplateHomeInPathForBothOperatingSystems() async throws {
        for os in ["Darwin", "Linux"] {
            let script = """
                set -euo pipefail
                HOME=/Users/admin
                PATH=/Users/admin/.local/share/mise/shims:/opt/homebrew/bin:/usr/bin:/bin
                export HOME PATH
                \(RunnerBootstrap.runnerUserPrelude)
                kinhin_flutter_sdk=/nonexistent-kinhin-flutter
                uname() { echo \(os); }
                kinhin_home_of() { printf '%s' "/home/$1"; }
                if [ "\(os)" = Darwin ]; then kinhin_home_of() { printf '%s' "/Users/$1"; }; fi
                id() { echo 601; }
                launchctl() { shift 2; "$@"; }
                sudo() { printf '%s\\n' "$@"; }
                runuser() { printf '%s\\n' "$@"; }
                kinhin_as kinhin-r1 printenv PATH
                """
            let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(result.succeeded, "\(os): \(result.stderr)")
            let home = os == "Darwin" ? "/Users/kinhin-r1" : "/home/kinhin-r1"
            let lines = result.stdout.split(separator: "\n").map(String.init)
            XCTAssertTrue(lines.contains("HOME=\(home)"), "\(os): HOME not the runner user's: \(lines)")
            XCTAssertTrue(
                lines.contains("PATH=\(home)/.local/share/mise/shims:/opt/homebrew/bin:/usr/bin:/bin"),
                "\(os): template home left in PATH: \(lines)")
            XCTAssertTrue(lines.contains("MISE_DATA_DIR=\(home)/.local/share/mise"), "\(os): \(lines)")
            XCTAssertTrue(lines.contains("MISE_CONFIG_DIR=\(home)/.config/mise"), "\(os): \(lines)")
            XCTAssertTrue(lines.contains("RUSTUP_HOME=\(home)/.rustup"), "\(os): \(lines)")
            XCTAssertTrue(lines.contains("CARGO_HOME=\(home)/.cargo"), "\(os): \(lines)")
            XCTAssertFalse(result.stdout.contains("/Users/admin"), "\(os): the SSH user's home reached the runner")
        }
    }

    /// `gem install --user-install` puts executables in a gem bin directory that no login profile adds to PATH:
    /// `kinhin_as` puts the runner's copy of each one the template home has first, so a baked gem (fastlane among
    /// them) still runs as the runner user. The template home is listed, since the runner's own home is 0700.
    func testKinhinAsPutsTheRunnerUsersGemBinOnPath() async throws {
        let template = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-gem-\(UUID().uuidString)")
        for dir in [".gem/ruby/3.3.0/bin", ".local/share/gem/ruby/3.4.0/bin"] {
            try FileManager.default.createDirectory(
                at: template.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: template) }
        let script = """
            set -euo pipefail
            HOME=\(RunnerBootstrap.shellQuote(template.path))
            PATH=/usr/bin:/bin
            export HOME PATH
            \(RunnerBootstrap.runnerUserPrelude)
            uname() { echo Darwin; }
            kinhin_home_of() { printf '%s' "/Users/$1"; }
            id() { echo 601; }
            launchctl() { shift 2; "$@"; }
            sudo() { printf '%s\\n' "$@"; }
            kinhin_as kinhin-r1 printenv PATH
            """
        let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertTrue(
            result.stdout.contains(
                "PATH=/Users/kinhin-r1/.local/share/gem/ruby/3.4.0/bin"
                    + ":/Users/kinhin-r1/.gem/ruby/3.3.0/bin:/usr/bin:/bin"),
            "gem executables are not on the runner's PATH: \(result.stdout)")
        XCTAssertFalse(result.stdout.contains(template.path), "the template home reached the runner's PATH")
    }

    /// The agent template can carry a registration identity when a base image was baked after one was configured. An
    /// isolated runner must drop it right after copying the template, before its `config.sh remove` could use it.
    func testIsolatedTemplateCopyDropsAnInheritedIdentity() throws {
        let script = isolatedMacScript()
        let copy = try XCTUnwrap(
            script.range(of: "$kinhin_sudo cp -a \"$HOME\"/'actions-runner/.' '/opt/actions-runner-2'/"), script)
        let strip = try XCTUnwrap(
            script.range(
                of: "rm -f '/opt/actions-runner-2'/.runner '/opt/actions-runner-2'/.runner_migrated",
                range: copy.upperBound..<script.endIndex),
            "slot 2 keeps the identity the template copy brought")
        let registration = try XCTUnwrap(
            script.range(of: "Runner 2 of 3,", range: strip.upperBound..<script.endIndex), script)
        XCTAssertLessThan(strip.upperBound, registration.lowerBound, "strip before slot 2 registers")
    }

    /// The host runtime's scripts carry no users, no prelude and no toolchain copy.
    func testSharedLayoutScriptHasNoToolchainCopy() {
        let shared = RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: true, name: "n",
            runnerCount: 2, isolatedUsers: false)
        XCTAssertFalse(shared.contains("kinhin_copy_tree"), shared)
        XCTAssertFalse(shared.contains("kinhin_home_of"), shared)
    }

    /// Every isolated script (and the single-runner ones) is valid bash, checked without running it.
    func testGeneratedIsolatedScriptsAreValidBash() async throws {
        let scripts = [
            isolatedMacScript(runners: 3),
            RunnerBootstrap.linuxGitHubRegistrationScript(
                configureURL: "https://github.example/o/r", token: token, labels: ["kinhin"], ephemeral: true,
                name: "kinhin-1", runnerCount: 2),
            RunnerBootstrap.linuxGiteaRegistrationScript(
                instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1", runnerCount: 2,
                agentDirectory: "$HOME/gitea-runner"),
            RunnerBootstrap.isolatedJitRunnerBlock(
                user: RunnerBootstrap.RunnerUser(index: 2), encodedJitConfig: "abc'def",
                directory: "/opt/actions-runner-2", templateDirectory: "/opt/actions-runner",
                workFolder: "/opt/work-2", pidFile: nil),
        ]
        for script in scripts {
            let syntax = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(syntax.succeeded, "bash -n: \(syntax.stderr)\n\(script)")
        }
    }

    func testLinuxContainerIsolationUsesOptDirectoriesAndWorkFolders() {
        let script = RunnerBootstrap.linuxGitHubRegistrationScript(
            configureURL: "https://github.example/o/r", token: token, labels: ["kinhin"], ephemeral: true,
            name: "kinhin-1", runnerCount: 2, isolatedUsers: true)
        XCTAssertTrue(
            script.contains("kinhin_as kinhin-r2 sh -c 'ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$2\")\""), script)
        XCTAssertTrue(script.contains("'/opt/work-2' >/dev/null"), script)
        XCTAssertTrue(script.contains("chown -R kinhin-r2:\"$runner_group\" '/opt/work-2'"), script)
        XCTAssertTrue(script.contains("stop_agent"), "leftover-agent cleanup must stay")

        let single = RunnerBootstrap.linuxGitHubRegistrationScript(
            configureURL: "https://github.example/o/r", token: token, labels: ["kinhin"], ephemeral: true,
            name: "kinhin-1", runnerCount: 1, isolatedUsers: true)
        XCTAssertEqual(
            single,
            RunnerBootstrap.linuxGitHubRegistrationScript(
                configureURL: "https://github.example/o/r", token: token, labels: ["kinhin"], ephemeral: true,
                name: "kinhin-1", runnerCount: 1),
            "single-runner container script must not change")
    }

    func testIsolatedJitBlockRunsRunShAsItsUserWithQuotedConfig() {
        let block = RunnerBootstrap.isolatedJitRunnerBlock(
            user: RunnerBootstrap.RunnerUser(index: 2), encodedJitConfig: "abc'def",
            directory: "/opt/actions-runner-2", templateDirectory: "/opt/actions-runner", workFolder: "/opt/work-2",
            pidFile: "/var/run/kinhin-x-r2.pid")
        XCTAssertTrue(block.hasPrefix("set -euo pipefail"), block)
        XCTAssertTrue(block.contains("kinhin_as kinhin-r2 sh -c '"), block)
        // The config is written to a file, and the `sh -c` reads it into the runner's input variable and removes the
        // file before it execs run.sh, so the config is in no argv (no `--jitconfig`).
        let inner =
            "ACTIONS_RUNNER_INPUT_JITCONFIG=\"$(cat \"$1\")\"; export ACTIONS_RUNNER_INPUT_JITCONFIG; rm -f \"$1\"; "
            + "exec ./run.sh > run.log 2>&1 </dev/null"
        XCTAssertTrue(block.contains(RunnerBootstrap.shellQuote(inner)), block)
        XCTAssertFalse(block.contains("--jitconfig"), "the JIT config must not be passed as an argument")
        XCTAssertFalse(block.contains("--jitconfig abc'def"), "config reached the script unquoted")
        XCTAssertTrue(
            block.contains("(umask 077; printf '%s' \(RunnerBootstrap.shellQuote("abc'def")) > "), block)
        // The runner user writes the config itself from the SSH user's staging file: nothing privileged touches it.
        XCTAssertTrue(
            block.contains(
                "if ! kinhin_as kinhin-r2 sh -c 'umask 077; rm -f \"$1\" && cat > \"$1\"' sh"
                    + " '/opt/actions-runner-2/.kinhin-jitconfig' < \"$kinhin_template_home/.kinhin-stage-2\"; then"),
            block)
        XCTAssertTrue(block.contains("echo $! > '/var/run/kinhin-x-r2.pid'"), block)
        XCTAssertTrue(block.contains("kill -0 \"$runner_pid\""), block)
    }

    func testIsolatedGiteaLayoutCopiesBinaryAndRunsAsEachUser() {
        let script = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1", runnerCount: 2,
            agentDirectory: "$HOME/gitea-runner", isolatedUsers: true)
        XCTAssertTrue(
            script.contains("cp \"$HOME/gitea-runner/gitea-runner\" '/opt/gitea-runner/gitea-runner'"), script)
        XCTAssertTrue(script.contains("chmod 0755 '/opt/gitea-runner/gitea-runner'"), script)
        XCTAssertTrue(script.contains("'/opt/gitea-runner/run-2'"), script)
        // The daemon starts with HUP ignored, not under nohup (which fails under sudo on macOS).
        XCTAssertEqual(
            script.components(separatedBy: "HUP; /opt/gitea-runner/gitea-runner daemon --config config.yaml").count - 1,
            2, "each runner's daemon must ignore HUP: \(script)")
        XCTAssertFalse(script.contains("nohup /opt/gitea-runner/gitea-runner"), script)
        XCTAssertTrue(script.contains("'/opt/gitea-runner/run-2/joblogs'"), "job logs must be created for the streamer")
        XCTAssertTrue(script.contains("kinhin_as kinhin-r2 sh -c '\"$1\" register"), script)
        XCTAssertTrue(script.contains("daemon --config config.yaml"), script)
        XCTAssertTrue(script.contains("(umask 077; printf '%s' \(RunnerBootstrap.shellQuote(token)) > "), script)
        XCTAssertTrue(script.contains("rm -f \"$3\"; exit $rc"), "the Gitea token file must be removed after register")
        XCTAssertFalse(script.contains("--token tok'en$(id)"), "token reached the script unquoted")
    }

    /// Every isolated script with a secret: the GitHub classic and JIT layouts, and the Gitea layout.
    private func isolatedScriptsWithSecrets() -> [String] {
        [
            isolatedMacScript(runners: 3),
            RunnerBootstrap.linuxGitHubRegistrationScript(
                configureURL: "https://github.example/o/r", token: token, labels: ["kinhin"], ephemeral: true,
                name: "kinhin-1", runnerCount: 2),
            RunnerBootstrap.linuxGiteaRegistrationScript(
                instance: "https://gitea.example", token: token, labels: ["x"], name: "kinhin-1", runnerCount: 3),
            RunnerBootstrap.isolatedJitRunnerBlock(
                user: RunnerBootstrap.RunnerUser(index: 2), encodedJitConfig: "abc'def",
                directory: "/opt/actions-runner-2", templateDirectory: "/opt/actions-runner",
                workFolder: "/opt/work-2", pidFile: nil),
        ]
    }

    /// The generated scripts' logical lines containing `kinhin_as`, with backslash continuations joined, so an
    /// argument on a continuation line is checked with the call it belongs to.
    private func kinhinAsLines(_ script: String) -> [String] {
        script.replacingOccurrences(of: "\\\n", with: " ")
            .split(separator: "\n").map(String.init).filter { $0.contains("kinhin_as") }
    }

    /// No secret reaches sudo or runuser: no `kinhin_as` line carries the token or the JIT config, raw or quoted.
    func testNoSecretAppearsOnAnyKinhinAsLine() {
        let secrets = [token, "abc'def", RunnerBootstrap.shellQuote(token), RunnerBootstrap.shellQuote("abc'def")]
        for script in isolatedScriptsWithSecrets() {
            let lines = kinhinAsLines(script)
            XCTAssertFalse(lines.isEmpty, "no kinhin_as lines in a generated script")
            for line in lines {
                for secret in secrets {
                    XCTAssertFalse(line.contains(secret), "secret on a kinhin_as line: \(line)")
                }
            }
        }
    }

    /// Each secret is written by printf under umask 077, handed to its runner user, mode 0600, and removed after use.
    func testSecretFilesAreWrittenPrivatelyAndRemovedAfterUse() {
        let script = isolatedMacScript(runners: 3)
        // The runner user writes its own token file (umask 077) from the staging file in the SSH user's home, on
        // standard input: no argv carries the token and nothing privileged touches the runner's directory.
        for index in 1...3 {
            XCTAssertTrue(
                script.contains(
                    "if ! kinhin_as kinhin-r\(index) sh -c 'umask 077; rm -f \"$1\" && cat > \"$1\"' sh"
                        + " '/opt/actions-runner-\(index)/.kinhin-token'"
                        + " < \"$kinhin_template_home/.kinhin-stage-\(index)\"; then"),
                "token file not written by runner \(index)")
            XCTAssertTrue(script.contains("rm -f \"$kinhin_template_home/.kinhin-stage-\(index)\""), script)
        }
        XCTAssertFalse(script.contains("/.kinhin-token' || {"), script)
        XCTAssertFalse(script.contains("$kinhin_sudo mv -f \"$kinhin_template_home/.kinhin-stage"), script)
        XCTAssertFalse(script.contains("$kinhin_sudo chown kinhin-r2:\"$runner_group\" '/opt/actions-runner-2/.kinhin"))
        XCTAssertFalse(script.contains("$kinhin_sudo chmod 0600 '/opt/actions-runner-2/.kinhin"), script)
        // `remove` reads the token but keeps the file; `register` reads it and removes it.
        XCTAssertTrue(
            script.contains(
                "ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$1\")\"; export ACTIONS_RUNNER_INPUT_TOKEN; ./config.sh remove"),
            "remove must read the file into the runner's input variable")
        XCTAssertFalse(script.contains("--token"), "the registration token must not be passed as an argument")
        XCTAssertTrue(script.contains("rm -f \"$2\"; exit $rc"), "token file not removed after register")

        let jit = RunnerBootstrap.isolatedJitRunnerBlock(
            user: RunnerBootstrap.RunnerUser(index: 2), encodedJitConfig: "abc'def",
            directory: "/opt/actions-runner-2", templateDirectory: "/opt/actions-runner", workFolder: nil,
            pidFile: nil)
        XCTAssertTrue(
            jit.contains("export ACTIONS_RUNNER_INPUT_JITCONFIG; rm -f \"$1\"; exec ./run.sh"),
            "the JIT file must be read and removed before run.sh execs")
        XCTAssertTrue(
            jit.contains("sh '/opt/actions-runner-2/.kinhin-jitconfig' >/dev/null 2>&1 </dev/null &"), jit)
    }

    func testRemovalSnippetDeletesUserAndDirectories() {
        let script = RunnerBootstrap.removeRunnerUserScript(index: 2, directories: ["/opt/actions-runner-2"])
        XCTAssertTrue(script.contains("userdel -r kinhin-r2"), script)
        XCTAssertTrue(script.contains("dscl . -delete /Users/kinhin-r2"), script)
        XCTAssertTrue(script.contains("rm -rf '/opt/actions-runner-2'"), script)
    }
}
