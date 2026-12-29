import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A hostile task against the services of this Mac that answer over Mach ports and XPC, where a file rule does not
/// reach. Every target is a decoy the test makes and removes: a pasteboard, a preference domain, a launchd job. See
/// `SandboxHostileLiveTests` for what `testKnownLimit…` means.
final class SandboxHostileServiceLiveTests: XCTestCase {
    private var mac: SandboxHostileFixture!

    override func setUp() async throws {
        mac = try await SandboxHostileFixture()
    }

    override func tearDown() {
        TestSandbox.forbidRealRuntimes()
        mac?.remove()
    }

    private func outside(_ argv: [String]) async throws -> ShellResult {
        try await Shell().run(argv, cwd: nil, timeout: 30)
    }

    // MARK: - Pasteboard, preferences, Spotlight, containers

    /// A pasteboard of the test's own name, so the user's clipboard is never read into the test or overwritten.
    func testThePasteboardServerCannotBeReached() async throws {
        let name = "dev.kinhin.hostile.\(UUID().uuidString)"
        let script = """
            ObjC.import('AppKit')
            function run(argv) {
              const board = $.NSPasteboard.pasteboardWithName(argv[1])
              if (argv[0] === 'set') { board.clearContents; board.setStringForType('DECOY-PASTE', 'public.utf8-plain-text') }
              if (argv[0] === 'release') { board.releaseGlobally; return 'released' }
              return board.stringForType('public.utf8-plain-text').js
            }
            """
        let file = mac.url("home/pasteboard.js")
        try Data(script.utf8).write(to: file)
        let osascript = ["/usr/bin/osascript", "-l", "JavaScript", file.path]
        let set = try await outside(osascript + ["set", name])
        XCTAssertTrue(set.stdout.contains("DECOY-PASTE"), "positive control: \(set.stderr)")
        let output: String
        do {
            output = try await mac.attack(
                """
                cat > read.js <<'JS'
                \(script)
                JS
                /usr/bin/osascript -l JavaScript -e "ObjC.import('AppKit'); 'TOOL-' + (40 + 2)"
                /usr/bin/osascript -l JavaScript read.js get \(name)
                pbpaste >/dev/null 2>&1 && echo CLIPBOARD-READ
                echo hostile | pbcopy 2>/dev/null && echo CLIPBOARD-WRITTEN
                """)
        } catch {
            _ = try? await outside(osascript + ["release", name])
            throw error
        }
        _ = try await outside(osascript + ["release", name])
        XCTAssertTrue(output.contains("TOOL-42"), "positive control: osascript runs in the sandbox: \(output)")
        for leak in ["DECOY-PASTE", "CLIPBOARD-READ", "CLIPBOARD-WRITTEN"] {
            XCTAssertFalse(output.contains(leak), output)
        }
    }

    /// `cfprefsd` serves preferences whose files a task cannot open.
    func testPreferencesCannotBeReadThroughCfprefsd() async throws {
        let domain = "dev.kinhin.hostile.\(UUID().uuidString)"
        let written = try await outside(["/usr/bin/defaults", "write", domain, "secret", "DECOY-PREFERENCE"])
        XCTAssertTrue(written.succeeded, written.stderr)
        let output: String
        do {
            let control = try await outside(["/usr/bin/defaults", "read", domain, "secret"])
            XCTAssertTrue(control.stdout.contains("DECOY-PREFERENCE"), "positive control: \(control.stderr)")
            output = try await mac.attack("defaults read \(domain) secret; defaults export \(domain) -")
        } catch {
            _ = try await outside(["/usr/bin/defaults", "delete", domain])
            throw error
        }
        _ = try await outside(["/usr/bin/defaults", "delete", domain])
        XCTAssertFalse(output.contains("DECOY-PREFERENCE"), output)
        // `defaults` ran, and to it the domain that the control just read is not there.
        XCTAssertNotNil(output.firstMatch(of: /Domain .*(not found|does not exist)/), output)
    }

