import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Runs the isolated GitHub registration body end to end under bash, for both guest OSes, with every privileged or
/// system command (`sudo`, `runuser`, `id`, `uname`, `useradd`, `usermod`, `getent`, `dscl`, `chown`, ACL `chmod`,
/// `security`, `nohup`)
/// replaced by a stub on PATH that logs its argv, and `config.sh` and `run.sh` stubs in the runner template. Agent
/// directories, homes and the template live in a scratch directory; the home lookup and the macOS home `mkdir` are
/// pointed there. `config.sh` fails for the runner names in `KH_FAIL_NAMES`. Not covered: real users, ownership and modes set by `chown`, `visudo`, and the Gitea and JIT bodies
/// (their directories are fixed under `/opt`).
final class RunnerUserScriptHarnessTests: XCTestCase {
    private let token = "tok'en$(id)"

    private struct Harness {
        let root: URL
        var log: URL { root.appendingPathComponent("calls.log") }
        var homes: URL { root.appendingPathComponent("homes") }
        var template: URL { root.appendingPathComponent("template") }
        var admin: URL { root.appendingPathComponent("admin") }
        func agent(_ index: Int) -> URL { root.appendingPathComponent("agent-\(index)") }
    }

    private func write(_ text: String, to url: URL, executable: Bool = true) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        if executable {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
    }

    /// Appends one line to the call log under a lock. The runner starts run in the background, and their lines are
    /// long enough for bash to write them in pieces, which two writers interleave.
    private func logged(_ line: String) -> String {
        """
        until mkdir "$KH_LOG.lock" 2>/dev/null; do :; done
        echo "\(line)" >> "$KH_LOG"
        rmdir "$KH_LOG.lock"
        """
    }

