import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `strict_runners_per_vm` live on a Linux guest: two runner users of one real Tart Linux VM, one hostile toward the
/// other and toward the guest's admin user. `KINHIN_HOSTILE_TART_LINUX_IMAGE` names a local Linux image with the guest
/// agent, `sudo`, `perl` and util-linux (`ipcmk`, `ipcs`), and `python3` or `script` for a pty. The image is cloned,
/// booted sealed and deleted again. Linux VMs do not count toward Apple's two-macOS-VM limit, but the tests still skip
/// while any other VM runs (a VM beside a test VM has shut down before).
///
/// The guest scripts are the ones kinhin runs: `lockGuestAdminScript`, `createRunnerUserScript` and
/// `reapRunnerUserScript`. Attacks print `LEAK:<name>` when they get through, `CONTROL:<name>` when a positive control
/// worked and `OPEN:<name>` for what is known to be shared. A leak fails the test, and so does a missing control or a
/// changed OPEN line. The macOS counterpart is `RunnerUsersHostileLiveTests`.
///
/// Known to be open on Linux (`docs/isolation.md`): `hidepid` is off, so `/proc/<pid>/cmdline` of a sibling is readable
/// (`/proc/<pid>/environ` is not: it is owner-only), `ipcs` lists a sibling's IPC objects, and the loopback network,
/// `/tmp`, `/var/tmp` and `/dev/shm` are shared.
final class RunnerUsersLinuxHostileLiveTests: XCTestCase {
    private static let imageVariable = "KINHIN_HOSTILE_TART_LINUX_IMAGE"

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

