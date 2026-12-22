import XCTest

@testable import KinhinKit

/// The Linux branches of the two guest scripts of a shared VM (`runners_per_vm`), run for real against stand-ins for the
/// commands that would touch a guest. The stand-ins log their command lines in order, as in `StrictGuestScriptTests`.
/// The live attack on a real Linux guest is `RunnerUsersLinuxHostileLiveTests`.
///
/// The stand-in `sudo` refuses a command given by absolute path, and `kill` and `pkill` are stand-ins: the script's
/// `kill -9 -1` never runs for real here.
final class StrictGuestLinuxScriptTests: XCTestCase {
    private var scratch: URL!
    private var bin: URL { scratch.appendingPathComponent("bin") }
    private var log: URL { scratch.appendingPathComponent("log") }
    private var state: URL { scratch.appendingPathComponent("state") }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kn-sgl-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: log.path, contents: nil)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func stub(_ name: String, _ body: String) throws {
        let url = bin.appendingPathComponent(name)
        try "#!/bin/bash\necho \"\(name) $*\" >> \"\(log.path)\"\n\(body)\n".write(
            to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private func run(_ script: String) throws -> (status: Int32, stderr: String, log: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", script]
        process.environment = ["PATH": bin.path + ":/usr/bin:/bin"]
        let err = Pipe()
        process.standardError = err
        try process.runWithClearSignalMask()
        let stderr = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitForExit()
        let lines = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        return (process.terminationStatus, stderr, lines)
    }

    private func stubSudo() throws {
        try stub(
            "sudo",
            """
            args=("$@")
            i=0
            [ "${args[$i]}" = -n ] && i=$((i + 1))
            if [ "${args[$i]}" = -u ]; then i=$((i + 2)); fi
            case "${args[$i]}" in /*) echo "stand-in sudo: refusing ${args[$i]}" >&2; exit 97 ;; esac
            exec "${args[@]:$i}"
            """)
    }

    /// A Linux guest with user `kinhin-r2` (uid 1002). `kills` is how many kill commands it takes for its processes to
    /// go (nil: never); `zombies` leaves a defunct process behind that no signal removes; `ipcOwner` is the owner
    /// `ipcs -m` shows for one shared-memory segment (id 77).
    private func linuxGuest(
        userExists: Bool = true, kills: Int?, zombies: Bool = false, ipcOwner: String? = nil
    ) throws {
        try stubSudo()
        try stub("uname", "echo Linux")
        try stub("sleep", "true")
        try stub(
            "id",
            """
            [ -f "\(state.path)/deleted" ] && exit 1
            \(userExists ? "" : "exit 1")
            [ "$1" = -u ] && { echo 1002; exit 0; }
            exit 0
            """)
        let alive = kills.map { "[ \"$n\" -ge \($0) ]" } ?? "false"
        // `ps -o stat=` of the user's processes: a running one is `S`, a zombie `Z`.
        try stub(
            "ps",
            """
            n=$(cat "\(state.path)/kills" 2>/dev/null || echo 0)
            \(zombies ? "echo Z" : "")
            \(alive) || echo S
            exit 0
            """)
        try stub("pgrep", "echo 'pgrep must not decide on Linux' >&2; exit 0")
        for killer in ["pkill", "kill"] {
            try stub(
                killer,
                """
                n=$(cat "\(state.path)/kills" 2>/dev/null || echo 0)
                echo $((n + 1)) > "\(state.path)/kills"
                """)
        }
        try stub("crontab", "true")
        try stub("find", "true")
        try stub("rm", "true")
        try stub("groupdel", "true")
        try stub("getent", "exit 1")
        try stub("userdel", "touch \"\(state.path)/deleted\"")
        try stub("ipcrm", "[ \"$1 $2\" = '-m 77' ] && touch \"\(state.path)/ipc-removed\"; exit 0")
        try stub(
            "ipcs",
            """
            [ "$1" = -m ] || exit 0
            [ -f "\(state.path)/ipc-removed" ] && exit 0
            echo '------ Shared Memory Segments --------'
            echo 'key        shmid      owner      perms      bytes      nattch     status'
            \(ipcOwner.map { "echo '0x00000001 77         \($0) 666        4096       0'" } ?? "true")
            """)
    }

    // MARK: - Admin lock

    private func lockGuest(password: String, chpasswd: String) throws {
        try stubSudo()
        try stub("uname", "echo Linux")
        try stub("id", "echo admin")
        try stub("getent", "cat \"\(state.path)/shadow\"")
        try "\(password)\n".write(to: state.appendingPathComponent("shadow"), atomically: true, encoding: .utf8)
        try stub("chpasswd", chpasswd)
    }

    /// The hash is the second field of the shadow entry, and the script reads it with `getent shadow`, which prints a
    /// whole entry. The stand-in prints entries the way the real one does.
    func testTheShadowHashIsReadFromTheSecondField() throws {
        try stubSudo()
        try stub("uname", "echo Linux")
        try stub("id", "echo admin")
        try stub("getent", "cat \"\(state.path)/shadow\"")
        try "admin:$6$old:19000:0:99999:7:::\n".write(
            to: state.appendingPathComponent("shadow"), atomically: true, encoding: .utf8)
        // Only the password field changes; the aging fields stay, as with the real `chpasswd`.
        try stub(
            "chpasswd", "cat > /dev/null; echo 'admin:$6$new:19001:0:99999:7:::' > \"\(state.path)/shadow\"")
        var result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)

        // Same password field, different aging field: nothing was replaced.
        try "admin:$6$old:19000:0:99999:7:::\n".write(
            to: state.appendingPathComponent("shadow"), atomically: true, encoding: .utf8)
        try stub(
            "chpasswd", "cat > /dev/null; echo 'admin:$6$old:19001:0:99999:7:::' > \"\(state.path)/shadow\"")
        result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertNotEqual(result.status, 0, "only the aging field changed")
    }

    func testAChpasswdThatFailsRefusesTheGuest() throws {
        try lockGuest(password: "admin:old", chpasswd: "cat > /dev/null; exit 1")
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("refusing to share this guest"), result.stderr)
    }

    func testTheLinuxLockNeverLocksTheAccountAndHandsChpasswdUserAndPasswordOnStdin() throws {
        try lockGuest(
            password: "admin:old",
            chpasswd: "cat > \"\(state.path)/stdin\"; echo 'admin:new' > \"\(state.path)/shadow\"")
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("passwd") || $0.hasPrefix("usermod") }, "\(result.log)")
        let stdin = try String(contentsOf: state.appendingPathComponent("stdin"), encoding: .utf8)
        XCTAssertTrue(stdin.hasPrefix("admin:"), stdin)
        XCTAssertGreaterThanOrEqual(stdin.count, "admin:".count + 32)
        let password = String(stdin.dropFirst("admin:".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        for line in result.log where line.hasPrefix("sudo") || line.hasPrefix("chpasswd") {
            XCTAssertFalse(line.contains(password), "the password reached a logged command line: \(line)")
        }
    }

    // MARK: - Reaping a user

    func testAnAlreadyGoneLinuxUserIsSuccess() throws {
        try linuxGuest(userExists: false, kills: 0)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("userdel") || $0.hasPrefix("pkill") })
    }

    func testTheLinuxReapKillsThenRemovesTheAccountGroupAndHome() throws {
        try linuxGuest(kills: 2)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        let firstKill = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("pkill") })
        let delete = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("userdel -r -f kinhin-r2") })
        XCTAssertLessThan(firstKill, delete)
        XCTAssertTrue(result.log.contains { $0.hasPrefix("kill -9 -1") })
        XCTAssertFalse(result.log.contains { $0.hasPrefix("launchctl") || $0.hasPrefix("dscl") })
        XCTAssertFalse(result.log.contains { $0 == "rm -rf /Users/kinhin-r2" })
        // `/dev/shm` is left out: the script deletes only in directories that exist, and this host has none.
        for directory in ["/tmp", "/var/tmp", "/opt"] {
            XCTAssertTrue(
                result.log.contains { $0.hasPrefix("find \(directory) ") && $0.contains("-uid 1002 -delete") },
                "\(directory) is not cleaned: \(result.log)")
        }
    }

    /// The final check must look where the deletion did: `/var/tmp` and `/dev/shm` are where a Linux job leaves files.
    func testTheFinalLinuxCheckCoversVarTmpAndDevShm() throws {
        try linuxGuest(kills: 1)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        let check = try XCTUnwrap(result.log.last { $0.hasPrefix("find") && $0.contains("-print") }, "\(result.log)")
        // `/var/crash`, `/run/lock` and `/dev/mqueue` were found writable by a runner user in a live attack and were
        // not swept or checked.
        for directory in [
            "/home", "/tmp", "/var/tmp", "/dev/shm", "/opt", "/var/crash", "/run/lock", "/run/screen", "/dev/mqueue",
        ] {
            XCTAssertTrue(check.contains(" \(directory) "), "the final check misses \(directory): \(check)")
        }
        XCTAssertFalse(check.contains("/Users"), check)
    }

    func testAFileThatSurvivesTheDeletionFailsTheReapOnLinux() throws {
        try linuxGuest(kills: 1)
        // The final `find` finds something in /dev/shm.
        try stub("find", "case \"$*\" in *-print*) echo /dev/shm/left ;; esac")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0, "the caller must delete the guest")
    }

    func testTheLinuxGroupIsRemovedAndVerified() throws {
        try linuxGuest(kills: 1)
        try stub(
            "getent",
            """
            if [ "$1" = group ]; then
              [ -f "\(state.path)/group-removed" ] && exit 1
              echo 'kinhin-r2:x:1002:'
              exit 0
            fi
            exit 1
            """)
        try stub("groupdel", "touch \"\(state.path)/group-removed\"")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.log.contains("groupdel kinhin-r2"), "\(result.log)")
    }

    func testAGroupThatSurvivesTheDeletionFailsTheLinuxReap() throws {
        try linuxGuest(kills: 1)
        // `groupdel` exits 0 but the group is still there: the group must not be reported gone.
        try stub("getent", "[ \"$1\" = group ] && exit 0; exit 1")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0, "the caller must delete the guest when the group cannot be removed")
    }

    func testAProcessThatWillNotDieFailsAndLeavesTheLinuxAccount() throws {
        try linuxGuest(kills: nil)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("userdel") })
    }

    /// A killed process whose parent never reaps it is a zombie: `pgrep` lists it, and nothing can kill it again, so
    /// treating it as alive would delete a guest (and its sibling's job) for nothing.
    func testAZombieIsNotAProcessOfTheUser() throws {
        try linuxGuest(kills: 1, zombies: true)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.stderr.contains("pgrep must not decide"), result.stderr)
        XCTAssertTrue(result.log.contains { $0.hasPrefix("userdel") })
    }

    func testTheUsersSysVSharedMemoryIsRemoved() throws {
        try linuxGuest(kills: 1, ipcOwner: "kinhin-r2")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.log.contains("ipcrm -m 77"), "\(result.log)")
    }

    func testASiblingsSharedMemoryIsLeftAlone() throws {
        try linuxGuest(kills: 1, ipcOwner: "kinhin-r1")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("ipcrm") }, "\(result.log)")
    }

    func testSharedMemoryThatSurvivesFailsTheReap() throws {
        try linuxGuest(kills: 1, ipcOwner: "1002")
        // After the account is gone `ipcs` names the owner by number, which `ipcrm` was never asked to remove.
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0, "an IPC object left behind is a leak to the next user of the id")
    }

    func testOnlyTheNamedLinuxUsersFilesAreTouched() throws {
        try linuxGuest(kills: 1)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        for line in result.log where line.hasPrefix("find") && line.contains("-delete") {
            XCTAssertTrue(line.contains("-uid 1002"), "a delete not limited to the user: \(line)")
        }
        XCTAssertFalse(result.log.contains { $0.contains("kinhin-r1") })
    }
}
