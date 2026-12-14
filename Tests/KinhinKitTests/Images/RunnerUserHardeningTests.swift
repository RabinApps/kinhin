import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Review fixes for per-runner Unix users (`RunnerBootstrap+RunnerUser.swift`): leftover agents owned by runner users
/// are stopped through sudo, macOS runner UIDs are never shared, toolchain copies appear only when complete, each
/// runner gets its own Flutter SDK and RubyGems user directory, and secrets are written by the runner user itself.
/// The bash harnesses run the real generated shell with only `uname`, `sudo`, `kill` and the user lookup stubbed.
final class RunnerUserHardeningTests: XCTestCase {
    private func bash(_ script: String) async throws -> ShellResult {
        try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 20)
    }

    private func scratch() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-harden-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: leftover daemons of other users (4818074796)

    /// A non-root SSH user cannot signal a `kinhin-rN` process, so the stop falls back to `sudo -n kill`.
    func testStopSignalFallsBackToSudoWhenAPlainKillIsRefused() async throws {
        try XCTSkipIf(getuid() == 0, "the sudo fallback is for a non-root caller")
        let helper = RunnerBootstrap.stopLeftoverAgentScript(executable: "gitea-runner", arguments: ["daemon"])
        let refused = """
            set -euo pipefail
            \(helper)
            kill() { return 1; }
            sudo() { printf 'sudo %s\\n' "$*"; }
            stop_signal 4242
            """
        let result = try await bash(refused)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "sudo -n kill 4242")

        let allowed = """
            set -euo pipefail
            \(helper)
            kill() { return 0; }
            sudo() { echo "sudo must not run" >&2; return 1; }
            stop_signal 4242
            """
        let direct = try await bash(allowed)
        XCTAssertTrue(direct.succeeded, direct.stderr)
        XCTAssertTrue(direct.stdout.isEmpty, direct.stdout)
        XCTAssertTrue(helper.contains("stop_signal \"$pid\" || true"), helper)
    }

    // MARK: macOS UID collisions (4818074805)

    func testMacRunnerUserStopsWhenItsUIDIsTakenBeforeCreatingAnything() throws {
        let script = RunnerBootstrap.createRunnerUserScript(.init(index: 2))
        let uidCheck = try XCTUnwrap(script.range(of: "if [ -n \"$(dscl . -search /Users UniqueID 602)\" ]; then"))
        XCTAssertTrue(script.contains("kinhin: user id 602 is already taken; cannot create the kinhin-r2 user"))
        let group = try XCTUnwrap(script.range(of: "$kinhin_sudo dscl . -create /Groups/kinhin-r2\n"))
        let user = try XCTUnwrap(script.range(of: "$kinhin_sudo dscl . -create /Users/kinhin-r2 UniqueID 602"))
        XCTAssertLessThan(uidCheck.lowerBound, group.lowerBound, "nothing is created before the UID check")
        XCTAssertLessThan(uidCheck.lowerBound, user.lowerBound)
        XCTAssertTrue(script.contains("dscl . -search /Groups PrimaryGroupID 602"), "the GID check stays")
    }

    // MARK: macOS runner-user keychain

    /// A `dscl`-made user has no login keychain, and a Keychain write with no default keychain blocks forever. The
    /// user gets one only when it has none, every step runs as the user, and a failure warns instead of stopping.
    func testMacRunnerUserGetsAnUnlockedDefaultKeychainOnlyWhenItHasNone() throws {
        let script = RunnerBootstrap.createRunnerUserScript(.init(index: 2))
        let keychain = RunnerBootstrap.runnerUserKeychain
        XCTAssertTrue(script.contains("kinhin_keychain=\"$(kinhin_home_of kinhin-r2)/\(keychain)\""), script)
        let check = try XCTUnwrap(script.range(of: "if ! kinhin_as kinhin-r2 security default-keychain -d user >"))
        let create = try XCTUnwrap(script.range(of: "kinhin_as kinhin-r2 security create-keychain -p \"\" "))
        let noLock = try XCTUnwrap(script.range(of: "kinhin_as kinhin-r2 security set-keychain-settings "))
        let list = try XCTUnwrap(script.range(of: "kinhin_as kinhin-r2 security list-keychains -d user -s "))
        let makeDefault = try XCTUnwrap(script.range(of: "kinhin_as kinhin-r2 security default-keychain -d user -s "))
        let unlock = try XCTUnwrap(script.range(of: "kinhin_as kinhin-r2 security unlock-keychain -p \"\" "))
        XCTAssertLessThan(check.lowerBound, create.lowerBound, "an existing default keychain is never replaced")
        XCTAssertLessThan(create.lowerBound, noLock.lowerBound)
        XCTAssertLessThan(noLock.lowerBound, list.lowerBound)
        XCTAssertLessThan(list.lowerBound, makeDefault.lowerBound)
        XCTAssertLessThan(makeDefault.lowerBound, unlock.lowerBound)
        XCTAssertTrue(script.contains("could not give kinhin-r2 a keychain"), "a failure warns")
        let block = String(script[check.lowerBound...])
        let end = try XCTUnwrap(block.range(of: "if [ \"$(uname -s)\" = Linux ] && [ -z"))
        XCTAssertFalse(block[..<end.lowerBound].contains("exit"), "a keychain failure must not stop provisioning")
        XCTAssertTrue(script.contains("if [ \"$(uname -s)\" != Linux ]; then\n  kinhin_keychain="), "macOS only")
    }

    // MARK: partial toolchain copies (4818074814)

    /// A complete copy lands at DST with no staging left; a failed one leaves neither DST nor the staging path, so
    /// the next run's `test -e` copies again.
    func testCopyPrivatePublishesOnlyACompleteCopy() async throws {
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let src = dir.appendingPathComponent("src")
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try "tool".write(to: src.appendingPathComponent("bin"), atomically: true, encoding: .utf8)
        let ok = dir.appendingPathComponent("ok").path
        let bad = dir.appendingPathComponent("bad").path
        let script = """
            set -euo pipefail
            \(RunnerBootstrap.runnerUserPrelude)
            kinhin_sudo=""
            uname() { echo Darwin; }
            kinhin_copy_private \(RunnerBootstrap.shellQuote(src.path)) \(RunnerBootstrap.shellQuote(ok)) "$(id -un)"
            kinhin_copy_tree() { mkdir -p "$2"; echo partial > "$2/half"; return 1; }
            if kinhin_copy_private \(RunnerBootstrap.shellQuote(src.path)) \(RunnerBootstrap.shellQuote(bad)) "$(id -un)"; then
              echo "a failed copy reported success" >&2; exit 1
            fi
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        let fm = FileManager.default
        XCTAssertEqual(try String(contentsOfFile: ok + "/bin", encoding: .utf8), "tool")
        XCTAssertFalse(fm.fileExists(atPath: ok + ".kinhin-partial"), "staging left after a complete copy")
        XCTAssertFalse(fm.fileExists(atPath: bad), "a failed copy must not appear at its destination")
        XCTAssertFalse(fm.fileExists(atPath: bad + ".kinhin-partial"), "a failed copy's staging must be removed")
        XCTAssertTrue(RunnerBootstrap.runnerUserPrelude.contains("$kinhin_sudo mv -T \"$kinhin_stage\" \"$2\""))
    }

    // MARK: Flutter SDK per runner (4818074817)

    func testEachLinuxRunnerGetsAPrivateFlutterCopy() throws {
        let script = RunnerBootstrap.toolchainHomeCopyScript(user: .init(index: 2))
        XCTAssertTrue(
            script.contains(
                "if [ \"$(uname -s)\" = Linux ] && [ -x \"$kinhin_flutter_sdk/bin/flutter\" ]; then"), script)
        // Missing, or copied from another SDK revision: replaced, and the revision recorded beside it.
        XCTAssertTrue(
            script.contains(
                "if ! $kinhin_sudo test -e \"$kinhin_user_home/.kinhin-flutter\""
                    + " || { [ -n \"$kinhin_sdk_rev\" ] && [ \"$kinhin_copy_rev\" != \"$kinhin_sdk_rev\" ]; }; then"),
            script)
        // The copy is built beside the old one and swapped in, and a failed copy stops the script.
        XCTAssertTrue(
            script.contains(
                "kinhin_copy_private \"$kinhin_flutter_sdk\" \"$kinhin_user_home/.kinhin-flutter.new\""
                    + " kinhin-r2:\"$runner_group\""), script)
        XCTAssertTrue(script.contains("could not copy the Flutter SDK for kinhin-r2"), script)
        XCTAssertTrue(script.contains("exit 1; }"), script)
        XCTAssertTrue(RunnerBootstrap.runnerUserPrelude.contains("kinhin_flutter_sdk=/opt/flutter"))
        // The path is the one the catalog's Linux Flutter bake clones into.
        let flutter = try XCTUnwrap(ToolchainCatalog.stack(id: "flutter"))
        let steps = flutter.linuxSteps.joined(separator: "\n")
        XCTAssertTrue(
            steps.contains("https://github.com/flutter/flutter.git \(RunnerBootstrap.linuxFlutterSDK)\n"), steps)
        XCTAssertTrue(steps.contains("export PATH=\"\(RunnerBootstrap.linuxFlutterSDK)/bin:$PATH\""), steps)
    }

    /// On Linux `kinhin_as` swaps the shared SDK's bin for the runner's copy, or puts the copy first; on macOS (or
    /// with no baked SDK) PATH is untouched.
    func testKinhinAsPutsTheRunnersFlutterCopyOnPath() async throws {
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let sdk = dir.appendingPathComponent("flutter").path
        try FileManager.default.createDirectory(atPath: sdk + "/bin", withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: sdk + "/bin/flutter", contents: Data("#!/bin/sh\n".utf8), attributes: [.posixPermissions: 0o755])
        func path(os: String, initial: String) async throws -> String? {
            let script = """
                set -euo pipefail
                HOME=/home/admin
                PATH=\(initial)
                \(RunnerBootstrap.runnerUserPrelude)
                kinhin_flutter_sdk=\(RunnerBootstrap.shellQuote(sdk))
                uname() { echo \(os); }
                kinhin_home_of() { printf '%s' "/home/$1"; }
                id() { echo 601; }
                launchctl() { shift 2; "$@"; }
                sudo() { printf '%s\\n' "$@"; }
                runuser() { printf '%s\\n' "$@"; }
                kinhin_as kinhin-r1 true
                """
            let result = try await bash(script)
            XCTAssertTrue(result.succeeded, result.stderr)
            return result.stdout.split(separator: "\n").map(String.init).first { $0.hasPrefix("PATH=") }
        }
        let copy = "/home/kinhin-r1/.kinhin-flutter/bin"
        let replaced = try await path(os: "Linux", initial: "\(sdk)/bin:/usr/bin:/bin")
        XCTAssertEqual(replaced, "PATH=\(copy):/usr/bin:/bin")
        let prepended = try await path(os: "Linux", initial: "/usr/bin:/bin")
        XCTAssertEqual(prepended, "PATH=\(copy):/usr/bin:/bin")
        let mac = try await path(os: "Darwin", initial: "/usr/bin:/bin")
        XCTAssertEqual(mac, "PATH=/usr/bin:/bin")
    }

    // MARK: RubyGems user directory (4818074792)

    /// The macOS bake installs gems with `--user-install`, so `Gem.user_dir` (either location) is copied per runner,
    /// and `kinhin_as` points a gem bin directory on PATH at the runner's copy.
    func testGemUserDirectoryIsCopiedAndItsBinRewritten() async throws {
        XCTAssertTrue(RunnerBootstrap.toolchainHomePaths.contains(".gem"))
        XCTAssertTrue(RunnerBootstrap.toolchainHomePaths.contains(".local/share/gem"))
        var sel = ManagedToolchainSelection()
        sel.gems = ["fastlane"]
        let bake = RunnerBootstrap.managedToolchainsInstallScript(selection: sel, mountPath: nil)
        XCTAssertTrue(bake.contains("gem install --user-install \"$g\""), "the copy matches the bake's install mode")

        let script = """
            set -euo pipefail
            HOME=/Users/admin
            PATH=/Users/admin/.gem/ruby/3.3.0/bin:/usr/bin:/bin
            \(RunnerBootstrap.runnerUserPrelude)
            uname() { echo Darwin; }
            kinhin_home_of() { printf '%s' "/Users/$1"; }
            id() { echo 601; }
            launchctl() { shift 2; "$@"; }
            sudo() { printf '%s\\n' "$@"; }
            kinhin_as kinhin-r1 true
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertTrue(
            result.stdout.contains("PATH=/Users/kinhin-r1/.gem/ruby/3.3.0/bin:/usr/bin:/bin"), result.stdout)
    }

    // MARK: secret handoff (4818074821)

    /// The runner user writes its own secret file from the staging file: a symlink it left at the path is
    /// replaced, never followed, the file is 0600, and the staging file is gone.
    func testSecretIsWrittenByTheRunnerUserWithoutFollowingASymlink() async throws {
        let dir = try scratch()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: dir)
        }
        let victim = dir.appendingPathComponent("victim").path
        try "untouched".write(toFile: victim, atomically: true, encoding: .utf8)
        let target = dir.appendingPathComponent("agent/.kinhin-token").path
        try FileManager.default.createDirectory(
            atPath: dir.appendingPathComponent("agent").path, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: target, withDestinationPath: victim)
        // An interrupted run's staging file that `>` cannot truncate must not block the next one.
        let stale = dir.appendingPathComponent(".kinhin-stage-2").path
        try "stale".write(toFile: stale, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: stale)
        let secret = "s3cr'et$(id)"
        let script = """
            set -euo pipefail
            HOME=\(RunnerBootstrap.shellQuote(dir.path))
            \(RunnerBootstrap.runnerUserPrelude)
            uname() { echo Darwin; }
            kinhin_home_of() { printf '%s' "$HOME"; }
            id() { echo 601; }
            launchctl() { shift 2; "$@"; }
            sudo() { while [ "$1" != -- ]; do shift; done; shift; "$@"; }
            \(RunnerBootstrap.secretFileScript(value: secret, path: RunnerBootstrap.shellQuote(target), user: .init(index: 2)))
            """
        let result = try await bash(script)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertEqual(try String(contentsOfFile: victim, encoding: .utf8), "untouched", "the symlink was followed")
        let attributes = try FileManager.default.attributesOfItem(atPath: target)
        XCTAssertEqual(attributes[.type] as? FileAttributeType, .typeRegular)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual(try String(contentsOfFile: target, encoding: .utf8), secret)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent(".kinhin-stage-2").path))
        let generated = RunnerBootstrap.secretFileScript(value: secret, path: "'/p'", user: .init(index: 2))
        XCTAssertFalse(generated.contains("$kinhin_sudo"), "nothing privileged touches the secret's path")
    }

    // MARK: extras: no root writes in runner-owned directories

    func testGiteaConfigAndJitLogTailRunAsTheRunnerUser() {
        let gitea = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example", token: "T", labels: ["x"], name: "kinhin-1", runnerCount: 2)
        XCTAssertTrue(gitea.contains("kinhin_as kinhin-r2 mkdir -p '/opt/gitea-runner/run-2/joblogs'"), gitea)
        XCTAssertTrue(
            gitea.contains(
                "| kinhin_as kinhin-r2 sh -c 'rm -f \"$1\" && cat > \"$1\"' sh '/opt/gitea-runner/run-2/config.yaml'"),
            gitea)
        XCTAssertFalse(gitea.contains("$kinhin_sudo tee"), gitea)
        let jit = RunnerBootstrap.isolatedJitRunnerBlock(
            user: .init(index: 2), encodedJitConfig: "abc", directory: "/opt/actions-runner-2",
            templateDirectory: "/opt/actions-runner", workFolder: nil, pidFile: nil)
        XCTAssertTrue(jit.contains("kinhin_as kinhin-r2 tail -n 20 run.log"), jit)
        XCTAssertFalse(jit.contains("$kinhin_sudo tail"), jit)
    }
}