    private func makeHarness() throws -> Harness {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-harness-\(UUID().uuidString)")
        let harness = Harness(root: root)
        let bin = root.appendingPathComponent("bin")
        let stubs: [String: String] = [
            "sudo": """
            \(logged("sudo $*"))
            while [ $# -gt 0 ]; do
              case "$1" in -H|-n) shift ;; -u) shift 2 ;; --) shift; break ;; *) break ;; esac
            done
            exec "$@"
            """,
            // Only `asuser` runs its command. The pasteboard job is loaded per user domain, kept in KH_STATE.
            "launchctl": """
            \(logged("launchctl $*"))
            case "$1" in
              asuser) shift 2; exec "$@" ;;
              print) [ -e "$KH_STATE/pboard-$(echo "$2" | cut -d/ -f2)" ] ;;
              bootstrap)
                [ "${KH_LAUNCHCTL_BOOTSTRAP_FAIL:-}" != 1 ] || { echo "stubbed launchctl bootstrap failure" >&2; exit 5; }
                touch "$KH_STATE/pboard-${2#user/}" ;;
            esac
            """,
            "runuser": "echo \"runuser $*\" >> \"$KH_LOG\"\nshift 3\nexec \"$@\"",
            "id": """
            case "${1:-}" in
              -u) case "${2:-}" in kinhin-r*) echo $((600 + ${2#kinhin-r})) ;; *) echo 1000 ;; esac ;;
              -un|-gn) echo admin ;;
              *) [ -e "$KH_STATE/users/$1" ] ;;
            esac
            """,
            "uname": "echo \"$KH_OS\"",
            "useradd": """
            echo "useradd $*" >> "$KH_LOG"
            for name; do :; done
            touch "$KH_STATE/users/$name"
            mkdir -p "$KH_HOMES/$name"
            """,
            "usermod": "echo \"usermod $*\" >> \"$KH_LOG\"",
            "getent": "exit 2",
            "dscl": """
            echo "dscl $*" >> "$KH_LOG"
            case "$2" in
              -search) ;;
              -read) [ -e "$KH_STATE/groups/${3##*/}" ] ;;
              -create)
                if [ $# -eq 3 ]; then
                  case "$3" in
                    /Groups/*) touch "$KH_STATE/groups/${3##*/}" ;;
                    /Users/*) touch "$KH_STATE/users/${3##*/}" ;;
                  esac
                fi ;;
            esac
            """,
            "chown": "echo \"chown $*\" >> \"$KH_LOG\"",
            "chmod": """
            echo "chmod $*" >> "$KH_LOG"
            case "$1" in +a|-N) exit 0 ;; esac
            exec /bin/chmod "$@"
            """,
            "mv": """
            [ "$1" = -T ] && shift
            exec /bin/mv "$@"
            """,
            // Never the real `security`: it would change the test user's own keychain settings. The default
            // keychain is kept per HOME, which `kinhin_as` sets to the runner user's home. Like the real one, setting
            // it saves nothing, and still exits 0, in a home without `Library/Preferences`.
            "security": """
            echo "security $*" >> "$KH_LOG"
            if [ "${KH_SECURITY_FAIL:-}" = "$1" ]; then
              echo "stubbed security $1 failure" >&2
              exit 1
            fi
            case "$1" in
              default-keychain)
                if [ "${4:-}" = -s ]; then
                  [ ! -d "$HOME/Library/Preferences" ] || echo "$5" > "$HOME/.kh-default-keychain"
                  exit 0
                fi
                [ -e "$HOME/.kh-default-keychain" ] ;;
              create-keychain) touch "$4" ;;
            esac
            """,
        ]
        for (name, body) in stubs {
            try write("#!/bin/bash\n" + body + "\n", to: bin.appendingPathComponent(name))
        }
        // Any start with bare `nohup ./run.sh` uses the stub: the real one exits 127 without a login
        // session (CI's sudo-started runner user), so `set -e` stops the script before any runner starts.
        _ = try NohupStub.path(installingInto: bin, before: "/usr/bin:/bin")
        try write(
            """
            #!/bin/bash
            echo "config.sh $* token=${ACTIONS_RUNNER_INPUT_TOKEN:+set}" >> "$KH_LOG"
            for name in ${KH_FAIL_NAMES:-}; do
              case " $* " in *" --name $name "*) echo "stubbed config.sh failure" >&2; exit 3 ;; esac
            done
            if [ "$1" != remove ]; then echo '{}' > .runner; echo c > .credentials; echo r > .credentials_rsaparams; fi

            """, to: harness.template.appendingPathComponent("config.sh"))
        try write(
            "#!/bin/bash\n" + logged("run.sh $PWD") + "\n", to: harness.template.appendingPathComponent("run.sh"))
        try write("cargo", to: harness.admin.appendingPathComponent(".cargo/bin/cargo"))
        for dir in ["state/users", "state/groups", "homes"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        return harness
    }

    private func run(
        _ harness: Harness, os: String, failingSecurityCommand: String? = nil, failingRunners: [String] = [],
        failingPasteboard: Bool = false
    ) async throws -> (ShellResult, [String]) {
        var body = RunnerBootstrap.isolatedGitHubRegistrationBody(
            configureURL: "https://github.example/o/r", token: token, labels: ["a"], ephemeral: true, name: "n",
            runnerCount: 2, templateDirectory: harness.template.path, directory: { harness.agent($0).path },
            workDirectory: { "_work-\($0)" })
        body = body.replacingOccurrences(
            of: "kinhin_h=\"$(eval \"printf '%s' ~$1\")\"", with: "kinhin_h=\"$KH_HOMES/$1\"")
        body = body.replacingOccurrences(of: "$kinhin_sudo mkdir -p /Users/", with: "$kinhin_sudo mkdir -p $KH_HOMES/")
        body = body.replacingOccurrences(
            of: RunnerBootstrap.runnerUserPasteboardPlist,
            with: harness.root.appendingPathComponent("pboard.plist").path)
        try? FileManager.default.removeItem(at: harness.log)  // A first run has no log yet.
        let q = RunnerBootstrap.shellQuote
        let script = """
            set -euo pipefail
            export KH_LOG=\(q(harness.log.path)) KH_STATE=\(q(harness.root.appendingPathComponent("state").path))
            export KH_HOMES=\(q(harness.homes.path)) KH_OS=\(os)
            export KH_SECURITY_FAIL=\(q(failingSecurityCommand ?? ""))
            export KH_LAUNCHCTL_BOOTSTRAP_FAIL=\(failingPasteboard ? 1 : 0)
            export KH_FAIL_NAMES=\(q(failingRunners.joined(separator: " ")))
            export HOME=\(q(harness.admin.path))
            export PATH=\(q(harness.root.appendingPathComponent("bin").path)):/usr/bin:/bin
            \(body)
            wait
            """
        let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 60)
        let log = (try? String(contentsOf: harness.log, encoding: .utf8)) ?? ""  // No log means no calls.
        return (result, log.split(separator: "\n").map(String.init))
    }

