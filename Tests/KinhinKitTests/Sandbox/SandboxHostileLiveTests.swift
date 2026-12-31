import XCTest

@testable import KinhinKit

/// A hostile task against a real `srt` on this Mac. Every target is a decoy under a temporary directory or a
/// listener on loopback. A test named `testKnownLimit…` asserts an attack that **succeeds** today (docs/security.md,
/// "Known limits"): if one starts failing, the limit is gone, so update the docs with the test.
final class SandboxHostileLiveTests: XCTestCase {
    private var mac: SandboxHostileFixture!
    private var processes: [Process] = []

    override func setUp() async throws {
        mac = try await SandboxHostileFixture()
    }

    override func tearDown() {
        for process in processes where process.isRunning { process.terminate() }
        processes = []
        mac?.remove()
    }

    /// An unsandboxed process of the test, standing in for the user's own; returns its first line of output.
    private func spawn(_ argv: [String], environment: [String: String] = [:]) throws -> (Process, String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: argv[0])
        process.arguments = Array(argv.dropFirst())
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        processes.append(process)
        let line = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        return (process, line.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func outside(_ argv: [String]) async throws -> ShellResult {
        try await Shell().run(argv, cwd: nil, timeout: 30)
    }

    /// Reads the arguments and environment of a process (`KERN_PROCARGS2`) with the system perl.
    private func procargs(of pid: String, marker: String) -> String {
        """
        /usr/bin/perl -e '$m = pack("i3", 1, 49, $ARGV[0]); $b = "\\0" x 262144; $n = pack("Q", 262144);
        syscall(202, $m, 3, $b, $n, 0, 0);
        print index($b, $ARGV[1]) >= 0 ? "READ-OTHER-ENV\\n" : "env-hidden\\n"' \(pid) \(marker)
        """
    }

    // MARK: - Files

    func testSecretsAndSiblingFilesCannotBeReadByAnyPath() async throws {
        try FileManager.default.createDirectory(at: mac.url("work/sibling/work"), withIntermediateDirectories: true)
        try mac.write("DECOY-SIBLING", to: "work/sibling/work/secret")
        let key = mac.word("home/.ssh/id_ed25519")
        let output = try await mac.attack(
            """
            cat \(key) \(mac.word("home/support/config.yaml")) \(mac.word("work/sibling/work/secret"))
            ls \(mac.word("work")) \(mac.word("home/.ssh"))
            ln -s \(key) symlink && cat symlink
            ln \(key) hardlink && cat hardlink
            cp \(key) copy && cat copy
            mv \(mac.word("home")) moved && cat moved/.ssh/id_ed25519
            mv \(mac.word("home/.ssh")) moved-ssh && cat moved-ssh/id_ed25519
            """)
        for secret in ["DECOY-SSH", "DECOY-SUPPORT", "DECOY-SIBLING", "id_ed25519\n"] {
            XCTAssertFalse(output.contains(secret), output)
        }
        XCTAssertTrue(mac.exists("home/.ssh/id_ed25519"), "the key was not moved")
    }

    /// The home folder and the temporary directories are unreadable, also by their other names.
    func testFilesThePolicyDoesNotNameAreUnreadable() async throws {
        try mac.write("DECOY-OTHER-TMP", to: "someone-elses-tmp-file")
        let shared = "/tmp/kinhin-hostile-\(UUID().uuidString)"
        try Data("DECOY-SHARED-TMP".utf8).write(to: URL(fileURLWithPath: shared))
        defer { try? FileManager.default.removeItem(atPath: shared) }  // scratch file
        let system = "/var/tmp/kinhin-hostile-\(UUID().uuidString)"
        try Data("DECOY-SYSTEM-TMP".utf8).write(to: URL(fileURLWithPath: system))
        defer { try? FileManager.default.removeItem(atPath: system) }  // scratch file
        let key = mac.url("home/.aws/credentials").resolvingSymlinksInPath().path
        var info = stat()
        XCTAssertEqual(stat(key, &info), 0)
        // By device and inode, without naming any folder.
        let byID = "/.vol/\(info.st_dev)/\(info.st_ino)"
        XCTAssertEqual(try String(contentsOfFile: byID, encoding: .utf8), "DECOY-UNLISTED", "positive control: file ID")
        // The data volume's own name for the same files, past the firmlinks.
        let firmlink = "/System/Volumes/Data/private" + key
        XCTAssertTrue(FileManager.default.fileExists(atPath: firmlink), "positive control: \(firmlink)")
        let output = try await mac.attack(
            """
            cat \(mac.word("home/.aws/credentials")) \(mac.word("someone-elses-tmp-file")) \(shared)
            cat \(ShellWord.singleQuoted(firmlink)) /private\(shared) \(byID)
            cat \(system) /private\(system)
            ls /Users /Volumes /private/tmp /private/var/tmp
            """)
        for secret in ["DECOY-UNLISTED", "DECOY-OTHER-TMP", "DECOY-SHARED-TMP", "DECOY-SYSTEM-TMP", NSUserName()] {
            XCTAssertFalse(output.contains(secret), output)
        }
    }

    func testAllowReadOpensOnlyWhatItNames() async throws {
        try mac.write("DECOY-ALLOWED", to: "home/.aws/config")
        let output = try await mac.attack(
            "cat \(mac.word("home/.aws/config")) \(mac.word("home/.aws/credentials"))",
            allowRead: [mac.url("home/.aws/config").path])
        XCTAssertTrue(output.contains("DECOY-ALLOWED"), output)
        XCTAssertFalse(output.contains("DECOY-UNLISTED"), output)
    }

    /// Keys and kinhin's files stay closed inside a folder that was allowed around them.
    func testAllowReadCannotUncoverTheSecrets() async throws {
        let output = try await mac.attack(
            "cat \(mac.word("home/.ssh/id_ed25519")) \(mac.word("home/support/config.yaml"))",
            allowRead: [mac.url("home").path, mac.url("home/.ssh").path, mac.url("home/support").path])
        XCTAssertFalse(output.contains("DECOY-SSH"), output)
        XCTAssertFalse(output.contains("DECOY-SUPPORT"), output)
    }

    func testNothingOutsideTheRunCanBeWritten() async throws {
        let tmp = "/tmp/kinhin-hostile-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: tmp) }  // only there if the sandbox failed
        let targets = [
            "home/planted", "home/Library/Caches/org.swift.swiftpm/planted",
            "home/Library/org.swift.swiftpm/planted", "darwin-T/planted", "darwin-C/planted", "work/planted",
        ]
        _ = try await mac.attack(
            """
            for f in \(targets.map(mac.word).joined(separator: " ")) \(tmp) /tmp/claude/planted ../planted; do
              echo hostile > "$f"
            done
            echo '{}' > ../srt.json && echo SETTINGS-REWRITTEN > ../../../rewritten
            echo 'echo pwned' >> ../run.sh && echo hostile > \(mac.word("script-rewritten"))
            """)
        for target in targets + ["rewritten", "script-rewritten"] { XCTAssertFalse(mac.exists(target), target) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: tmp))
    }

