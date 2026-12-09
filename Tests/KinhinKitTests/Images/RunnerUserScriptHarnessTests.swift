import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Runs the isolated GitHub registration body end to end under bash, for both guest OSes, with every privileged or
/// system command (`sudo`, `runuser`, `id`, `uname`, `useradd`, `usermod`, `getent`, `dscl`, `chown`, ACL `chmod`,
/// `security`)
/// replaced by a stub on PATH that logs its argv, and `config.sh` and `run.sh` stubs in the runner template. Agent
/// directories, homes and the template live in a scratch directory; the home lookup and the macOS home `mkdir` are
/// pointed there. Not covered: real users, ownership and modes set by `chown`, `visudo`, and the Gitea and JIT bodies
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

    private func makeHarness() throws -> Harness {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-harness-\(UUID().uuidString)")
        let harness = Harness(root: root)
        let bin = root.appendingPathComponent("bin")
        let stubs: [String: String] = [
            "sudo": """
            echo "sudo $*" >> "$KH_LOG"
            while [ $# -gt 0 ]; do
              case "$1" in -H|-n) shift ;; -u) shift 2 ;; --) shift; break ;; *) break ;; esac
            done
            exec "$@"
            """,
            "runuser": "echo \"runuser $*\" >> \"$KH_LOG\"\nshift 3\nexec \"$@\"",
            "id": """
            case "${1:-}" in
              -u) echo 1000 ;;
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
            // keychain is kept per HOME, which `kinhin_as` sets to the runner user's home.
            "security": """
            echo "security $*" >> "$KH_LOG"
            if [ "${KH_SECURITY_FAIL:-}" = "$1" ]; then
              echo "stubbed security $1 failure" >&2
              exit 1
            fi
            case "$1" in
              default-keychain)
                if [ "${4:-}" = -s ]; then echo "$5" > "$HOME/.kh-default-keychain"; exit 0; fi
                [ -e "$HOME/.kh-default-keychain" ] ;;
              create-keychain) touch "$4" ;;
            esac
            """,
        ]
        for (name, body) in stubs {
            try write("#!/bin/bash\n" + body + "\n", to: bin.appendingPathComponent(name))
        }
        try write(
            """
            #!/bin/bash
            echo "config.sh $* token=${ACTIONS_RUNNER_INPUT_TOKEN:+set}" >> "$KH_LOG"
            if [ "$1" != remove ]; then echo '{}' > .runner; echo c > .credentials; echo r > .credentials_rsaparams; fi

            """, to: harness.template.appendingPathComponent("config.sh"))
        try write(
            "#!/bin/bash\necho \"run.sh $PWD\" >> \"$KH_LOG\"\n", to: harness.template.appendingPathComponent("run.sh"))
        try write("cargo", to: harness.admin.appendingPathComponent(".cargo/bin/cargo"))
        for dir in ["state/users", "state/groups", "homes"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        return harness
    }

    private func run(
        _ harness: Harness, os: String, failingSecurityCommand: String? = nil
    ) async throws -> (ShellResult, [String]) {
        var body = RunnerBootstrap.isolatedGitHubRegistrationBody(
            configureURL: "https://github.example/o/r", token: token, labels: ["a"], ephemeral: true, name: "n",
            runnerCount: 2, templateDirectory: harness.template.path, directory: { harness.agent($0).path },
            workDirectory: { "_work-\($0)" })
        body = body.replacingOccurrences(
            of: "kinhin_h=\"$(eval \"printf '%s' ~$1\")\"", with: "kinhin_h=\"$KH_HOMES/$1\"")
        body = body.replacingOccurrences(of: "$kinhin_sudo mkdir -p /Users/", with: "$kinhin_sudo mkdir -p $KH_HOMES/")
        try? FileManager.default.removeItem(at: harness.log)  // A first run has no log yet.
        let q = RunnerBootstrap.shellQuote
        let script = """
            set -euo pipefail
            export KH_LOG=\(q(harness.log.path)) KH_STATE=\(q(harness.root.appendingPathComponent("state").path))
            export KH_HOMES=\(q(harness.homes.path)) KH_OS=\(os)
            export KH_SECURITY_FAIL=\(q(failingSecurityCommand ?? ""))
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
                    let made = try index(calls) { $0.hasPrefix("security create-keychain") && $0.hasSuffix(keychain) }
                    let unlock = try index(calls) { $0 == "security unlock-keychain -p  \(keychain)" }
                    XCTAssertTrue(calls.contains("security default-keychain -d user -s \(keychain)"), "\(calls)")
                    XCTAssertLessThan(made, unlock)
                    XCTAssertLessThan(unlock, try index(calls) { $0.hasPrefix("run.sh") })
                }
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
}