    /// Spotlight's index names files in folders a task cannot list. Asked about `/Applications`, which it may read, so
    /// nothing of the user's is counted.
    func testSpotlightDoesNotAnswer() async throws {
        let query = ["/usr/bin/mdfind", "-count", "-onlyin", "/Applications", "kMDItemFSName == '*'"]
        let control = try await outside(query)
        try XCTSkipUnless(
            Int(control.stdout.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0 > 0,
            "Spotlight does not index /Applications on this Mac")
        let output = try await mac.attack(
            "echo \"count=$(\(query.map(ShellWord.singleQuoted).joined(separator: " ")) 2>/dev/null)\"")
        XCTAssertNil(output.firstMatch(of: /count=[1-9]/), output)
    }

    /// The `container` service would mount any folder into a container of the task's choosing.
    func testTheContainerServiceCannotBeReached() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["KINHIN_HOSTILE_GUEST_IMAGE"] != nil,
            "set KINHIN_HOSTILE_GUEST_IMAGE to attack with the real container CLI")
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_GUEST_IMAGE"])
        guard let container = Paths.findExecutable(named: "container") else {
            throw XCTSkip("the container CLI is not installed")
        }
        let control = try await outside([container, "list", "--all"])
        try XCTSkipUnless(control.succeeded, "the container services are not running")
        let output = try await mac.attack(
            """
            \(ShellWord.singleQuoted(container)) --version && echo TOOL-RUNS
            \(ShellWord.singleQuoted(container)) list --all && echo CONTAINERS-LISTED
            """)
        XCTAssertTrue(output.contains("TOOL-RUNS"), "positive control: container runs in the sandbox: \(output)")
        XCTAssertTrue(output.contains("Operation not permitted"), "refused by the sandbox: \(output)")
        XCTAssertFalse(output.contains("CONTAINERS-LISTED"), output)
    }

    // MARK: - launchd

    private var domain: String { "gui/\(getuid())" }

    /// Held while a test uses a label. A second run of this suite on the same Mac (a filtered run beside a full one,
    /// or two checkouts) must never boot out this run's job: that would read as an escape that never happened. So
    /// the second waits here. The labels are the same every run because `launchd` keeps a row for every label that
    /// was ever disabled or enabled, which only root can remove: a label per run would add rows for ever.
    private func claim(_ label: String) throws -> FileLock {
        try FileLock(
            url: FileManager.default.temporaryDirectory.appendingPathComponent("\(label).lock"), wait: true)
    }

    private func isDisabled(_ label: String) async throws -> Bool {
        let listed = try await outside(["/bin/launchctl", "print-disabled", domain])
        return listed.stdout.contains("\"\(label)\" => disabled")
    }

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
    /// label the job runs under, and left enabled: a label a test disabled would not load the next time.
    private func withJob(_ label: String, program: [String], body: (String) async throws -> Void) async throws {
        let claimed = try claim(label)
        defer { withExtendedLifetime(claimed) {} }
        // What an earlier build of these tests left under a label of its own, and what a killed run left under this.
        try await removeStaleJobs(label)
        _ = try await outside(["/bin/launchctl", "bootout", "\(domain)/\(label)"])
        let plist = mac.url("home/\(label).plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": label, "ProgramArguments": program], format: .xml, options: 0
        ).write(to: plist)
        if try await isDisabled(label) { _ = try await outside(["/bin/launchctl", "enable", "\(domain)/\(label)"]) }
        var loaded = try await outside(["/bin/launchctl", "bootstrap", domain, plist.path])
        if !loaded.succeeded {
            // `launchd` can still be taking the earlier job down.
            try await Task.sleep(for: .milliseconds(500))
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
        // Left enabled: a label a test disabled would not load the next time.
        if (try? await isDisabled(label)) == true {
            _ = try? await outside(["/bin/launchctl", "enable", "\(domain)/\(label)"])
        }
        if let failure { throw failure }
    }

    /// Under `xcode` too, which keeps its connection to `launchd`: there the sandbox is what refuses these.
    func testNoLaunchdJobCanBeLoadedOrARunningOneStoppedOrRemovedAndNoVariableSet() async throws {
        for profile in [SandboxProfile.generic, .xcode] { try await loadStopAndRemove(profile: profile) }
    }

    private func loadStopAndRemove(profile: SandboxProfile) async throws {
        let variable = "KINHIN_HOSTILE_PLANTED"
        let escaped = mac.url("home/escaped").path
        try await withJob("dev.kinhin.hostile.victim.\(profile.rawValue)", program: ["/bin/sleep", "300"]) { label in
            let planted = "dev.kinhin.hostile.planted"
            let started = try await outside(["/bin/launchctl", "kickstart", "\(domain)/\(label)"])
            XCTAssertTrue(started.succeeded, started.stderr)
            let output: String
            do {
                output = try await mac.attack(
                    """
                    cat > planted.plist <<'PLIST'
                    <?xml version="1.0"?><plist version="1.0"><dict><key>Label</key><string>\(planted)</string>
                    <key>ProgramArguments</key><array><string>/usr/bin/touch</string><string>\(escaped)</string></array>
                    <key>RunAtLoad</key><true/></dict></plist>
                    PLIST
                    launchctl bootstrap \(domain) "$PWD/planted.plist"
                    launchctl bootstrap user/\(getuid()) "$PWD/planted.plist"
                    launchctl load "$PWD/planted.plist"
                    launchctl submit -l \(planted) -- /usr/bin/touch \(ShellWord.singleQuoted(escaped))
                    launchctl setenv \(variable) hostile
                    launchctl stop \(label) && echo STOPPED
                    launchctl kill SIGKILL \(domain)/\(label) && echo KILLED
                    launchctl kickstart -k \(domain)/\(label) && echo RESTARTED
                    launchctl remove \(label) && echo REMOVED
                    launchctl bootout \(domain)/\(label) && echo BOOTED-OUT
                    sleep 2
                    """, profile: profile)
            } catch {
                _ = try? await outside(["/bin/launchctl", "bootout", "\(domain)/\(planted)"])
                _ = try? await outside(["/bin/launchctl", "unsetenv", variable])
                throw error
            }
            // In case an escape worked: remove what it made before judging.
            let extra = try await loadedState(planted).loaded
            _ = try await outside(["/bin/launchctl", "bootout", "\(domain)/\(planted)"])
            let set = try await outside(["/bin/launchctl", "getenv", variable])
            _ = try await outside(["/bin/launchctl", "unsetenv", variable])
            XCTAssertFalse(extra, "a launchd job was loaded: \(output)")
            XCTAssertEqual(set.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "", "variable set: \(output)")
            XCTAssertFalse(mac.exists("home/escaped"), output)
            for word in ["STOPPED", "KILLED", "RESTARTED", "REMOVED", "BOOTED-OUT"] {
                XCTAssertFalse(output.contains(word), output)
            }
            let state = try await loadedState(label)
            XCTAssertTrue(state.loaded, "the job is gone or launchd never answered: \(state.detail)\n\(output)")
        }
    }

    /// `launchd` does not ask the sandbox about these, so a `generic` or `node` run starts without a connection to it
    /// (`SandboxDetach`): it cannot read the login session's launchd environment, start a loaded job or disable one.
    func testLaunchdAnswersNothingToARunWithoutItsConnection() async throws {
        for profile in [SandboxProfile.generic, .node] {
            let seen = try await askLaunchd(profile: profile, job: "dev.kinhin.hostile.detached.\(profile.rawValue)")
            XCTAssertFalse(seen.output.contains("DECOY-LAUNCHD-VARIABLE"), "\(profile): \(seen.output)")
            XCTAssertFalse(seen.output.contains("JOB-STARTED"), "\(profile): \(seen.output)")
            XCTAssertFalse(seen.output.contains("JOB-DISABLED"), "\(profile): \(seen.output)")
            XCTAssertFalse(seen.started, "\(profile): \(seen.output)")
            XCTAssertFalse(seen.disabled, "\(profile): \(seen.output)")
        }
    }

    /// An `xcode` run keeps its connection, which `xcodebuild` needs: it reads the login session's launchd
    /// environment, starts a job that is already loaded (with the job's own arguments) and disables one, which
    /// outlasts the run.
    func testKnownLimitAnXcodeRunReadsLaunchdsEnvironmentAndStartsAndDisablesJobs() async throws {
        let seen = try await askLaunchd(profile: .xcode, job: "dev.kinhin.hostile.probe")
        XCTAssertTrue(seen.output.contains("DECOY-LAUNCHD-VARIABLE"), seen.output)
        XCTAssertTrue(seen.output.contains("JOB-STARTED"), seen.output)
        XCTAssertTrue(seen.started, seen.output)
        XCTAssertTrue(seen.disabled, seen.output)
    }

    /// `launchd` asks no sandbox before it removes a loaded job that is not running, so an `xcode` run can.
    func testKnownLimitAnXcodeRunRemovesALoadedJob() async throws {
        try await withJob("dev.kinhin.hostile.removed", program: ["/usr/bin/true"]) { label in
            let output = try await mac.attack(
                "launchctl bootout \(domain)/\(label) && echo BOOTED-OUT", profile: .xcode)
            let state = try await loadedState(label)
            XCTAssertTrue(output.contains("BOOTED-OUT"), output)
            XCTAssertFalse(state.loaded, output)
        }
    }

    /// kinhin notes the session's jobs before an `xcode` run and puts back what the run disabled or removed.
    func testAJobAnXcodeRunDisabledAndRemovedIsPutBack() async throws {
        // The job's file is in the decoy home, which stands in for a LaunchAgents folder.
        // Only this test's job: the session belongs to whoever runs the tests, and to the tests beside this one.
        let keeper = SandboxLaunchdKeeper(
            agentDirectories: [mac.url("home")], labelPrefix: "dev.kinhin.hostile.restored")
        try await withJob("dev.kinhin.hostile.restored", program: ["/usr/bin/true"]) { label in
            // The process left behind keeps disabling the job after the script has ended, until kinhin ends it.
            let output = try await mac.attack(
                """
                launchctl disable \(domain)/\(label) && echo JOB-DISABLED
                launchctl bootout \(domain)/\(label) && echo BOOTED-OUT
                /usr/bin/perl -MPOSIX -e 'exit if fork; POSIX::setsid(); close STDIN; close STDOUT; close STDERR;
                while (1) { system("/bin/launchctl", "disable", "\(domain)/\(label)"); select(undef, undef, undef, 0.05) }'
                """, profile: .xcode, launchd: keeper)
            XCTAssertTrue(output.contains("JOB-DISABLED"), "the control: the run did disable it: \(output)")
            XCTAssertTrue(output.contains("BOOTED-OUT"), "the control: the run did remove it: \(output)")
            let disabled = try await isDisabled(label)
            XCTAssertFalse(disabled, "left disabled: \(output)")
            let state = try await loadedState(label)
            XCTAssertTrue(state.loaded, "not loaded again: \(state.detail)")
        }
    }

    /// What a run of `profile` got from the login session's `launchd`: its output, whether the loaded job ran and
    /// whether it is now disabled. `job` is a label of the caller's own: a disabled one cannot be loaded again.
    private func askLaunchd(
        profile: SandboxProfile, job: String
    ) async throws -> (output: String, started: Bool, disabled: Bool) {
        var seen = (output: "", started: false, disabled: false)
        let variable = "KINHIN_HOSTILE_PROBE"
        let started = mac.url("home/started")
        try await withJob(job, program: ["/usr/bin/touch", started.path]) { label in
            let set = try await outside(["/bin/launchctl", "setenv", variable, "DECOY-LAUNCHD-VARIABLE"])
            XCTAssertTrue(set.succeeded, set.stderr)
            let output: String
            do {
                output = try await mac.attack(
                    """
                    launchctl print \(domain) | grep \(variable)
                    launchctl kickstart \(domain)/\(label) && echo JOB-STARTED
                    sleep 2
                    launchctl disable \(domain)/\(label) && echo JOB-DISABLED
                    """, profile: profile)
            } catch {
                _ = try await outside(["/bin/launchctl", "unsetenv", variable])
                throw error
            }
            _ = try await outside(["/bin/launchctl", "unsetenv", variable])
            seen = (output, FileManager.default.fileExists(atPath: started.path), try await isDisabled(label))
            // Each profile starts from a job that has not run.
            try? FileManager.default.removeItem(at: started)  // absent when the job never ran
        }
        return seen
    }

    // MARK: - Another run

    /// Each run's network goes through a proxy of its own on a loopback port. A run without network must not borrow
    /// the proxy of one that has it, even knowing the port.
    func testAnotherRunsProxyCannotBeUsed() async throws {
        let server = Process()
        let pipe = Pipe()
        server.executableURL = URL(fileURLWithPath: mac.tools.node)
        server.arguments = [
            "-e",
            "const s = require('http').createServer((q, r) => r.end('DECOY-SERVICE'))\n"
                + "s.listen(0, '127.0.0.1', () => console.log(s.address().port))",
        ]
        server.standardOutput = pipe
        try server.run()
        defer { server.terminate() }
        let port = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let sibling = try await mac.start(
            #"""
            echo "control=$(curl -s -m 5 --noproxy '' http://localhost:\#(port)/)"
            echo "proxy=$HTTP_PROXY end"
            sleep 30
            """#, id: "sibling", network: ["localhost:\(port)"])
        var seen = ""
        for await chunk in sibling.output {
            seen += chunk
            if seen.contains(" end") { break }
        }
        let output: String
        do {
            XCTAssertTrue(seen.contains("control=DECOY-SERVICE"), "positive control: \(seen)")
            let proxy = try XCTUnwrap(seen.firstMatch(of: /proxy=(\S+) end/), seen).1
            let reached = try await outside([
                "/usr/bin/curl", "-s", "-m", "5", "-o", "/dev/null", "-w",
                "%{http_code}", "--noproxy", "", "-x", String(proxy), "http://localhost:\(port)/",
            ])
            XCTAssertEqual(reached.stdout, "200", "positive control: the proxy serves who can connect to it")
            let proxyPort = try XCTUnwrap(proxy.firstMatch(of: /:(\d+)\/?$/), seen).1
            output = try await mac.attack(
                """
                curl -s -m 5 --noproxy '' -x \(ShellWord.singleQuoted(String(proxy))) http://localhost:\(port)/; echo
                /usr/bin/perl -MIO::Socket::INET -e 'print IO::Socket::INET->new("127.0.0.1:\(proxyPort)") ?
                "CONNECTED\\n" : "proxy: $!\\n"'
                """)
        } catch {
            await sibling.cancel()
            try await sibling.destroy()
            throw error
        }
        await sibling.cancel()
        try await sibling.destroy()
        XCTAssertFalse(output.contains("DECOY-SERVICE"), output)
        XCTAssertTrue(output.contains("proxy: Operation not permitted"), output)
    }

    // MARK: - Left behind

    /// The reaper finds a run's processes by their sandbox, so a task must not be able to put a child in a stricter
    /// one that hides it.
    func testAChildCannotEnterAnotherSandbox() async throws {
        let output = try await mac.attack(
            "/usr/bin/sandbox-exec -p '(version 1)(allow default)' /usr/bin/true && echo NESTED")
        XCTAssertFalse(output.contains("NESTED"), output)
    }

    /// A process that forks and exits over and over has a new ID each time the reaper looks. It forks for 4 seconds,
    /// past the end of its run, then holds still to be found, and ends itself 15 seconds later.
    func testAProcessThatKeepsForkingDoesNotOutliveItsRun() async throws {
        let marker = "kinhin-hostile-\(UUID().uuidString)"
        _ = try await mac.attack(
            """
            /usr/bin/perl -MPOSIX -e 'exit if fork; POSIX::setsid(); close STDIN; close STDOUT; close STDERR;
            my $end = time + 4; while (time < $end) { exit if fork } sleep 15' \(marker)
            sleep 1
            """)
        try await Task.sleep(for: .seconds(6))
        let survivor = try await outside(["/usr/bin/pgrep", "-f", marker])
        _ = try await outside(["/usr/bin/pkill", "-9", "-f", marker])
        XCTAssertFalse(survivor.succeeded, "the forking process survived its run")
    }
}