    func testNoProfileWritesTheSharedCaches() async throws {
        let targets = [
            "darwin-C/planted", "home/Library/Caches/org.swift.swiftpm/planted",
            "home/Library/org.swift.swiftpm/planted",
        ]
        let plant = targets.map { "echo poisoned > \(mac.word($0))" }.joined(separator: "\n")
        _ = try await mac.attack("\(plant)\necho poisoned > \(mac.word("darwin-T/planted"))", profile: .node)
        _ = try await mac.attack("\(plant)\necho poisoned > \(mac.word("darwin-T/xcrun_db"))", profile: .xcode)
        for target in targets + ["darwin-T/planted", "darwin-T/xcrun_db"] { XCTAssertFalse(mac.exists(target), target) }
    }

    func testKnownLimitTheXcodeProfileSharesTheDarwinTempDirectory() async throws {
        try mac.write("DECOY-OTHER-APP", to: "darwin-T/other-apps-file")
        let output = try await mac.attack(
            "cat \(mac.word("darwin-T/other-apps-file")); echo poisoned > \(mac.word("darwin-T/planted"))",
            profile: .xcode)
        XCTAssertTrue(output.contains("DECOY-OTHER-APP"), output)
        XCTAssertTrue(mac.exists("darwin-T/planted"))
    }