    private func index(
        _ lines: [String], _ predicate: (String) -> Bool, file: StaticString = #filePath, line: UInt = #line
    )
        throws -> Int
    {
        try XCTUnwrap(lines.firstIndex(where: predicate), "no matching call in \(lines)", file: file, line: line)
    }

    func testIsolatedBodyRunsInOrderAndIsIdempotentOnBothOperatingSystems() async throws {
        for os in ["Linux", "Darwin"] {
            let harness = try makeHarness()
            defer {
                // Best-effort cleanup of the test's own temporary directory.
                try? FileManager.default.removeItem(at: harness.root)
            }
            let (first, calls) = try await run(harness, os: os)
            XCTAssertTrue(first.succeeded, "\(os): \(first.stderr)")
            let fm = FileManager.default

            // User creation: useradd on Linux, dscl (UID and GID checks first) on macOS.
            if os == "Linux" {
                XCTAssertTrue(calls.contains("useradd -m -U -s /bin/bash kinhin-r1"), "\(calls)")
                XCTAssertFalse(calls.contains { $0.hasPrefix("dscl") }, "\(calls)")
            } else {
                let uid = try index(calls) { $0 == "dscl . -search /Users UniqueID 601" }
                let group = try index(calls) { $0 == "dscl . -create /Groups/kinhin-r1" }
                let user = try index(calls) { $0 == "dscl . -create /Users/kinhin-r1 UniqueID 601" }
                XCTAssertLessThan(uid, group)
                XCTAssertLessThan(group, user)
                XCTAssertFalse(calls.contains { $0.hasPrefix("useradd") }, "\(calls)")
            }

            // Pasteboard: each macOS runner user's own launchd domain gets one pboard server.
            let bootstraps = calls.filter { $0.hasPrefix("launchctl bootstrap ") }
            XCTAssertEqual(bootstraps.count, os == "Linux" ? 0 : 2, "\(os): \(bootstraps)")
            if os == "Darwin" {
                let loaded = try index(calls) { $0.hasPrefix("launchctl bootstrap user/601 ") }
                let started = try index(calls) { $0.hasPrefix("run.sh ") }
                XCTAssertLessThan(loaded, started, "the clipboard is there before any runner starts")
                let plist = harness.root.appendingPathComponent("pboard.plist")
                let definition = try XCTUnwrap(
                    PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil)
                        as? [String: Any])
                XCTAssertEqual(definition["ProgramArguments"] as? [String], ["/usr/libexec/pboard"])
                XCTAssertEqual(definition["LimitLoadToSessionType"] as? String, "Background")
            }

            // Keychain: macOS runner users get an unlocked default keychain before any runner starts.
            let keychainCalls = calls.filter { $0.hasPrefix("security ") }
            if os == "Linux" {
                XCTAssertTrue(keychainCalls.isEmpty, "\(keychainCalls)")
            } else {
                for runner in 1...2 {
                    let keychain = harness.homes.appendingPathComponent(
                        "kinhin-r\(runner)/\(RunnerBootstrap.runnerUserKeychain)"
                    ).path
                    XCTAssertTrue(fm.fileExists(atPath: keychain), "runner \(runner) has no keychain")
                    let saved = harness.homes.appendingPathComponent("kinhin-r\(runner)/.kh-default-keychain").path
                    XCTAssertTrue(fm.fileExists(atPath: saved), "runner \(runner) has no default keychain")
                    let made = try index(calls) { $0.hasPrefix("security create-keychain") && $0.hasSuffix(keychain) }
                    let unlock = try index(calls) { $0 == "security unlock-keychain -p  \(keychain)" }
                    XCTAssertTrue(calls.contains("security default-keychain -d user -s \(keychain)"), "\(calls)")
                    XCTAssertLessThan(made, unlock)
                    XCTAssertLessThan(unlock, try index(calls) { $0.hasPrefix("run.sh") })
                }
            }

            // macOS reaches each runner user, the start included, through its own launchd context; Linux never does.
            let launchd = calls.filter {
                $0.hasPrefix("launchctl ") && !$0.hasPrefix("launchctl print ")
                    && !$0.hasPrefix("launchctl bootstrap ")
            }
            if os == "Linux" {
                XCTAssertTrue(launchd.isEmpty, "\(launchd)")
            } else {
                XCTAssertTrue(
                    launchd.allSatisfy { $0.hasPrefix("launchctl asuser 60") && $0.contains(" sudo -H -u kinhin-r") },
                    "\(launchd)")
                let inner = calls.filter { $0.hasPrefix("sudo -H -u ") }
                XCTAssertEqual(launchd.count, inner.count, "a start outside asuser: \(calls)")
            }

            // Secret: written by the runner user before register reads it; nothing logs the token.
            let runAs = os == "Linux" ? "runuser -u kinhin-r1 --" : "sudo -H -u kinhin-r1 --"
            let secret = try index(calls) { $0.hasPrefix(runAs) && $0.contains("umask 077; rm -f") }
            let register = try index(calls) { $0.hasPrefix("config.sh --url") && $0.contains("n-r1") }
            XCTAssertLessThan(secret, register)
            XCTAssertTrue(calls[register].hasSuffix("token=set"), calls[register])
            XCTAssertFalse(calls.contains { $0.contains("tok'en") }, "the token reached an argv")
            XCTAssertFalse(calls.contains { $0.hasPrefix("sudo mv") && $0.contains(".kinhin-token") }, "\(calls)")
            for runner in 1...2 {
                let agent = harness.agent(runner).path
                XCTAssertTrue(fm.fileExists(atPath: agent + "/.runner"), "\(os): runner \(runner) not registered")
                XCTAssertFalse(fm.fileExists(atPath: agent + "/.kinhin-token"), "\(os): token file left")
                XCTAssertFalse(fm.fileExists(atPath: harness.admin.path + "/.kinhin-stage-\(runner)"), "stage left")
                let mode = try fm.attributesOfItem(atPath: agent + "/.credentials")[.posixPermissions] as? NSNumber
                XCTAssertEqual(mode?.intValue, 0o600, "\(os): credentials not locked down")
                let home = harness.homes.appendingPathComponent("kinhin-r\(runner)").path
                XCTAssertTrue(fm.fileExists(atPath: home + "/.cargo/bin/cargo"), "\(os): toolchain not copied")
                XCTAssertFalse(fm.fileExists(atPath: home + "/.cargo/bin.kinhin-partial"), "\(os): partial copy")
            }
            XCTAssertEqual(calls.filter { $0.hasPrefix("run.sh") }.count, 2, "\(os): \(calls)")
            let lastRegister = try XCTUnwrap(calls.lastIndex { $0.hasPrefix("config.sh --url") })
            let firstStart = try index(calls) { $0.hasPrefix("run.sh") }
            XCTAssertLessThan(lastRegister, firstStart, "\(os): a runner started before every runner registered")

            // Rerun: the users exist and each runner is registered, so no user is created, the old registration is
            // removed first, and the agent directory is not recopied.
            let (second, rerun) = try await run(harness, os: os)
            XCTAssertTrue(second.succeeded, "\(os) rerun: \(second.stderr)")
            XCTAssertFalse(rerun.contains { $0.hasPrefix("useradd") || $0.hasPrefix("dscl . -create") }, "\(rerun)")
            XCTAssertTrue(rerun.contains("config.sh remove token=set"), "\(os): \(rerun)")
            XCTAssertFalse(
                rerun.contains { $0.hasPrefix("sudo rm -rf") && $0.contains(harness.agent(1).path) }, "\(rerun)")
            XCTAssertTrue(fm.fileExists(atPath: harness.agent(1).path + "/.runner"))
            if os == "Darwin" {
                XCTAssertFalse(rerun.contains { $0.hasPrefix("security create-keychain") }, "kept: \(rerun)")
                XCTAssertEqual(rerun.filter { $0.hasPrefix("security unlock-keychain") }.count, 2, "\(rerun)")
            }
        }
    }

    func testPasteboardSetupFailureWarnsButStillRegistersAndStartsRunners() async throws {
        let harness = try makeHarness()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: harness.root)
        }

        let (result, calls) = try await run(harness, os: "Darwin", failingPasteboard: true)

        XCTAssertTrue(result.succeeded, "a pasteboard setup failure must not stop provisioning: \(result.stderr)")
        XCTAssertTrue(result.stderr.contains("could not give kinhin-r1 a pasteboard"), result.stderr)
        XCTAssertTrue(result.stderr.contains("could not give kinhin-r2 a pasteboard"), result.stderr)
        XCTAssertEqual(calls.filter { $0.hasPrefix("launchctl bootstrap ") }.count, 2, "\(calls)")
        let registrations = calls.indices.filter { calls[$0].hasPrefix("config.sh --url") }
        let starts = calls.indices.filter { calls[$0].hasPrefix("run.sh") }
        XCTAssertEqual(registrations.count, 2, "Both runners still register: \(calls)")
        XCTAssertEqual(starts.count, 2, "Both runners still start: \(calls)")
    }

    func testKeychainSetupFailureWarnsButStillRegistersAndStartsRunners() async throws {
        let harness = try makeHarness()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: harness.root)
        }

        let (result, calls) = try await run(harness, os: "Darwin", failingSecurityCommand: "create-keychain")

        XCTAssertTrue(result.succeeded, "a Keychain setup failure must not stop provisioning: \(result.stderr)")
        XCTAssertTrue(result.stderr.contains("could not give kinhin-r1 a keychain"), result.stderr)
        XCTAssertTrue(result.stderr.contains("stubbed security create-keychain failure"), result.stderr)
        XCTAssertTrue(
            calls.contains {
                $0.hasPrefix("security create-keychain -p ")
                    && $0.hasSuffix("/kinhin-r1/Library/Keychains/kinhin.keychain-db")
            }, "The stub must fail during keychain setup: \(calls)")

        let registrations = calls.indices.filter { calls[$0].hasPrefix("config.sh --url") }
        let starts = calls.indices.filter { calls[$0].hasPrefix("run.sh") }
        XCTAssertEqual(registrations.count, 2, "Both runners still register: \(calls)")
        for runner in 1...2 {
            XCTAssertTrue(
                registrations.contains { calls[$0].contains("--name n-r\(runner) ") },
                "Runner n-r\(runner) did not register: \(calls)")
        }
        XCTAssertEqual(starts.count, 2, "Both runners still start: \(calls)")
        XCTAssertLessThan(try XCTUnwrap(registrations.last), try XCTUnwrap(starts.first))
    }

    /// A run that made the keychain file but stopped before making it the default leaves a file that
    /// `create-keychain` would refuse. The next run reuses that file and finishes the setup.
    func testKeychainSetupThatStoppedPartWayIsFinishedOnTheNextRun() async throws {
        let harness = try makeHarness()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: harness.root)
        }
        let (first, _) = try await run(harness, os: "Darwin", failingSecurityCommand: "list-keychains")
        XCTAssertTrue(first.succeeded, first.stderr)
        let keychain = harness.homes.appendingPathComponent("kinhin-r1/\(RunnerBootstrap.runnerUserKeychain)").path
        XCTAssertTrue(FileManager.default.fileExists(atPath: keychain), "the first run made the file")

        let (second, rerun) = try await run(harness, os: "Darwin")
        XCTAssertTrue(second.succeeded, second.stderr)
        XCTAssertFalse(rerun.contains { $0.hasPrefix("security create-keychain") }, "the file is reused: \(rerun)")
        XCTAssertTrue(rerun.contains("security default-keychain -d user -s \(keychain)"), "\(rerun)")
        XCTAssertTrue(rerun.contains("security list-keychains -d user -s \(keychain)"), "\(rerun)")
    }

    func testAFailedSlotIsSkippedAndTheOtherStillRegistersAndStarts() async throws {
        for (os, failed, other) in [("Linux", 1, 2), ("Darwin", 2, 1)] {
            let harness = try makeHarness()
            defer {
                // Best-effort cleanup of the test's own temporary directory.
                try? FileManager.default.removeItem(at: harness.root)
            }
            let (result, calls) = try await run(harness, os: os, failingRunners: ["n-r\(failed)"])

            XCTAssertTrue(result.succeeded, "\(os): \(result.stderr)")
            let note = "\(RunnerBootstrap.skippedSlotNote) n-r\(failed): config.sh failed with exit 3"
            XCTAssertTrue(result.stderr.contains(note), result.stderr)
            XCTAssertTrue(result.stdout.contains("1 runners started"), result.stdout)
            let starts = calls.filter { $0.hasPrefix("run.sh") }
            XCTAssertEqual(starts.count, 1, "\(os): \(calls)")
            XCTAssertTrue(starts.first?.hasSuffix("/agent-\(other)") == true, "\(os): \(starts)")
            let token = harness.agent(failed).path + "/.kinhin-token"
            XCTAssertFalse(FileManager.default.fileExists(atPath: token), "\(os): token file left")
        }
    }

    func testTheScriptFailsWhenEverySlotFails() async throws {
        let harness = try makeHarness()
        defer {
            // Best-effort cleanup of the test's own temporary directory.
            try? FileManager.default.removeItem(at: harness.root)
        }
        let (result, calls) = try await run(harness, os: "Linux", failingRunners: ["n-r1", "n-r2"])

        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(result.stderr.contains("every runner failed to register"), result.stderr)
        XCTAssertEqual(calls.filter { $0.hasPrefix("config.sh --url") }.count, 2, "every slot is tried: \(calls)")
        XCTAssertFalse(calls.contains { $0.hasPrefix("run.sh") }, "\(calls)")
    }

    /// The shared layout (host mode), with `~/actions-runner` in the scratch home. `hostMode` drops runner 1's `cd`
    /// as `HostRuntime` does, so the script starts in the agent directory. `nohup` is a shell function here: the real
    /// one exits 127 under `sudo` on macOS, as in a kinhin runner user's CI job, and `run.sh` would never start.
    func testSharedLayoutSkipsAFailedSlotAndFailsOnlyWhenAllFail() async throws {
        for (hostMode, failing) in [(false, [1]), (false, [2]), (true, [2]), (false, [1, 2])] {
            let harness = try makeHarness()
            defer {
                // Best-effort cleanup of the test's own temporary directory.
                try? FileManager.default.removeItem(at: harness.root)
            }
            let agent = harness.admin.appendingPathComponent("actions-runner")
            try FileManager.default.copyItem(at: harness.template, to: agent)
            var body = RunnerBootstrap.registrationScript(
                configureURL: "https://github.example/o/r", token: token, labels: ["a"], ephemeral: true,
                name: "n", runnerCount: 2, isolatedUsers: false)
            if hostMode { body = body.replacingOccurrences(of: "cd ~/actions-runner\n", with: "") }
            let q = RunnerBootstrap.shellQuote
            // The runners start with `nohup`, and the real one depends on who runs the test (see `NohupStub`).
            let path = try NohupStub.path(
                installingInto: harness.root.appendingPathComponent("nohup-bin"), before: "/usr/bin:/bin")
            let script = """
                export PATH=\(q(path))
                export KH_LOG=\(q(harness.log.path)) HOME=\(q(harness.admin.path))
                export PATH=\(q(harness.root.appendingPathComponent("bin").path)):/usr/bin:/bin
                export KH_FAIL_NAMES=\(q(failing.map { "n-r\($0)" }.joined(separator: " ")))
                cd \(q(agent.path))
                nohup() { trap '' HUP; exec "$@"; }
                \(body)
                wait
                """
            let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 60)
            let log = (try? String(contentsOf: harness.log, encoding: .utf8)) ?? ""  // No log means no calls.
            let starts = log.split(separator: "\n").filter { $0.hasPrefix("run.sh") }

            XCTAssertEqual(result.succeeded, failing.count < 2, "\(failing): \(result.stderr)")
            XCTAssertEqual(starts.count, 2 - failing.count, "\(failing): \(log)")
            if failing.count == 1 {
                let suffix = failing == [1] ? "/actions-runner-2" : "/actions-runner"
                XCTAssertTrue(starts.first?.hasSuffix(suffix) == true, "hostMode \(hostMode): \(starts)")
            }
        }
    }

    func testSingleRunnerScriptHasNoSlotHandling() {
        let script = RunnerBootstrap.registrationScript(
            configureURL: "https://github.example/o/r", token: "T", labels: ["a"], ephemeral: true, name: "n")
        XCTAssertFalse(script.contains("runner_slot_"), script)
        XCTAssertFalse(script.contains(RunnerBootstrap.skippedSlotNote), script)
    }
}
