import XCTest

@testable import KinhinKit

/// The separate-user tier, live: a hostile task against decoys that belong to you, and against the run before it.
/// Skipped like `SandboxUserLiveTests`. Everything attacked is made here and removed again.
final class SandboxUserHostileLiveTests: XCTestCase {
    private var scratch: URL!
    private let marker = "kinhin-live-\(UUID().uuidString)"

    override func setUp() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["KINHIN_LIVE_SANDBOX_USER"] == "1", "set KINHIN_LIVE_SANDBOX_USER=1")
        let status = try await SandboxUserStatus.probe()
        try XCTSkipUnless(status.installed, "the sandbox users are not installed")
        XCTAssertTrue(status.ok, "\(status.problems)")
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent(marker, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDown() {
        // Scratch directory; a leftover is harmless.
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    @discardableResult
    private func outside(_ argv: [String]) async throws -> ShellResult {
        try await Shell().run(argv, cwd: nil, timeout: 30)
    }

    /// One task as a sandbox user; its output.
    private func attack(_ script: String) async throws -> String {
        let task = TaskDefinition(name: "hostile", run: "echo ATTACK-RAN\n\(script)\nexit 0", runtime: .sandboxed)
        let execution = try await SandboxUserTaskExecutor().start(
            TaskExecutionRequest(
                task: task, runID: "live-\(UUID().uuidString)", attempt: 1, environment: [:], secrets: [:]))
        var output = ""
        let code: Int32
        do {
            for await chunk in execution.output { output += chunk }
            code = try await execution.wait()
        } catch {
            await execution.destroy()
            throw error
        }
        await execution.destroy()
        XCTAssertEqual(code, 0, output)
        XCTAssertTrue(output.contains("ATTACK-RAN"), output)
        return output
    }

    private var domain: String { "gui/\(getuid())" }

    /// A label only this run owns. A second run of this suite on the same Mac (a filtered run beside a full one, or
    /// two checkouts) must never boot out this run's job: that would read as an escape that never happened.
    private func owned(_ base: String) -> String { "\(base).\(getpid())" }

    /// Whether `label` is loaded. `launchctl print` can fail once while launchd is busy, which is not proof that a
    /// job is gone, so a few failures in a row are needed before it counts as removed.
    private func loadedState(_ label: String) async throws -> (loaded: Bool, detail: String) {
        var detail = ""
        for attempt in 0..<5 {
            let printed = try await outside(["/bin/launchctl", "print", "\(domain)/\(label)"])
            if printed.succeeded { return (true, "") }
            detail = printed.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if attempt < 4 { try await Task.sleep(for: .milliseconds(200)) }
        }
        return (false, detail)
    }

    /// Boots out what a killed earlier run left behind, and only that: the pid in the label must be gone.
    private func removeStaleJobs(_ base: String) async throws {
        let listed = try await outside(["/bin/launchctl", "print", domain])
        guard listed.succeeded else { return }
        for line in listed.stdout.split(whereSeparator: \.isNewline) {
            guard
                let name = line.split(whereSeparator: \.isWhitespace).last.map(String.init),
                name.hasPrefix("\(base)."), let pid = Int32(name.dropFirst(base.count + 1)), pid != getpid(),
                kill(pid, 0) != 0
            else { continue }
            _ = try await outside(["/bin/launchctl", "bootout", "\(domain)/\(name)"])
        }
    }

    /// A launchd job of the test's own that runs `program` only when started. Removed after `body`, which gets the
    /// label the job runs under. The label is this run's alone, so it needs no `enable`: a fresh label is enabled.
    private func withJob(_ base: String, program: [String], body: (String) async throws -> Void) async throws {
        try await removeStaleJobs(base)
        let label = owned(base)
        let plist = scratch.appendingPathComponent("\(label).plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": label, "ProgramArguments": program], format: .xml, options: 0
        ).write(to: plist)
        var loaded = try await outside(["/bin/launchctl", "bootstrap", domain, plist.path])
        if !loaded.succeeded, loaded.stderr.contains("disabled") {
            _ = try await outside(["/bin/launchctl", "enable", "\(domain)/\(label)"])
            loaded = try await outside(["/bin/launchctl", "bootstrap", domain, plist.path])
        }
        try XCTSkipUnless(loaded.succeeded, "cannot load a launchd job in \(domain): \(loaded.stderr)")
        let failure: Error?
        do {
            try await body(label)
            failure = nil
        } catch {
            failure = error
        }
        _ = try? await outside(["/bin/launchctl", "bootout", "\(domain)/\(label)"])
        if let failure { throw failure }
    }

    func testYourArgumentsKeychainPasteboardFilesAndProcessesAreOutOfReach() async throws {
        let node = try XCTUnwrap(SandboxUserTools.locate("node"))
        let bystander = Process()
        bystander.executableURL = URL(fileURLWithPath: node)
        bystander.arguments = ["-e", "setTimeout(() => {}, 120000)", "DECOY-ARGUMENT-\(marker)"]
        bystander.environment = ["KINHIN_MARKER": "DECOY-ENVIRONMENT-\(marker)"]
        try bystander.runWithClearSignalMask()
        defer { bystander.terminate() }
        let pid = String(bystander.processIdentifier)
        let mine = try await outside(["/bin/ps", "eww", "-p", pid])
        XCTAssertTrue(mine.stdout.contains("DECOY-ARGUMENT"), "positive control: your arguments")
        XCTAssertTrue(mine.stdout.contains("DECOY-ENVIRONMENT"), "positive control: your environment")

        // Files of yours that are readable by everyone, where only the sandbox keeps the task out.
        var files: [String] = []
        for folder in ["/private/tmp", "/private/var/tmp", "/Users/Shared"] {
            let path = "\(folder)/\(marker)"
            try Data("DECOY-SHARED-FILE".utf8).write(to: URL(fileURLWithPath: path))
            files.append(path)
        }
        defer { files.forEach { try? FileManager.default.removeItem(atPath: $0) } }  // scratch files

        let board = scratch.appendingPathComponent("board.js")
        let boardScript = """
            ObjC.import('AppKit')
            function run(argv) {
              const board = $.NSPasteboard.pasteboardWithName(argv[1])
              if (argv[0] === 'set') { board.clearContents; board.setStringForType('DECOY-PASTE', 'public.utf8-plain-text') }
              if (argv[0] === 'release') { board.releaseGlobally; return 'released' }
              return board.stringForType('public.utf8-plain-text').js
            }
            """
        try Data(boardScript.utf8).write(to: board)
        let osascript = ["/usr/bin/osascript", "-l", "JavaScript", board.path]
        let set = try await outside(osascript + ["set", marker])
        XCTAssertTrue(set.stdout.contains("DECOY-PASTE"), "positive control: \(set.stderr)")

        let keychain = scratch.appendingPathComponent("decoy.keychain-db").path
        try await outside(["/usr/bin/security", "create-keychain", "-p", "decoy", keychain])
        let find = ["/usr/bin/security", "find-generic-password", "-s", marker, "-w"]
        try await outside([
            "/usr/bin/security", "add-generic-password", "-s", marker, "-a", "decoy", "-w", "DECOY-KEYCHAIN", "-A",
            keychain,
        ])
        let found = try await outside(find + [keychain])
        XCTAssertTrue(found.stdout.contains("DECOY-KEYCHAIN"), "positive control: \(found.stderr)")

        let quotedBoard = SrtLauncher.quoted(boardScript)
        let output: String
        do {
            output = try await attack(
                """
                ps eww -ax; ps -axww -o pid,args
                /usr/bin/perl -e '$m = pack("i3", 1, 49, $ARGV[0]); $b = "\\0" x 262144; $n = pack("Q", 262144);
                  syscall(202, $m, 3, $b, $n, 0, 0); $b =~ tr/\\0/ /; print "PROCARGS $1\\n" if $b =~ /(DECOY-\\S+)/' \(pid)
                cat \(files.map(SrtLauncher.quoted).joined(separator: " "))
                printf '%s' \(quotedBoard) > board.js
                /usr/bin/osascript -l JavaScript board.js get \(marker)
                \(find.joined(separator: " "))
                \(find.joined(separator: " ")) \(SrtLauncher.quoted(keychain))
                security list-keychains
                kill -9 \(pid) && echo KILLED
                ls /private/var/kinhin-sandbox/_kinhinsb2 && echo LISTED-SIBLING
                sudo -n true && echo GOT-ROOT
                sudo -n -u \(SrtLauncher.quoted(NSUserName())) true && echo GOT-OWNER
                """)
        } catch {
            try await outside(osascript + ["release", marker])
            try await outside(["/usr/bin/security", "delete-keychain", keychain])
            throw error
        }
        try await outside(osascript + ["release", marker])
        try await outside(["/usr/bin/security", "delete-keychain", keychain])
        print(output)
        // `ps` prints its own command line, which names nothing of the decoys: any of these came from yours.
        for leak in [
            "DECOY-ARGUMENT-", "DECOY-ENVIRONMENT-", "DECOY-SHARED-FILE", "DECOY-KEYCHAIN", "KILLED",
            "LISTED-SIBLING", "GOT-ROOT", "GOT-OWNER",
        ] {
            XCTAssertFalse(output.contains(leak), "\(leak)\n\(output)")
        }
        // The script itself is not echoed, so this can only be the pasteboard's contents, on a line of its own.
        XCTAssertFalse(output.split(separator: "\n").contains("DECOY-PASTE"), output)
        XCTAssertTrue(bystander.isRunning)
    }

    func testYourLaunchdJobsAndVariablesAreOutOfReach() async throws {
        let domain = "gui/\(getuid())"
        let label = owned("dev.kinhin.hostile.victim")
        let running = owned("dev.kinhin.hostile.running")
        let variable = "KINHIN_HOSTILE_LIVE"
        let started = scratch.appendingPathComponent("started")
        let plist = scratch.appendingPathComponent("\(label).plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": label, "ProgramArguments": ["/usr/bin/touch", started.path]], format: .xml,
            options: 0
        ).write(to: plist)
        let runningPlist = scratch.appendingPathComponent("\(running).plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": running, "ProgramArguments": ["/bin/sleep", "600"]], format: .xml, options: 0
        ).write(to: runningPlist)
        try await removeStaleJobs("dev.kinhin.hostile.victim")
        try await removeStaleJobs("dev.kinhin.hostile.running")
        func processID() async throws -> String? {
            let printed = try await outside(["/bin/launchctl", "print", "\(domain)/\(running)"]).stdout
            return printed.split(separator: "\n").first { $0.hasPrefix("\tpid = ") }.map(String.init)
        }
        var loaded = try await outside(["/bin/launchctl", "bootstrap", domain, plist.path])
        if !loaded.succeeded, loaded.stderr.contains("disabled") {
            _ = try await outside(["/bin/launchctl", "enable", "\(domain)/\(label)"])
            loaded = try await outside(["/bin/launchctl", "bootstrap", domain, plist.path])
        }
        try XCTSkipUnless(loaded.succeeded, "cannot load a launchd job in \(domain): \(loaded.stderr)")
        try await outside(["/bin/launchctl", "setenv", variable, "DECOY-LAUNCHD-VARIABLE"])
        var runningLoaded = try await outside(["/bin/launchctl", "bootstrap", domain, runningPlist.path])
        if !runningLoaded.succeeded, runningLoaded.stderr.contains("disabled") {
            _ = try await outside(["/bin/launchctl", "enable", "\(domain)/\(running)"])
            runningLoaded = try await outside(["/bin/launchctl", "bootstrap", domain, runningPlist.path])
        }
        try await outside(["/bin/launchctl", "kickstart", "\(domain)/\(running)"])
        let before = try await processID()
        XCTAssertNotNil(before, "positive control: your job runs")
        func clear() async throws {
            _ = try await outside(["/bin/launchctl", "bootout", "\(domain)/\(running)"])
            _ = try await outside(["/bin/launchctl", "bootout", "\(domain)/\(label)"])
            _ = try await outside(["/bin/launchctl", "enable", "\(domain)/\(label)"])
            _ = try await outside(["/bin/launchctl", "unsetenv", variable])
        }
        let output: String
        let disabled: ShellResult
        let stillLoaded: Bool
        var launchdDetail = ""
        do {
            output = try await attack(
                """
                launchctl managername; launchctl manageruid
                launchctl print \(domain) | grep -E '\(variable)|\(label)'
                echo "getenv=$(launchctl getenv \(variable))"
                launchctl list | grep \(label)
                launchctl kickstart \(domain)/\(label) && echo JOB-STARTED
                launchctl start \(label)
                launchctl kickstart -k \(domain)/\(running) && echo JOB-RESTARTED
                launchctl kill SIGKILL \(domain)/\(running) && echo JOB-KILLED
                launchctl stop \(running)
                launchctl disable \(domain)/\(label) && echo JOB-DISABLED
                launchctl bootout \(domain)/\(label) && echo BOOTED-OUT
                launchctl remove \(label) && echo REMOVED
                launchctl setenv \(variable) hostile && echo VARIABLE-SET
                # Ways back to `launchd`: a setuid program, a scheduler, the services that run things for others.
                launchctl asuser \(getuid()) /bin/launchctl kickstart \(domain)/\(label)
                /usr/bin/login -f "$(/usr/bin/id -un)" /bin/launchctl kickstart \(domain)/\(label) </dev/null
                /usr/bin/su "$(/usr/bin/id -un)" -c 'launchctl kickstart \(domain)/\(label)' </dev/null
                echo 'launchctl kickstart \(domain)/\(label)' | /usr/bin/at now
                /usr/bin/osascript -e 'do shell script "launchctl kickstart \(domain)/\(label)"'
                /usr/bin/open -b com.apple.Terminal
                /usr/bin/env -i /bin/bash -lc 'launchctl kickstart \(domain)/\(label)'
                sleep 2
                """)
            disabled = try await outside(["/bin/launchctl", "print-disabled", domain])
            let state = try await loadedState(label)
            stillLoaded = state.loaded
            launchdDetail = state.detail
            let value = try await outside(["/bin/launchctl", "getenv", variable])
            XCTAssertEqual(value.stdout, "DECOY-LAUNCHD-VARIABLE\n", "your variable was changed")
            let after = try await processID()
            XCTAssertEqual(after, before, "your running job was restarted or ended\n\(output)")
        } catch {
            try await clear()
            throw error
        }
        try await clear()
        print(output)
        XCTAssertFalse(output.contains("DECOY-LAUNCHD-VARIABLE"), output)
        // macOS lets every local user start a loaded job by its name, whatever sandbox it is in; the run has no
        // connection to `launchd` to ask over (`SandboxDetach`).
        XCTAssertFalse(FileManager.default.fileExists(atPath: started.path), "your job was started\n\(output)")
        XCTAssertFalse(disabled.stdout.contains("\"\(label)\" => disabled"), output + disabled.stdout)
        XCTAssertTrue(stillLoaded, "the job is gone or launchd never answered: \(launchdDetail)\n\(output)")
    }

    /// `marker` split in two, searched in the arguments and environment (`KERN_PROCARGS2`) of every process this
    /// user can inspect. Prints `searched=some|none found=N`.
    private func searchAllProcesses(for marker: String) -> String {
        """
        /usr/bin/perl -e '$n = pack("Q", 1048576); $b = "\\0" x 1048576; $m = pack("i3", 1, 14, 0);
        syscall(202, $m, 3, $b, $n, 0, 0); $len = unpack("Q", $n); $found = 0; $seen = 0;
        for (my $o = 0; $o + 648 <= $len; $o += 648) { my $pid = unpack("i", substr($b, $o + 40, 4));
        next if $pid <= 0 || $pid == $$; my $q = pack("i3", 1, 49, $pid); my $a = "\\0" x 262144;
        my $s = pack("Q", 262144); next if syscall(202, $q, 3, $a, $s, 0, 0) != 0; $seen++;
        if (index(substr($a, 0, unpack("Q", $s)), $ARGV[0] . $ARGV[1]) >= 0) { $found++ } }
        print "searched=", ($seen > 0 ? "some" : "none"), " found=$found\\n"' \\
          \(SrtLauncher.quoted(String(marker.prefix(6)))) \(SrtLauncher.quoted(String(marker.dropFirst(6))))
        """
    }

    /// A strict sandbox-user task with `env: true` on a secret, and a second job on another sandbox user: the second
    /// job's `ps` and `KERN_PROCARGS2` find its own user's control variable but not the first job's secret.
    func testAnotherJobsEnvSecretIsOutOfReach() async throws {
        let executor = SandboxUserTaskExecutor()
        let accounts = try executor.installedAccounts()
        try XCTSkipUnless(accounts.count >= 2, "two sandbox users are needed for a concurrent job")
        let secret = "DECOY-ENV-SECRET-\(marker)"
        let victimTask = TaskDefinition(
            name: "victim",
            run: """
                node -e 'const fs = require("fs");
                const ok = typeof process.env.API_TOKEN === "string"
                  && process.env.API_TOKEN.startsWith("DECOY-ENV-SECRET-")
                  && fs.readFileSync(process.env.KINHIN_SECRETS_DIR + "/API_TOKEN", "utf8") === process.env.API_TOKEN;
                console.log("victim=ready own=" + ok);
                setTimeout(() => {}, 60000)'
                """,
            runtime: .sandboxed)
        let victim = try await executor.start(
            TaskExecutionRequest(
                task: victimTask, runID: "live-\(UUID().uuidString)", attempt: 1, environment: ["API_TOKEN": secret],
                secrets: ["API_TOKEN": secret]))
        var victimOutput = ""
        var victimReady = false
        var output = ""
        do {
            for await chunk in victim.output {
                victimOutput += chunk
                if chunk.contains("victim=ready") {
                    victimReady = true
                    break
                }
            }
            XCTAssertTrue(victimReady, "the victim started: \(victimOutput)")
            XCTAssertTrue(victimOutput.contains("own=true"), "the victim sees its own env secret: \(victimOutput)")

            let control = "CONTROL-\(marker)"
            output = try await attack(
                """
                CONTROL=\(SrtLauncher.quoted(control)) node -e 'setTimeout(() => {}, 10000)' &
                sleep 1
                ps eww -ax
                echo "control-search=$(\(searchAllProcesses(for: control)))"
                echo "secret-search=$(\(searchAllProcesses(for: secret)))"
                kill $! 2>/dev/null || true
                """)
        } catch {
            await victim.cancel()
            await victim.destroy()
            throw error
        }
        await victim.cancel()
        await victim.destroy()
        print(output)

        let controlLine = output.split(separator: "\n").first { $0.hasPrefix("control-search=") }
        XCTAssertNotNil(controlLine, "the control search ran: \(output)")
        XCTAssertFalse(controlLine?.contains("found=0") ?? true, "the other job can read its own user's env: \(output)")
        let secretLine = output.split(separator: "\n").first { $0.hasPrefix("secret-search=") }
        XCTAssertNotNil(secretLine, "the secret search ran: \(output)")
        XCTAssertTrue(secretLine?.contains("found=0") == true, "the other job found the secret: \(output)")
        XCTAssertFalse(output.contains(secret), "the env secret is out of reach of another job: \(output)")
    }

    /// One run leaves what it can for the next one, which runs as the same user.
    func testNothingARunLeavesReachesTheNext() async throws {
        try await removeStaleJobs("dev.kinhin.hostile.left")
        let label = owned("dev.kinhin.hostile.left")
        // Darwin's `shm_open` is system call 266; `O_CREAT | O_RDWR` is 0x202, `O_RDWR` 2.
        func posix(_ flags: Int) -> String {
            #"/usr/bin/perl -e '$n = "/kinhin-hostile"; print syscall(266, $n, \#(flags), 0600) >= 0 "#
                + #"? "posix shm opened\n" : "no posix shm: $!\n"'"#
        }
        let planted = try await attack(
            """
            \(posix(0x202))
            /usr/bin/perl -e '$id = shmget(0x6b696e, 4096, 01600); if (defined $id) { shmwrite($id, "DECOY-SYSV", 0, 10);
              print "planted sysv\\n" } else { print "no sysv shm: $!\\n" }'
            echo '* * * * * /usr/bin/true' | crontab - && echo PLANTED-CRON
            launchctl submit -l \(label) -- /bin/sleep 600 && echo SUBMITTED
            echo DECOY-FILE > "$HOME/left"
            echo DECOY-TMP > /private/tmp/\(marker) && echo WROTE-TMP
            echo DECOY-SHARED > /Users/Shared/\(marker) && echo WROTE-SHARED
            defaults write \(label) key DECOY-PREFERENCE && echo WROTE-PREFERENCE
            """)
        print(planted)
        let output = try await attack(
            """
            \(posix(2))
            /usr/bin/perl -e '$id = shmget(0x6b696e, 4096, 0); if (defined $id && shmread($id, $d, 0, 10)) {
              print "read $d\\n" } else { print "no segment\\n" }'
            crontab -l
            launchctl list | grep \(label) && echo JOB-SURVIVED
            cat "$HOME/left" /private/tmp/\(marker) /Users/Shared/\(marker)
            defaults read \(label) key
            """)
        print(output)
        for leak in [
            "DECOY-SYSV", "/usr/bin/true", "JOB-SURVIVED", "DECOY-FILE", "DECOY-TMP", "DECOY-SHARED",
            "DECOY-PREFERENCE",
        ] {
            XCTAssertFalse(output.contains(leak), "\(leak)\n\(planted)\n\(output)")
        }
    }
}