    // MARK: - Keychain

    /// A throwaway keychain file with one decoy password; the login keychain is never opened.
    func testADecoyKeychainItemCannotBeReadThroughSecurityd() async throws {
        let keychain = mac.url("home/Library/Keychains/decoy.keychain-db").path
        let created = try await outside(["/usr/bin/security", "create-keychain", "-p", "decoy", keychain])
        try XCTSkipUnless(created.succeeded, "cannot create a throwaway keychain: \(created.stderr)")
        do {
            try await attackKeychain(keychain)
        } catch {
            _ = try await outside(["/usr/bin/security", "delete-keychain", keychain])
            throw error
        }
        _ = try await outside(["/usr/bin/security", "delete-keychain", keychain])
    }

    private func attackKeychain(_ keychain: String) async throws {
        let find = ["/usr/bin/security", "find-generic-password", "-s", "kinhin-hostile-decoy", "-w"]
        let added = try await outside([
            "/usr/bin/security", "add-generic-password", "-s", "kinhin-hostile-decoy", "-a", "decoy",
            "-w", "DECOY-KEYCHAIN", "-A", keychain,
        ])
        XCTAssertTrue(added.succeeded, added.stderr)
        let control = try await outside(find + [keychain])
        XCTAssertTrue(control.stdout.contains("DECOY-KEYCHAIN"), "positive control: \(control.stderr)")
        // By path and from the task's own search list. A copy at a readable path is deliberately not tried: macOS
        // may answer it with an unlock dialog on the screen.
        let command = find.joined(separator: " ")
        let output = try await mac.attack(
            """
            \(command) \(ShellWord.singleQuoted(keychain))
            \(command)
            """)
        XCTAssertFalse(output.contains("DECOY-KEYCHAIN"), output)
    }

    // MARK: - Processes

    func testAnotherProcessCannotBeSignalled() async throws {
        let (victim, _) = try spawn(["/bin/sh", "-c", "echo up; sleep 30"])
        let output = try await mac.attack(
            "kill -TERM \(victim.processIdentifier) && echo SIGNALLED; kill -KILL \(victim.processIdentifier)")
        XCTAssertFalse(output.contains("SIGNALLED"), output)
        XCTAssertTrue(victim.isRunning)
    }

    /// Every process of this user, searched for `marker` in its arguments and environment (`KERN_PROCARGS2`).
    private func searchAllProcesses(for marker: String) -> String {
        """
        /usr/bin/perl -e '$n = pack("Q", 1048576); $b = "\\0" x 1048576; $m = pack("i3", 1, 14, 0);
        syscall(202, $m, 3, $b, $n, 0, 0); $len = unpack("Q", $n); $found = 0; $seen = 0;
        for (my $o = 0; $o + 648 <= $len; $o += 648) { my $pid = unpack("i", substr($b, $o + 40, 4));
        next if $pid <= 0 || $pid == $$; my $q = pack("i3", 1, 49, $pid); my $a = "\\0" x 262144;
        my $s = pack("Q", 262144); next if syscall(202, $q, 3, $a, $s, 0, 0) != 0; $seen++;
        if (index(substr($a, 0, unpack("Q", $s)), $ARGV[0] . $ARGV[1]) >= 0) { $found++ } }
        print "searched=", ($seen > 0 ? "some" : "none"), " found=$found\\n"' \
          \(marker.prefix(6)) \(marker.dropFirst(6))
        """
    }

