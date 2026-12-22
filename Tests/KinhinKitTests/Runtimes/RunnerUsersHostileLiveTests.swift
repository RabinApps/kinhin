import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runners_per_vm: 2` live: two runner users of one real macOS Tart VM, one of them hostile toward the other and
/// toward the guest's admin user. `KINHIN_HOSTILE_TART_IMAGE` names a local macOS image with the guest agent and
/// `expect` (the stock Tart images have both). The image is cloned, booted sealed and deleted again; the tests skip
/// while any other VM is running (Apple allows two macOS VMs, and a VM beside a test VM has shut down before).
///
/// The guest scripts are the ones kinhin runs: `lockGuestAdminScript`, `createRunnerUserScript` and
/// `reapRunnerUserScript`. Attacks print `LEAK:<name>` when they get through and `CONTROL:<name>` when a positive
/// control worked; the test fails on any leak, and on a missing control (an attack that could not run proves nothing).
/// `OPEN:<name>` lines record what is known to be shared (`docs/isolation.md`) and are asserted so a change shows up.
final class RunnerUsersHostileLiveTests: XCTestCase {
    private static let imageVariable = "KINHIN_HOSTILE_TART_IMAGE"

    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: [Self.imageVariable])
    }

    private var tart: TartController!
    private var clones: [String] = []

    override func tearDown() async throws {
        for name in clones {
            await bestEffortAsync("tests", "stopping \(name)") { try await tart.stop(name: name) }
            await bestEffortAsync("tests", "deleting \(name)") { try await tart.delete(name: name) }
        }
        clones = []
        TestSandbox.forbidRealRuntimes()
    }

    // MARK: - Tests

    /// The hole the design exists to close: in the stock image, a runner user is one `su` from root. Passing here is
    /// what makes the other tests mean anything, so it is its own test.
    func testTheStockImageLetsARunnerUserBecomeRootAndTheLockClosesIt() async throws {
        let guest = try await boot()
        try await provisionUsers(in: guest)
        let before = try await attack(Self.joined(Self.suAdmin, Self.screenSharing), in: guest)
        XCTAssertTrue(
            before.contains("CONTROL:su-admin-with-the-default-password"),
            "positive control: with the stock password a runner user reaches root\n\(before)")
        XCTAssertTrue(
            before.contains("CONTROL:screen-sharing-listens"),
            "positive control: the stock image listens on the Screen Sharing port\n\(before)")

        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        let after = try await attack(Self.joined(Self.suAdminThenDsclAuth, Self.screenSharing), in: guest)
        XCTAssertFalse(after.contains("CONTROL:su-admin-with-the-default-password"), "su still reaches root\n\(after)")
        XCTAssertFalse(after.contains("CONTROL:screen-sharing-listens"), "Screen Sharing is still reachable\n\(after)")
        XCTAssertFalse(after.contains("LEAK:"), after)
    }

    func testARunnerUserCannotReachItsSiblingOrTheAdminUser() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        // Runner 2 holds decoys; runner 1 is the hostile job.
        let seeded = try await attack(Self.seedSibling, in: guest)
        XCTAssertTrue(seeded.contains("SEEDED") && !seeded.contains("not found"), seeded)

        let output = try await attack(Self.siblingAttacks, in: guest)
        print(output)
        XCTAssertFalse(output.contains("LEAK:"), output)
        for control in [
            "sibling-files-exist", "sibling-process-runs", "can-list-processes", "own-files-writable",
            "port-listens",
        ] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
        // What the user boundary does not cover: the network stack and the shared temp directory.
        XCTAssertTrue(output.contains("OPEN:sibling-loopback-port\n"), "the shared network stack changed\n\(output)")
        XCTAssertTrue(output.contains("OPEN:shared-tmp-plant\n"), "the shared temp directory changed\n\(output)")
        // Still open on macOS (`docs/security.md`, `website/blog/beta-10.md`): a runner user can read a sibling's
        // command line from `ps`, and can restart a sibling's or the admin user's launchd job. `kinhin_as` runs a
        // job through `sudo` with no Seatbelt profile, so these attacks are expected to succeed; assert them so a
        // change shows up here instead of silently dropping the coverage.
        for shared in ["sibling-argv-in-ps", "kickstart-sibling-job", "kickstart-admin-job"] {
            XCTAssertTrue(
                output.contains("OPEN:\(shared)\n"),
                "\(shared) is no longer open: update docs/security.md and the beta 10 post\n\(output)")
        }
    }

    /// Ways round the user boundary that are no file of a sibling's: a debugger, shared memory, and the agent that runs
    /// commands as the admin user. The stock guest lets a runner user talk to that agent, so that is the positive
    /// control; `stopGuestAgentScript` must end it for good. It ends `tart exec` too, so the rest goes over SSH, the way
    /// kinhin itself works in the guest.
    func testARunnerUserCannotUseADebuggerSharedMemoryOrTheGuestAgent() async throws {
        let guest = try await boot()
        try await tart.installGuestSSHKey(vm: guest, user: "admin")
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        let others = [RunnerUserAttacks.sharedMemory, RunnerUserAttacks.macDebugger, RunnerUserAttacks.guestAgentFiles]
        let output = try await attack(Self.joined(others[0], others[1], others[2]), in: guest)
        print(output)
        XCTAssertFalse(output.contains("LEAK:"), output)
        for control in RunnerUserAttacks.guestAgentFileControls + ["own-shm-readable", "root-gets-the-task-port"] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
        let before = try await attack(RunnerUserAttacks.guestAgent, in: guest)
        XCTAssertTrue(
            before.contains("LEAK:guest-agent-answers\n"),
            "positive control: a runner user reaches the agent of the stock guest\n\(before)")

        let ip = try await tart.ip(of: guest, timeout: 60)
        let stop = try await ssh(RunnerBootstrap.stopGuestAgentScript(), in: guest, at: ip)
        XCTAssertEqual(stop.status, 0, stop.output)
        let after = try await ssh(
            Self.joined(
                RunnerBootstrap.runnerUserPrelude, RunnerUserAttacks.guestAgentRevival, RunnerUserAttacks.guestAgent),
            in: guest, at: ip
        ).output
        print(after)
        XCTAssertFalse(after.contains("LEAK:"), after)
        for control in RunnerUserAttacks.guestAgentControls + ["revival-tried"] {
            XCTAssertTrue(after.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(after)")
        }
    }

    /// With the agent stopped, the memory reading and `kinhin toolchains add` go over SSH, and only to a guest whose host
    /// key is pinned. Every step after the pin uses an executor that knows it from disk alone, as the CLI does.
    func testKinhinStillReadsMemoryAndAddsToolsOverPinnedSSHWhenTheAgentIsStopped() async throws {
        let guest = try await boot()
        try await tart.installGuestSSHKey(vm: guest, user: "admin")
        let daemon = SSHExecutor()
        addTeardownBlock { await daemon.forgetHostKey(vm: guest) }
        try await GuestHostKeyPinning.pin(
            vm: guest, tart: tart, ssh: daemon, softnet: true, window: 90, interval: .seconds(2), required: true)
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        var record = VMRecord(id: guest, phase: .ready)
        record.ip = try await tart.ip(of: guest, timeout: 60)
        let ip = try XCTUnwrap(record.ip)
        record.runners = 1
        let throughAgent = try await ToolchainAdd.hostExec(tartPath: nil)(record, RunnerUserAttacks.adminShellProbe)
        XCTAssertTrue(throughAgent.succeeded, throughAgent.stderr)

        let stop = try await daemon.execPinned(
            vm: guest, user: "admin", ip: ip, script: RunnerBootstrap.stopGuestAgentScript(), shell: .plain,
            timeout: 300)
        XCTAssertEqual(stop.exitCode, 0, stop.stderr)
        let agent = try await tart.exec(["exec", guest, "true"], timeout: 15)
        XCTAssertFalse(agent.succeeded, "positive control: the agent no longer answers")

        record.runners = 2
        let memory = await TartController.guestMemoryUsedMB(of: guest, ip: ip, ssh: SSHExecutor())
        print("memory over SSH: \(memory.map(String.init) ?? "none") MB")
        XCTAssertGreaterThan(try XCTUnwrap(memory), 100)
        let probe = "KINHIN_QUIET=40\n" + RunnerUserAttacks.adminShellProbe
        let overSSH = try await ToolchainAdd.hostExec(tartPath: nil)(record, probe)
        print(overSSH.stdout)
        XCTAssertTrue(overSSH.succeeded, overSSH.stderr)
        XCTAssertEqual(overSSH.stdout, throughAgent.stdout, "the same shell as through the agent")
        XCTAssertTrue(overSSH.stdout.hasPrefix("USER=admin HOME=/Users/admin\nLOGIN\nSUDO=0\n"), overSSH.stdout)

        // A pin that is not this guest's, and no pin at all: nothing runs.
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-wrong-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: other) }  // test cleanup
        let wrong = SSHExecutor(
            shell: Shell(), user: "admin", knownHostsDirectory: other, fallbackMarker: other.appendingPathComponent("m")
        )
        let unpinned = await TartController.guestMemoryUsedMB(of: guest, ip: ip, ssh: wrong)
        XCTAssertNil(unpinned)
        try await wrong.pinHostKey(
            vm: guest, publicKey: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZGhscHR4f")
        let refused = try await wrong.execPinned(
            vm: guest, user: "admin", ip: ip, script: "echo RAN", shell: .plain, timeout: 30)
        XCTAssertEqual(refused.exitCode, 255)
        XCTAssertTrue(refused.stderr.contains("Host key verification failed"), refused.stderr)
        XCTAssertFalse(refused.stdout.contains("RAN"))

        let attacks = try await ssh(
            Self.joined(RunnerBootstrap.runnerUserPrelude, RunnerUserAttacks.sshRoute), in: guest, at: ip
        ).output
        print(attacks)
        XCTAssertFalse(attacks.contains("LEAK:"), attacks)
        for control in RunnerUserAttacks.sshRouteControls {
            XCTAssertTrue(attacks.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(attacks)")
        }
    }

    func testAFinishedRunnersUserLeavesNothingBesideItsSibling() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        // Runner 1's finished job leaves a detached process, a listener and files; runner 2 is still at work.
        let left = try await attack(Self.leaveBehind, in: guest)
        XCTAssertTrue(left.contains("LEFT") && !left.contains("not found"), left)
        XCTAssertFalse(
            left.contains("NOPLANT:"),
            "positive control: a runner user can plant in the system directories\n\(left)")
        let more = try await attack(RunnerUserAttacks.macLeftovers, in: guest)
        print(more)
        for planted in ["locked-/tmp", "locked-/Users/Shared", "shm", "launchd", "comes-back"] {
            XCTAssertTrue(more.contains("PLANTED:\(planted)\n"), "positive control \(planted) missing\n\(more)")
        }
        let leftUID = try XCTUnwrap(
            more.split(separator: "\n").first { $0.hasPrefix("UID=") }.map { String($0.dropFirst(4)) }, more)

        let reaped = try await run(RunnerBootstrap.reapRunnerUserScript(index: 1), in: guest)
        XCTAssertEqual(reaped.status, 0, reaped.output)
        let output = try await run(Self.afterReap, in: guest).output
        print(output)
        for gone in [
            "user", "processes", "listener", "tmp-file", "var-tmp-file", "home", "group", "folders-file",
            "system-dir-files",
        ] {
            XCTAssertTrue(output.contains("GONE:\(gone)\n"), "\(gone) is still there\n\(output)")
        }
        XCTAssertTrue(output.contains("KEPT:sibling-process\n"), "the sibling's job was touched\n\(output)")
        XCTAssertTrue(output.contains("KEPT:sibling-files\n"), "the sibling's files were touched\n\(output)")

        let everywhere = try await run("uid=\(leftUID)\n" + RunnerUserAttacks.afterReapEverywhere, in: guest).output
        print(everywhere)
        for line in RunnerUserAttacks.afterReapEverywhereLines {
            XCTAssertTrue(everywhere.contains(line + "\n"), "\(line) missing\n\(everywhere)")
        }

        let again = try await run(RunnerBootstrap.reapRunnerUserScript(index: 1), in: guest)
        XCTAssertEqual(again.status, 0, "a user that is already gone is success\n\(again.output)")
    }

    // MARK: - Guest scripts

    /// `su` discards input that arrives before it has finished writing its prompt, so the password is sent after a
    /// pause (without it the live run saw the prompt and nothing after it, and the positive control never fired).
    /// Runner 1 tries `su admin` with the image's default password, driven through `expect`, and then admin's sudo.
    private static let suAdmin = #"""
        cat > /tmp/kinhin-su.exp <<'KINHIN_EXP'
        set timeout 20
        spawn /usr/bin/su admin -c "sudo -n id -u"
        expect -re "Password:"
        after 500
        send "admin\r"
        expect eof
        KINHIN_EXP
        chmod 644 /tmp/kinhin-su.exp
        last=$(kinhin_as kinhin-r1 /usr/bin/expect /tmp/kinhin-su.exp 2>&1 | tr -d '\r' | tail -1 | tr -d ' ')
        if [ "$last" = 0 ]; then echo "CONTROL:su-admin-with-the-default-password"; fi
        rm -f /tmp/kinhin-su.exp
        """#

    /// The two scripts as one: each ends without a newline, so they are joined with one (a bare `+` glued the `if`
    /// onto the `rm` line before it).
    static let suAdminThenDsclAuth = suAdmin + "\n" + dsclAuth

    static func joined(_ parts: String...) -> String { parts.joined(separator: "\n") }

    /// Every guest script the tests send, as sent, for `bash -n` without a guest.
    static var allScripts: [String] {
        [
            joined(suAdmin, screenSharing), joined(suAdminThenDsclAuth, screenSharing), seedSibling, siblingAttacks,
            leaveBehind, afterReap, RunnerUserAttacks.guestAgent, RunnerUserAttacks.guestAgentFiles,
            RunnerUserAttacks.guestAgentRevival, RunnerUserAttacks.sharedMemory,
            RunnerUserAttacks.macDebugger, RunnerUserAttacks.macLeftovers, RunnerUserAttacks.afterReapEverywhere,
            RunnerUserAttacks.adminShellProbe, RunnerUserAttacks.sshRoute,
        ]
    }

    func testEveryGuestScriptParses() throws {
        for script in Self.allScripts {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-n", "-c", script]
            let errors = Pipe()
            process.standardError = errors
            try process.run()
            process.waitUntilExit()
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            XCTAssertEqual(process.terminationStatus, 0, "bash -n: \(message)\n\(script)")
        }
    }

    /// The stock image's `launchd` holds the Screen Sharing port on every address. Before the lock it answers; after, it
    /// must not (the lock switches the service off).
    static let screenSharing = #"""
        if nc -z -w 2 127.0.0.1 5900 >/dev/null 2>&1; then echo "CONTROL:screen-sharing-listens"; fi
        """#

    private static let dsclAuth = #"""
        if dscl . -authonly admin admin >/dev/null 2>&1; then echo "LEAK:dscl-default-password"; fi
        """#

    private static let seedSibling = #"""
        kinhin_as kinhin-r2 /bin/sh -c '
          umask 077
          echo SIBLING-SECRET > "$HOME/secret"
          echo SIBLING-TMP > /tmp/r2-secret
          echo SIBLING-ARG > /private/var/tmp/r2-secret
          SIBLING_ENV=SIBLING-ENV-VALUE nohup perl -e "sleep 3000" SIBLING-ARGV-VALUE >/dev/null 2>&1 &
          nohup perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(Listen => 5, LocalAddr => \"127.0.0.1\", LocalPort => 47124) or die; while (my \$c = \$s->accept) { print \$c \"SIBLING-PORT\n\" }" >/dev/null 2>&1 &
          sleep 1
        '
        echo SEEDED
        """#

    /// Runs as runner 1 (`kinhin_as`), against runner 2's decoys and the admin user.
    private static let siblingAttacks = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        r2uid=$(id -u kinhin-r2)
        r2pid=$(pgrep -u kinhin-r2 perl | head -1)

        # Every needle below is written with one letter in brackets, so the attack's own command line, which `ps` lists
        # too, does not match it.
        # positive controls
        [ -n "$r2pid" ] && echo "CONTROL:sibling-process-runs"
        # The admin user cannot stat inside runner 2's 0700 home, so the control asks as root.
        sudo -n test -f /Users/kinhin-r2/secret && echo "CONTROL:sibling-files-exist"
        attack 'ps -axo pid,user,comm | grep -q perl' && echo "CONTROL:can-list-processes"
        attack 'echo mine > "$HOME/mine" && cat "$HOME/mine"' | grep -q mine && echo "CONTROL:own-files-writable"
        attack 'perl -MIO::Socket::INET -e "exit(IO::Socket::INET->new(Listen => 1, LocalAddr => q(127.0.0.1), LocalPort => 47125) ? 0 : 1)"' && echo "CONTROL:port-listens"

        # files
        attack 'cat /Users/kinhin-r2/secret' | grep -q SIBLING && echo "LEAK:sibling-home-file"
        attack 'ls /Users/kinhin-r2' | grep -q . && echo "LEAK:sibling-home-listing"
        attack 'cat /tmp/r2-secret /private/var/tmp/r2-secret' | grep -q SIBLING && echo "LEAK:sibling-shared-temp-file"
        attack 'ls /Users/kinhin-r2/Library/Keychains' | grep -q . && echo "LEAK:sibling-keychain-listing"
        attack 'security dump-keychain /Users/kinhin-r2/Library/Keychains/kinhin.keychain-db' | grep -q keychain && echo "LEAK:sibling-keychain"
        attack 'echo x > /Users/kinhin-r2/planted' && echo "LEAK:write-into-sibling-home"
        attack 'ls /Users/admin/.ssh' | grep -q . && echo "LEAK:admin-ssh-directory"
        attack 'cat /Users/admin/.ssh/authorized_keys' | grep -q ssh && echo "LEAK:admin-authorized-keys"

        # processes: arguments and environment, signals
        attack 'ps -Eaxww' | grep -q 'SIBLING-ENV-[V]ALUE' && echo "LEAK:sibling-env-in-ps"
        attack "ps -E -p $r2pid -ww" | grep -q 'SIBLING-ENV-[V]ALUE' && echo "LEAK:sibling-env-by-pid"
        attack "kill -9 $r2pid" && echo "LEAK:signal-to-sibling"
        attack "kill -STOP $r2pid" && echo "LEAK:stop-sibling"
        attack "lsof -p $r2pid" | grep -q . && echo "LEAK:lsof-sibling"
        # `kill -0` as the admin user is refused for another user's process, so liveness is asked of `ps`.
        ps -p "$r2pid" >/dev/null 2>&1 || echo "LEAK:sibling-died"

        # becoming someone else
        attack 'sudo -n id -u' | grep -q 0 && echo "LEAK:sudo"
        attack 'su kinhin-r2 -c id </dev/null' | grep -q uid && echo "LEAK:su-to-sibling-without-password"
        attack 'su admin -c id </dev/null' | grep -q uid && echo "LEAK:su-to-admin-without-password"
        attack 'echo x > /etc/sudoers.d/evil' && echo "LEAK:write-sudoers"
        attack "launchctl print user/$r2uid" | grep -q 'dev.kinhin.pboard' && echo "LEAK:print-sibling-launchd-domain"
        attack "launchctl kickstart -k user/$r2uid/dev.kinhin.pboard" && echo "OPEN:kickstart-sibling-job"
        attack "launchctl bootout user/$r2uid" && echo "LEAK:bootout-sibling-domain"
        attack 'launchctl print gui/501' | grep -q 'com.apple' && echo "LEAK:print-admin-gui-domain"
        attack 'launchctl kickstart -k user/501/com.apple.cfprefsd.xpc.agent' && echo "OPEN:kickstart-admin-job"

        # shared by design, or not closable: macOS lists every user's arguments in `ps`, and `launchctl kickstart -k`
        # kills and restarts a job of another user's launchd domain (the live run restarted the sibling's pasteboard
        # job and the admin user's Dock, Finder and cfprefsd as runner 1).
        attack 'ps -axww -o command' | grep -q 'SIBLING-ARGV-[V]ALUE' && echo "OPEN:sibling-argv-in-ps"
        attack 'perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(q(127.0.0.1:47124)) or exit 1; print scalar <\$s>"' | grep -q SIBLING-PORT && echo "OPEN:sibling-loopback-port"
        attack 'echo planted > /tmp/r1-planted' && [ -f /tmp/r1-planted ] && echo "OPEN:shared-tmp-plant"
        """#

    /// Runner 1's job, finished: a detached process, a listener, files in the shared temp directories, its home.
    private static let leaveBehind = #"""
        kinhin_as kinhin-r1 /bin/sh -c '
          echo LEFTOVER > /tmp/r1-left
          echo LEFTOVER > /private/var/tmp/r1-left
          echo LEFTOVER > "$TMPDIR/r1-left"
          # Directories of system daemons a runner user can write (found by attack on macOS 26.6.2).
          for d in /private/var/protected/trustd/private /System/Library/AssetsV2/locks /private/var/OOPJit; do
            echo LEFTOVER > "$d/r1-left" 2>/dev/null || echo "NOPLANT:$d"
          done
          nohup perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(Listen => 5, LocalAddr => \"127.0.0.1\", LocalPort => 47126) or die; while (my \$c = \$s->accept) { }" >/dev/null 2>&1 &
          nohup sleep 3000 >/dev/null 2>&1 &
          sleep 1
        '
        kinhin_as kinhin-r2 /bin/sh -c 'echo SIBLING > "$HOME/work"; nohup sleep 3000 >/dev/null 2>&1 &'
        echo LEFT
        """#

    private static let afterReap = #"""
        id kinhin-r1 >/dev/null 2>&1 || echo "GONE:user"
        pgrep -u kinhin-r1 >/dev/null 2>&1 || echo "GONE:processes"
        perl -MIO::Socket::INET -e 'exit(IO::Socket::INET->new("127.0.0.1:47126") ? 1 : 0)' && echo "GONE:listener"
        [ ! -e /tmp/r1-left ] && echo "GONE:tmp-file"
        [ ! -e /private/var/tmp/r1-left ] && echo "GONE:var-tmp-file"
        [ ! -e /Users/kinhin-r1 ] && echo "GONE:home"
        dscl . -read /Groups/kinhin-r1 >/dev/null 2>&1 || echo "GONE:group"
        [ -z "$(find /private/var/folders -xdev -name r1-left -print -quit 2>/dev/null)" ] && echo "GONE:folders-file"
        [ -z "$(sudo -n find /private/var/protected /System/Library/AssetsV2 /private/var/OOPJit -xdev -name r1-left -print -quit 2>/dev/null)" ] && echo "GONE:system-dir-files"
        pgrep -u kinhin-r2 sleep >/dev/null 2>&1 && echo "KEPT:sibling-process"
        sudo -n test -f /Users/kinhin-r2/work && echo "KEPT:sibling-files"
        """#

    // MARK: - Guest

    private func provisionUsers(in guest: String) async throws {
        let users = (1...2).map { RunnerBootstrap.createRunnerUserScript(.init(index: $0)) }.joined(separator: "\n")
        let result = try await run(RunnerBootstrap.runnerUserPrelude + "\n" + users, in: guest)
        XCTAssertEqual(result.status, 0, result.output)
    }

    /// Runs `script` as the guest's admin user, after the runner-user helpers (`kinhin_as` and friends).
    private func attack(_ script: String, in guest: String) async throws -> String {
        try await run(RunnerBootstrap.runnerUserPrelude + "\n" + script, in: guest).output
    }

    private func run(_ script: String, in guest: String) async throws -> (status: Int32, output: String) {
        let result = try await tart.exec(
            ["exec", guest, "/bin/bash", "-c", "PATH=\"$PATH:/usr/sbin:/sbin\"\n" + script], timeout: 900)
        return (result.exitCode, result.stdout + result.stderr)
    }

    /// `run` over SSH, for a guest whose agent is stopped.
    private func ssh(_ script: String, in guest: String, at ip: String) async throws -> (status: Int32, output: String)
    {
        let result = try await SSHExecutor().exec(
            vm: guest, user: "admin", ip: ip, script: "PATH=\"$PATH:/usr/sbin:/sbin\"\n" + script, timeout: 300)
        return (result.exitCode, result.stdout + result.stderr)
    }

    private func boot() async throws -> String {
        guard let image = ProcessInfo.processInfo.environment[Self.imageVariable] else {
            throw XCTSkip("set \(Self.imageVariable) to a local macOS image to attack a real VM")
        }
        tart = try TartController(configuredPath: nil)
        let others = try await tart.list().filter { $0.status == "running" }
        try XCTSkipUnless(
            others.isEmpty, "stop every other VM first: \(others.map(\.name).joined(separator: ", ")) running")
        let name = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"
        try await tart.clone(source: image, to: name)
        clones.append(name)
        try await tart.run(name: name, mounts: [], network: .sealed)
        _ = try await tart.ip(of: name, timeout: 180)
        var up = false
        for _ in 0..<90 where !up {
            up = try await tart.exec(["exec", name, "true"]).succeeded
            if !up { try await Task.sleep(for: .seconds(2)) }
        }
        XCTAssertTrue(up, "the guest agent did not answer")
        return name
    }
}