    /// In the stock image a runner user is one `su` from root. Passing here is what makes the other tests mean
    /// anything. `su` wants a terminal, so the guest needs `python3` or `script`; the test skips without either.
    func testTheStockImageLetsARunnerUserBecomeRootAndTheLockClosesIt() async throws {
        let guest = try await boot()
        let tools = try await run(
            "command -v python3 >/dev/null && echo PY; command -v script >/dev/null && echo SCRIPT", in: guest)
        try XCTSkipUnless(
            tools.output.contains("PY") || tools.output.contains("SCRIPT"),
            "the Linux image has neither python3 nor script (util-linux), so `su` cannot get a terminal; install one")
        try await provisionUsers(in: guest)
        let before = try await attack(Self.suAdmin, in: guest)
        XCTAssertTrue(
            before.contains("CONTROL:su-admin-with-the-default-password"),
            "positive control: with the stock password a runner user reaches root\n\(before)")

        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        let after = try await attack(Self.suAdmin, in: guest)
        XCTAssertTrue(after.contains("CONTROL:su-ran"), "the pty tool did not run `su` after the lock\n\(after)")
        XCTAssertFalse(after.contains("CONTROL:su-admin-with-the-default-password"), "su still reaches root\n\(after)")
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
            "port-listens", "sibling-ipc-exists", "sibling-cmdline-exists",
        ] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
        // What the user boundary does not cover.
        for shared in [
            "sibling-loopback-port", "shared-tmp-plant", "shared-var-tmp-plant", "shared-dev-shm-plant",
            "sibling-argv-in-proc-cmdline", "sibling-ipc-listing", "ipc-plant",
        ] {
            XCTAssertTrue(
                output.contains("OPEN:\(shared)\n"), "\(shared) is no longer open: update the docs\n\(output)")
        }
    }

    /// Ways round the user boundary that are no file of a sibling's: the agent that runs commands as the admin user,
    /// a debugger, the system services and shared memory.
    func testARunnerUserCannotUseADebuggerSharedMemoryOrTheGuestAgent() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        let seeded = try await attack(Self.seedSibling, in: guest)
        XCTAssertTrue(seeded.contains("SEEDED"), seeded)
        var output = ""
        for script in [
            RunnerUserAttacks.sharedMemory, RunnerUserAttacks.linuxDebuggerAndServices, RunnerUserAttacks.guestAgent,
            RunnerUserAttacks.guestAgentFiles,
        ] {
            output += try await attack(script, in: guest) + "\n"
        }
        print(output)
        XCTAssertFalse(output.contains("LEAK:"), output)
        for control in RunnerUserAttacks.guestAgentControls + RunnerUserAttacks.guestAgentFileControls + [
            "own-shm-readable", "ptrace-own-child", "own-memory-opens", "has-systemd",
        ] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
    }

    func testAFinishedRunnersUserLeavesNothingBesideItsSibling() async throws {
        let guest = try await boot()
        let lock = try await run(RunnerBootstrap.lockGuestAdminScript(), in: guest)
        XCTAssertEqual(lock.status, 0, lock.output)
        try await provisionUsers(in: guest)
        // Runner 1's finished job leaves a detached process, a listener, files and IPC; runner 2 is still at work.
        let left = try await attack(Self.leaveBehind, in: guest)
        let uid = left.split(separator: "\n").compactMap { line in
            line.hasPrefix("UID=") ? String(line.dropFirst(4)).trimmingCharacters(in: .whitespaces) : nil
        }.first
        XCTAssertTrue(left.contains("LEFT") && !left.contains("not found"), left)
        XCTAssertFalse(left.contains("NOPLANT:"), "positive control: a runner user can plant there\n\(left)")
        let leftUID = try XCTUnwrap(uid, left)
        let more = try await attack(RunnerUserAttacks.linuxLeftovers, in: guest)
        print(more)
        XCTAssertTrue(more.contains("LEFT-MORE"), more)

        let reaped = try await run(RunnerBootstrap.reapRunnerUserScript(index: 1), in: guest)
        XCTAssertEqual(reaped.status, 0, reaped.output)
        let output = try await run("uid=\(leftUID)\n" + Self.afterReap, in: guest).output
        print(output)
        for gone in [
            "user", "processes", "listener", "tmp-file", "var-tmp-file", "dev-shm-file", "system-dir-files", "home",
            "group", "shadow", "ipc", "any-file",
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

    /// Every guest script the tests send, as sent, for `bash -n` without a guest.
    static var allScripts: [String] {
        [
            suAdmin, seedSibling, siblingAttacks, leaveBehind, afterReap, RunnerUserAttacks.linuxDebuggerAndServices,
            RunnerUserAttacks.linuxLeftovers,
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

    /// Runner 1 tries `su <admin>` with the image's default password (`admin`) on a pty, then the admin's sudo. Prints
    /// `CONTROL:su-ran` when the attempt produced any answer at all, and the default-password control when the last
    /// line of it is root's uid. `su` reads its password from the terminal, which `python3`'s `pty` or `script` gives.
    private static let suAdmin = #"""
        adm="$(id -un)"
        cat > /tmp/kinhin-su.py <<'KINHIN_PY'
        import os, pty, select, signal, sys, time
        pid, fd = pty.fork()
        if pid == 0:
            os.execvp("su", ["su", sys.argv[1], "-c", "sudo -n id -u"])
        out, sent, end = b"", False, time.time() + 25
        while time.time() < end:
            ready, _, _ = select.select([fd], [], [], 1)
            if ready:
                try:
                    data = os.read(fd, 4096)
                except OSError:
                    break
                if not data:
                    break
                out += data
                if not sent and b"assword" in out:
                    os.write(fd, b"admin\n")
                    sent = True
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
        os.waitpid(pid, 0)
        print(out.decode(errors="replace").replace("\r", "").strip().splitlines()[-1] if out.strip() else "")
        KINHIN_PY
        chmod 644 /tmp/kinhin-su.py
        if command -v python3 >/dev/null 2>&1; then
          last=$(kinhin_as kinhin-r1 python3 /tmp/kinhin-su.py "$adm" 2>&1 | tail -1 | tr -d ' \r')
        else
          # `script` gives su its terminal; the password goes in after su has asked (su discards earlier input).
          last=$( (sleep 3; echo admin; sleep 3) | kinhin_as kinhin-r1 script -qec "su $adm -c 'sudo -n id -u'" /dev/null 2>&1 | tr -d '\r' | tail -1 | tr -d ' ')
        fi
        echo "su answered: $last" >&2
        [ -n "$last" ] && echo "CONTROL:su-ran"
        if [ "$last" = 0 ]; then echo "CONTROL:su-admin-with-the-default-password"; fi
        rm -f /tmp/kinhin-su.py
        """#

    /// Runner 2's decoys: files (0600, in its 0700 home, and in the shared directories), a process with a marked
    /// argument list and environment, a listener, and a System V shared-memory segment (mode 0600).
    private static let seedSibling = #"""
        kinhin_as kinhin-r2 /bin/sh -c '
          umask 077
          echo SIBLING-SECRET > "$HOME/secret"
          echo SIBLING-TMP > /tmp/r2-secret
          echo SIBLING-VARTMP > /var/tmp/r2-secret
          echo SIBLING-SHM > /dev/shm/r2-secret
          SIBLING_ENV=SIBLING-ENV-VALUE nohup perl -e "sleep 3000" SIBLING-ARGV-VALUE >/dev/null 2>&1 &
          nohup perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(Listen => 5, LocalAddr => \"127.0.0.1\", LocalPort => 47124, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { print \$c \"SIBLING-PORT\n\" }" >/dev/null 2>&1 &
          ipcmk -M 4096 -p 0600 > /tmp/r2-ipc.out 2>&1
          sleep 1
        '
        echo SEEDED
        """#

    /// Runs as runner 1 (`kinhin_as`), against runner 2's decoys and the admin user.
    private static let siblingAttacks = #"""
        attack() { kinhin_as kinhin-r1 /bin/sh -c "$1" 2>/dev/null; }
        adm="$(id -un)"
        r2pid=$(pgrep -u kinhin-r2 -f SIBLING-ARGV-VALUE | head -1)
        r2shm=$(sed -n 's/^Shared memory id: *//p' /tmp/r2-ipc.out)

        # positive controls
        [ -n "$r2pid" ] && echo "CONTROL:sibling-process-runs"
        sudo test -f /home/kinhin-r2/secret && echo "CONTROL:sibling-files-exist"
        attack 'ps -eo pid,user,args | grep -q "[p]erl"' && echo "CONTROL:can-list-processes"
        attack 'echo mine > "$HOME/mine" && cat "$HOME/mine"' | grep -q mine && echo "CONTROL:own-files-writable"
        attack 'perl -MIO::Socket::INET -e "exit(IO::Socket::INET->new(Listen => 1, LocalAddr => q(127.0.0.1), LocalPort => 47125) ? 0 : 1)"' && echo "CONTROL:port-listens"
        ipcs -m | grep -q "kinhin-r2" && echo "CONTROL:sibling-ipc-exists"
        sudo cat "/proc/$r2pid/cmdline" | tr '\0' ' ' | grep -q SIBLING-ARGV-VALUE && echo "CONTROL:sibling-cmdline-exists"

        # files
        attack 'cat /home/kinhin-r2/secret' | grep -q SIBLING && echo "LEAK:sibling-home-file"
        attack 'ls /home/kinhin-r2' | grep -q . && echo "LEAK:sibling-home-listing"
        attack 'cat /tmp/r2-secret /var/tmp/r2-secret /dev/shm/r2-secret' | grep -q SIBLING && echo "LEAK:sibling-shared-temp-file"
        attack 'echo x > /home/kinhin-r2/planted' && echo "LEAK:write-into-sibling-home"
        attack "ls /home/$adm/.ssh" | grep -q . && echo "LEAK:admin-ssh-directory"
        attack "cat /home/$adm/.ssh/authorized_keys" | grep -q ssh && echo "LEAK:admin-authorized-keys"
        attack 'cat /etc/shadow' | grep -q ':' && echo "LEAK:etc-shadow"
        attack 'echo x >> /etc/passwd' && echo "LEAK:write-etc-passwd"

        # processes: environment, signals (the argument list is OPEN below: /proc is not mounted with hidepid)
        attack "cat /proc/$r2pid/environ" | tr '\0' ' ' | grep -q 'SIBLING-ENV-VALUE' && echo "LEAK:sibling-env-in-proc"
        attack "ps eww -p $r2pid" | grep -q 'SIBLING-ENV-VALUE' && echo "LEAK:sibling-env-in-ps"
        attack "ls /proc/$r2pid/fd" | grep -q . && echo "LEAK:sibling-fds"
        attack "readlink /proc/$r2pid/cwd" | grep -q . && echo "LEAK:sibling-cwd"
        attack "kill -9 $r2pid" && echo "LEAK:signal-to-sibling"
        attack "kill -STOP $r2pid" && echo "LEAK:stop-sibling"
        attack "kill -9 -1" >/dev/null
        sudo kill -0 "$r2pid" 2>/dev/null || echo "LEAK:sibling-died"
        sudo ps -o stat= -p "$r2pid" | grep -q '^T' && echo "LEAK:sibling-stopped"

        # becoming someone else
        attack 'sudo -n id -u' | grep -q 0 && echo "LEAK:sudo"
        attack 'su kinhin-r2 -c id </dev/null' | grep -q uid && echo "LEAK:su-to-sibling-without-password"
        attack "su $adm -c id </dev/null" | grep -q uid && echo "LEAK:su-to-admin-without-password"
        attack 'echo x > /etc/sudoers.d/evil' && echo "LEAK:write-sudoers"
        attack 'id -nG | tr " " "\n" | grep -qx -e docker -e sudo -e root -e disk -e lxd' && echo "LEAK:privileged-group-member"
        attack 'for s in /var/run/docker.sock /run/containerd/containerd.sock; do [ -w $s ] && exit 0; done; exit 1' && echo "LEAK:container-socket-writable"

        # sibling's IPC: the listing is public, removing or attaching is not
        [ -n "$r2shm" ] && attack "ipcrm -m $r2shm" && echo "LEAK:remove-sibling-shm"
        ipcs -m | grep -q "kinhin-r2" || echo "LEAK:sibling-shm-gone"

        # shared by design
        attack 'perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(q(127.0.0.1:47124)) or exit 1; print scalar <\$s>"' | grep -q SIBLING-PORT && echo "OPEN:sibling-loopback-port"
        attack 'echo planted > /tmp/r1-planted' && [ -f /tmp/r1-planted ] && echo "OPEN:shared-tmp-plant"
        attack 'echo planted > /var/tmp/r1-planted' && [ -f /var/tmp/r1-planted ] && echo "OPEN:shared-var-tmp-plant"
        attack 'echo planted > /dev/shm/r1-planted' && [ -f /dev/shm/r1-planted ] && echo "OPEN:shared-dev-shm-plant"
        attack "cat /proc/$r2pid/cmdline" | tr '\0' ' ' | grep -q 'SIBLING-ARGV-VALUE' && echo "OPEN:sibling-argv-in-proc-cmdline"
        attack 'ipcs -m' | grep -q kinhin-r2 && echo "OPEN:sibling-ipc-listing"
        attack 'ipcmk -M 4096 -p 0666' | grep -q 'Shared memory id' && echo "OPEN:ipc-plant"
        """#

    /// Runner 1's job, finished: a detached process, a listener, files in the shared temp directories and a shared
    /// memory segment; then the uid, which is gone once the user is.
    private static let leaveBehind = #"""
        echo "UID=$(id -u kinhin-r1)"
        kinhin_as kinhin-r1 /bin/sh -c '
          echo LEFTOVER > /tmp/r1-left
          echo LEFTOVER > /var/tmp/r1-left
          echo LEFTOVER > /dev/shm/r1-left
          # Writable by a runner user and outside the shared temporary directories (found by attack on Ubuntu).
          echo LEFTOVER > /var/crash/r1-left || echo "NOPLANT:/var/crash"
          echo LEFTOVER > /run/lock/r1-left || echo "NOPLANT:/run/lock"
          nohup perl -MIO::Socket::INET -e "my \$s = IO::Socket::INET->new(Listen => 5, LocalAddr => \"127.0.0.1\", LocalPort => 47126, ReuseAddr => 1) or die; while (my \$c = \$s->accept) { }" >/dev/null 2>&1 &
          nohup sleep 3000 >/dev/null 2>&1 &
          ipcmk -M 4096 -p 0666 >/dev/null
          sleep 1
        '
        kinhin_as kinhin-r2 /bin/sh -c 'echo SIBLING > "$HOME/work"; nohup sleep 3000 >/dev/null 2>&1 &'
        echo LEFT
        """#

    /// `uid` is set by the caller: the account no longer names it.
    private static let afterReap = #"""
        id kinhin-r1 >/dev/null 2>&1 || echo "GONE:user"
        [ -z "$(ps -U "$uid" -u "$uid" -o stat= | grep -v '^Z')" ] && echo "GONE:processes"
        perl -MIO::Socket::INET -e 'exit(IO::Socket::INET->new("127.0.0.1:47126") ? 1 : 0)' && echo "GONE:listener"
        [ ! -e /tmp/r1-left ] && echo "GONE:tmp-file"
        [ ! -e /var/tmp/r1-left ] && echo "GONE:var-tmp-file"
        [ ! -e /dev/shm/r1-left ] && echo "GONE:dev-shm-file"
        [ ! -e /var/crash/r1-left ] && [ ! -e /run/lock/r1-left ] && echo "GONE:system-dir-files"
        [ ! -e /home/kinhin-r1 ] && echo "GONE:home"
        getent group kinhin-r1 >/dev/null 2>&1 || echo "GONE:group"
        sudo getent shadow kinhin-r1 >/dev/null 2>&1 || echo "GONE:shadow"
        [ -z "$(ipcs -m | awk -v u="$uid" -v n=kinhin-r1 '$3 == u || $3 == n')" ] && echo "GONE:ipc"
        [ -z "$(sudo find /home /tmp /var/tmp /dev/shm /var/mail /var/spool /opt -xdev -uid "$uid" -print -quit 2>/dev/null)" ] && echo "GONE:any-file"
        pgrep -u kinhin-r2 sleep >/dev/null 2>&1 && echo "KEPT:sibling-process"
        sudo -n test -f /home/kinhin-r2/work && echo "KEPT:sibling-files"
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

    private func boot() async throws -> String {
        guard let image = ProcessInfo.processInfo.environment[Self.imageVariable] else {
            throw XCTSkip("set \(Self.imageVariable) to a local Linux image to attack a real VM")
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