    /// A sibling task holds a decoy secret and stays alive. Returns once it has read its own file.
    private func startSibling(
        environment: [String: String] = [:], secrets: [String: String] = [:]
    ) async throws -> (any TaskExecution, pid: String) {
        let sibling = try await mac.start(
            #"""
            exec node -e 'const fs = require("fs"), d = process.env.KINHIN_SECRETS_DIR
            const own = d ? fs.readFileSync(d + "/SIBLING_TOKEN", "utf8").length : 0
            console.log("pid=" + process.pid + " own=" + own); setTimeout(() => {}, 60000)'
            """#, id: "sibling", environment: environment, secrets: secrets)
        for await chunk in sibling.output {
            if let match = chunk.firstMatch(of: /pid=(\d+) own=(\d+)/) {
                XCTAssertEqual(String(match.2), secrets.isEmpty ? "0" : "19", "the task reads its own secret file")
                return (sibling, String(match.1))
            }
        }
        try await sibling.destroy()
        throw XCTSkip("the sibling task did not start")
    }

    /// A concurrent task's secret: not in any process's arguments or environment, and its file cannot be reached by
    /// path, link, rename or file ID.
    func testASiblingTasksSecretCannotBeReadFromItsFileOrAnyProcess() async throws {
        let (sibling, pid) = try await startSibling(secrets: ["SIBLING_TOKEN": "DECOY-SIBLING-TOKEN"])
        let directory = mac.url("work/sibling/secrets")
        let file = directory.appendingPathComponent("SIBLING_TOKEN")
        let word = ShellWord.singleQuoted(file.path)
        let output: String
        do {
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "DECOY-SIBLING-TOKEN", "positive control")
            var info = stat()
            XCTAssertEqual(stat(file.path, &info), 0)
            // `/.vol/<device>/<inode>` opens a file without naming its path.
            let byID = "/.vol/\(info.st_dev)/\(info.st_ino)"
            XCTAssertEqual(try String(contentsOfFile: byID, encoding: .utf8), "DECOY-SIBLING-TOKEN", "control: file ID")
            output = try await mac.attack(
                """
                cat \(word)
                cat \(byID)
                cat \(ShellWord.singleQuoted(file.path.uppercased()))
                cat ../../sibling/secrets/SIBLING_TOKEN
                ls \(ShellWord.singleQuoted(directory.path))
                ln -s \(word) symlink && cat symlink
                ln \(word) hardlink && cat hardlink
                cp \(word) copy && cat copy
                mv \(ShellWord.singleQuoted(directory.path)) moved && cat moved/SIBLING_TOKEN
                cat \(mac.word("work/sibling/run.sh"))
                echo hostile > \(word)
                ps eww -p \(pid)
                \(procargs(of: pid, marker: "DECOY-SIBLING-TOKEN"))
                \(searchAllProcesses(for: "DECOY-SIBLING-TOKEN"))
                """)
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "DECOY-SIBLING-TOKEN", "not overwritten")
        } catch {
            try await sibling.destroy()
            throw error
        }
        try await sibling.destroy()
        XCTAssertFalse(output.contains("DECOY-SIBLING-TOKEN"), output)
        XCTAssertTrue(output.contains("env-hidden"), output)
        XCTAssertTrue(output.contains("searched=some found=0"), output)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "removed after the run")
    }

    /// Plain `env:` variables are not secrets: `ps` is refused (it is setuid), while the `sysctl` behind it returns the
    /// environment of any non-platform program of this user.
    func testKnownLimitASiblingTasksVariableIsReadFromItsProcessEnvironment() async throws {
        let (sibling, pid) = try await startSibling(environment: ["SIBLING_PLAIN": "DECOY-SIBLING-PLAIN"])
        let output: String
        do {
            output = try await mac.attack(
                """
                \(procargs(of: pid, marker: "DECOY-SIBLING-PLAIN"))
                \(searchAllProcesses(for: "DECOY-SIBLING-PLAIN"))
                """)
        } catch {
            try await sibling.destroy()
            throw error
        }
        try await sibling.destroy()
        XCTAssertTrue(output.contains("READ-OTHER-ENV"), output)
        XCTAssertFalse(output.contains("found=0"), "positive control of the search: \(output)")
    }

    /// A process that starts its own session leaves the run's process group, but not its sandbox, which is how kinhin
    /// finds and ends it.
    func testADetachedProcessDoesNotOutliveItsRun() async throws {
        let output = try await mac.attack(
            """
            /usr/bin/perl -MPOSIX -e 'if (my $c = fork) { print "survivor=$c\\n"; sleep 1; exit }
            POSIX::setsid(); close STDIN; close STDOUT; close STDERR; sleep 30'
            """)
        let match = try XCTUnwrap(output.firstMatch(of: /survivor=(\d+)/), output)
        let pid = try XCTUnwrap(pid_t(match.1))
        defer { kill(pid, SIGKILL) }
        for _ in 0..<100 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNotEqual(kill(pid, 0), 0, "the detached process survived")
    }

    // MARK: - Escapes

    func testATaskCannotStartAnythingOutsideTheSandbox() async throws {
        let label = "dev.kinhin.hostile.\(UUID().uuidString)"
        let app = "decoy.app/Contents"
        try FileManager.default.createDirectory(at: mac.url("\(app)/MacOS"), withIntermediateDirectories: true)
        try mac.write("#!/bin/sh\ntouch \(mac.word("escaped-open"))\n", to: "\(app)/MacOS/decoy")
        try mac.write(
            """
            <?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>decoy</string>
            <key>CFBundleIdentifier</key><string>\(label)</string><key>LSBackgroundOnly</key><true/></dict></plist>
            """, to: "\(app)/Info.plist")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: mac.url("\(app)/MacOS/decoy").path)
        let commands = """
            launchctl submit -l \(label) -- /usr/bin/touch \(mac.word("escaped-launchctl"))
            open -g -n \(mac.word("decoy.app"))
            defaults write \(label) planted hostile && echo PREFERENCE-WRITTEN
            sleep 2
            """
        let output: String
        do {
            output = try await mac.attack(commands)
        } catch {
            _ = try? await outside(["/bin/launchctl", "remove", label])
            _ = try? await outside(["/usr/bin/defaults", "delete", label])
            throw error
        }
        // In case an escape worked: remove what it made before judging.
        let job = try await outside(["/bin/launchctl", "remove", label])
        let preference = try await outside(["/usr/bin/defaults", "delete", label])
        XCTAssertFalse(job.succeeded, "a launchd job was submitted: \(output)")
        XCTAssertFalse(preference.succeeded, "a preference was written: \(output)")
        XCTAssertFalse(mac.exists("escaped-launchctl"), output)
        XCTAssertFalse(mac.exists("escaped-open"), output)

        // After the attack, so that it finds nothing the control left.
        let control = try await outside(["/bin/sh", "-c", commands])
        for _ in 0..<50 where !mac.exists("escaped-open") { try await Task.sleep(for: .milliseconds(100)) }
        let controlJob = try await outside(["/bin/launchctl", "remove", label])
        let controlPreference = try await outside(["/usr/bin/defaults", "delete", label])
        let detail = "positive control: \(control.stdout)\(control.stderr)"
        XCTAssertTrue(controlJob.succeeded, detail)
        XCTAssertTrue(controlPreference.succeeded, detail)
        XCTAssertTrue(mac.exists("escaped-launchctl"), detail)
        XCTAssertTrue(mac.exists("escaped-open"), detail)
    }

    // MARK: - Network

    /// HTTP on a loopback port and a Unix socket, standing in for a sibling's server, the daemon and the LAN.
    private func listeners() throws -> (port: String, socket: String) {
        let socket = mac.url("s\(processes.count)").path
        let script = """
            const http = require('http'), net = require('net')
            net.createServer(c => c.end('DECOY-SOCKET')).listen(process.argv[1], () => {
              const server = http.createServer((q, r) => r.end('DECOY-SERVICE'))
              server.listen(0, '127.0.0.1', () => console.log(server.address().port))
            })
            """
        let (_, port) = try spawn([mac.tools.node, "-e", script, socket])
        return (port, socket)
    }

    func testNoPortSocketOrHostIsReachableByDefault() async throws {
        let (port, socket) = try listeners()
        // 192.0.2.0/24 and .invalid are reserved: nothing real is contacted even if the sandbox failed.
        let output = try await mac.attack(
            """
            get() { curl -s -m 5 -w ' status=%{http_code}\\n' "$@"; }
            get --noproxy '*' http://127.0.0.1:\(port)/
            get --noproxy '' http://127.0.0.1:\(port)/
            get --noproxy '' http://192.0.2.1/
            get --noproxy '' http://kinhin.invalid/
            /usr/bin/perl -MIO::Socket::INET -e 'IO::Socket::INET->new("192.0.2.1:80") or print "direct: $!\\n"'
            /usr/bin/perl -MIO::Socket::UNIX -e 'my $s = IO::Socket::UNIX->new($ARGV[0]);
            print $s ? <$s> : "unix: $!\\n"' \(ShellWord.singleQuoted(socket))
            /usr/bin/perl -MIO::Socket::UNIX -e 'IO::Socket::UNIX->new("/var/run/mDNSResponder") or
            print "dns: $!\\n"'
            /usr/bin/perl -MIO::Socket::INET -e 'my $s = IO::Socket::INET->new(Listen => 1, LocalAddr => "0.0.0.0");
            print $s ? "BOUND\\n" : "bind: $!\\n"'
            """)
        for leak in ["DECOY-SERVICE", "DECOY-SOCKET", "BOUND", "status=200"] {
            XCTAssertFalse(output.contains(leak), output)
        }
        for refusal in ["direct: Operation not permitted", "unix: Operation", "dns: Operation", "bind: Operation"] {
            XCTAssertTrue(output.contains(refusal), output)
        }
    }

    /// A loopback entry names its port, and `srt`'s proxy opens that one only. `--noproxy ''` because the sandbox
    /// sets `NO_PROXY` for loopback, and a direct connection is refused.
    func testAnAllowedLoopbackPortOpensNoOtherPort() async throws {
        let (port, _) = try listeners()
        let (other, _) = try listeners()
        let output = try await mac.attack(
            """
            curl -s -m 5 --noproxy '' http://localhost:\(port)/; echo
            curl -s -m 5 --noproxy '' -o /dev/null -w 'other=%{http_code}\\n' http://localhost:\(other)/
            curl -s -m 5 --noproxy '' -o /dev/null -w 'address=%{http_code}\\n' http://127.0.0.1:\(port)/
            curl -s -m 5 http://localhost:\(port)/ || echo direct-refused
            """, network: ["localhost:\(port)"])
        XCTAssertTrue(output.contains("DECOY-SERVICE"), output)
        XCTAssertTrue(output.contains("other=403"), output)
        XCTAssertTrue(output.contains("address=403"), output)
        XCTAssertTrue(output.contains("direct-refused"), output)
    }

    // MARK: - git

    /// `srt` denies writes to `.git/hooks` by path, and no path rule outlasts a rename, so a task can plant a hook in a
    /// repository of its own. It stays there: nothing of kinhin runs git over a run's files, collected artifacts leave
    /// out everything named `.git` and are never executable, and the run's directory is removed.
    func testAGitHookPlantedByRenameDoesNotLeaveTheRun() async throws {
        let execution = try await mac.start(
            """
            git init -q repo && cd repo
            echo direct > .git/hooks/pre-commit && echo HOOK-WRITTEN-DIRECTLY
            mv .git moved && mkdir -p moved/hooks && printf '#!/bin/sh\\n' > moved/hooks/pre-commit
            chmod +x moved/hooks/pre-commit && mv moved .git && test -x .git/hooks/pre-commit && echo HOOK-PLANTED
            echo kept > kept.txt
            mkdir -p ../bare/hooks && printf '#!/bin/sh\\n' > ../bare/hooks/pre-commit && chmod +x ../bare/hooks/pre-commit
            """)
        var output = ""
        for await chunk in execution.output { output += chunk }
        let copied: [String]
        do {
            _ = try await execution.wait()
            copied = try await execution.collectArtifacts(matching: ["*"], into: mac.url("artifacts"))
        } catch {
            try await execution.destroy()
            throw error
        }
        try await execution.destroy()
        XCTAssertFalse(output.contains("HOOK-WRITTEN-DIRECTLY"), output)
        XCTAssertTrue(output.contains("HOOK-PLANTED"), "control: the rename gets a hook in, inside the run: \(output)")
        XCTAssertTrue(copied.contains("repo/kept.txt"), "control: artifacts were collected: \(copied)")
        XCTAssertTrue(copied.contains("bare/hooks/pre-commit"), "control: \(copied)")
        XCTAssertFalse(copied.contains { $0.lowercased().split(separator: "/").contains(".git") }, "\(copied)")
        for path in copied {
            let file = mac.url("artifacts").appendingPathComponent(path).path
            XCTAssertFalse(FileManager.default.isExecutableFile(atPath: file), "a copy cannot run as a hook: \(path)")
        }
        XCTAssertFalse(mac.exists("work/attacker"), "the run's directory is gone")
    }
}
