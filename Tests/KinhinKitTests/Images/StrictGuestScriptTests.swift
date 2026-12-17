import XCTest

@testable import KinhinKit

/// The two guest scripts of a shared VM (`runners_per_vm`), run for real against stand-ins for the commands that would touch a
/// guest (`sudo`, `dscl`, `id`, `pgrep`, `pkill`, `kill`, `find`, `rm`, ...). Every stand-in appends its command line to
/// one log, so a test reads what the script did, in order. The live attack on a real guest is
/// `RunnerUsersHostileLiveTests`.
///
/// The stand-in `sudo` refuses a command given by absolute path: the script reaches every command through `PATH`, so
/// none of them can run for real here (`kill -9 -1` would end this user's processes).
final class StrictGuestScriptTests: XCTestCase {
    private var scratch: URL!
    private var bin: URL { scratch.appendingPathComponent("bin") }
    private var log: URL { scratch.appendingPathComponent("log") }
    private var state: URL { scratch.appendingPathComponent("state") }

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kn-sg-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: log.path, contents: nil)
        // The reap script's macOS directories must exist, or its `find` deletion lines never run (Linux CI has none).
        for d in [
            "/private/tmp", "/private/var/tmp", "/private/var/folders", "/Users/Shared",
            "/Library", "/private/var/at", "/private/var/db", "/opt", "/usr/local",
            "/private/var/protected", "/private/var/OOPJit", "/System/Library/AssetsV2",
        ] {
            try? FileManager.default.createDirectory(at: URL(fileURLWithPath: d), withIntermediateDirectories: true)
        }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: scratch)
    }

    /// The live suite's attack script is two snippets joined; a join without a newline once glued an `if` onto the
    /// `rm -f` before it, so every macOS attack died in the shell. Parsing it needs no guest.
    func testTheLiveSuitesJoinedAttackScriptParses() throws {
        let script = RunnerUsersHostileLiveTests.suAdminThenDsclAuth
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-n", "-c", script]
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertEqual(process.terminationStatus, 0, "bash -n: \(message)\n\(script)")
        XCTAssertFalse(script.contains("exp\nif") == false && script.contains("expif"), "the snippets are glued")
    }

    func testTheNetworkLiveSuitesScriptsParse() throws {
        for script in RunnerUsersNetworkHostileLiveTests.allScripts {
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
        // Only the stand-ins and the shell's own tools: `kill` and `pkill` are never the real ones.
        process.environment = ["PATH": bin.path + ":/usr/bin:/bin"]
        let err = Pipe()
        process.standardError = err
        try process.runWithClearSignalMask()
        let stderr = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitForExit()
        let lines = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        return (process.terminationStatus, stderr, lines)
    }

    /// `sudo -n [-u user] cmd...` runs `cmd` (found through `PATH`) as itself, so `sh -c` bodies run for real.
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

    // MARK: - Syntax

    func testBothScriptsAreValidBash() throws {
        for script in [RunnerBootstrap.lockGuestAdminScript(), RunnerBootstrap.reapRunnerUserScript(index: 2)] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-n", "-c", script]
            try process.runWithClearSignalMask()
            process.waitForExit()
            XCTAssertEqual(process.terminationStatus, 0)
        }
    }

    func testNeitherScriptNamesACommandByAbsolutePathThroughSudo() {
        for script in [RunnerBootstrap.lockGuestAdminScript(), RunnerBootstrap.reapRunnerUserScript(index: 2)] {
            XCTAssertNil(script.firstMatch(of: /sudo (-[a-z] )*(-u \S+ )?\//), "the stand-in sudo would refuse it")
        }
    }

    // MARK: - Admin lock (macOS)

    /// A macOS guest where `dscl -passwd` stores the password and `-authonly` checks it; `changes` says whether the
    /// password really changes (a guest where it does not is the failure the script must catch).
    /// `secureToken`: like the stock Tart images' admin user, whose password macOS will not reset as root without the
    /// old one (`dscl . -passwd <path> <new>` fails with 10, `<path> <old> <new>` works).
    private func macAdminGuest(changes: Bool, secureToken: Bool = false) throws {
        try stubSudo()
        try stub("uname", "echo Darwin")
        try stub("id", "echo admin")
        try stub("launchctl", "true")
        try stub(
            "dscl",
            """
            pwfile="\(state.path)/password"
            [ -f "$pwfile" ] || echo admin > "$pwfile"
            case "$2" in
              -passwd)
                if [ "$#" -ge 5 ]; then
                  [ "$4" = "$(cat "$pwfile")" ] || exit 10
                  new="$5"
                else
                  \(secureToken ? "exit 10" : "true")
                  new="$4"
                fi
                \(changes ? "printf '%s' \"$new\" > \"$pwfile\"" : "true") ;;
              -authonly) [ "$4" = "$(cat "$pwfile")" ] || exit 14 ;;
            esac
            """)
    }

    func testTheAdminPasswordIsReplacedAndTheDefaultStopsWorking() throws {
        try macAdminGuest(changes: true)
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)
        let commands = result.log.filter { $0.hasPrefix("dscl") }
        XCTAssertTrue(commands.contains { $0.hasPrefix("dscl . -passwd /Users/admin ") }, "\(commands)")
        XCTAssertTrue(commands.contains { $0.hasPrefix("dscl . -authonly admin admin") }, "the default is tried")
        let stored = try String(contentsOf: state.appendingPathComponent("password"), encoding: .utf8)
        XCTAssertNotEqual(stored, "admin")
        XCTAssertGreaterThanOrEqual(stored.count, 32)
    }

    /// The failure the live run found on the stock `xcode` image: root cannot reset a SecureToken user's password.
    func testASecureTokenAdminUsersPasswordIsReplacedUsingTheDefaultAsTheOldOne() throws {
        try macAdminGuest(changes: true, secureToken: true)
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)
        let stored = try String(contentsOf: state.appendingPathComponent("password"), encoding: .utf8)
        XCTAssertNotEqual(stored, "admin")
        XCTAssertGreaterThanOrEqual(stored.count, 32)
    }

    func testASecureTokenAdminUserWithAnUnknownPasswordIsRefused() throws {
        try macAdminGuest(changes: true, secureToken: true)
        try "not-the-default".write(to: state.appendingPathComponent("password"), atomically: true, encoding: .utf8)
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("refusing to share this guest"), result.stderr)
    }

    /// `launchd` holds the Screen Sharing port on every address in the stock images; the live run opened its handshake as
    /// a runner user. It is switched off before any runner starts.
    func testScreenSharingIsSwitchedOffBeforeRunnersStart() throws {
        try macAdminGuest(changes: true)
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.log.contains("launchctl disable system/com.apple.screensharing"), "\(result.log)")
        XCTAssertTrue(result.log.contains("launchctl bootout system/com.apple.screensharing"), "\(result.log)")
    }

    func testTheNewPasswordIsNeverAnArgumentOfSudo() throws {
        try macAdminGuest(changes: true)
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)
        let stored = try String(contentsOf: state.appendingPathComponent("password"), encoding: .utf8)
        for line in result.log where line.hasPrefix("sudo") {
            XCTAssertFalse(line.contains(stored), "the password reached the logged sudo command line")
        }
    }

    func testAGuestWhoseDefaultPasswordStillWorksIsRefused() throws {
        try macAdminGuest(changes: false)
        let result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("refusing to share this guest"), result.stderr)
    }

    // MARK: - Admin lock (Linux)

    func testALinuxGuestMustEndWithADifferentPasswordHash() throws {
        try stubSudo()
        try stub("uname", "echo Linux")
        try stub("id", "echo admin")
        try stub("getent", "cat \"\(state.path)/shadow\"")
        try "admin:old-hash\n".write(to: state.appendingPathComponent("shadow"), atomically: true, encoding: .utf8)
        try stub("chpasswd", "cat > /dev/null; echo 'admin:new-hash' > \"\(state.path)/shadow\"")
        var result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertEqual(result.status, 0, result.stderr)

        try stub("chpasswd", "cat > /dev/null")
        try "admin:old-hash\n".write(to: state.appendingPathComponent("shadow"), atomically: true, encoding: .utf8)
        result = try run(RunnerBootstrap.lockGuestAdminScript())
        XCTAssertNotEqual(result.status, 0, "an unchanged hash means chpasswd did nothing")
    }

    // MARK: - Reaping a user

    /// A macOS guest with user `kinhin-r2`, uid 602, whose processes die after `kills` signals (nil: never).
    /// `ipcOwner` is the owner `ipcs -m` shows for one shared-memory segment (id 77), in macOS's own column order.
    private func macGuest(userExists: Bool = true, kills: Int?, ipcOwner: String? = nil) throws {
        try stubSudo()
        try stub("ipcrm", "[ \"$1 $2\" = '-m 77' ] && touch \"\(state.path)/ipc-removed\"; exit 0")
        try stub(
            "ipcs",
            """
            [ "$1" = -m ] || exit 0
            [ -f "\(state.path)/ipc-removed" ] && exit 0
            echo 'T     ID     KEY        MODE       OWNER    GROUP'
            echo 'Shared Memory:'
            \(ipcOwner.map { "echo 'm     77 0x006b696e --rw-rw-rw- \($0)    staff'" } ?? "true")
            """)
        try stub("uname", "echo Darwin")
        try stub("sleep", "true")
        try stub(
            "id",
            """
            [ -f "\(state.path)/deleted" ] && exit 1
            \(userExists ? "" : "exit 1")
            [ "$1" = -u ] && { echo 602; exit 0; }
            exit 0
            """)
        try stub(
            "pgrep",
            """
            n=$(cat "\(state.path)/kills" 2>/dev/null || echo 0)
            \(kills.map { "[ \"$n\" -ge \($0) ] && exit 1" } ?? "")
            exit 0
            """)
        for killer in ["pkill", "kill"] {
            try stub(
                killer,
                """
                n=$(cat "\(state.path)/kills" 2>/dev/null || echo 0)
                echo $((n + 1)) > "\(state.path)/kills"
                """)
        }
        try stub("launchctl", "true")
        try stub("crontab", "true")
        try stub("find", "true")
        try stub("rm", "true")
        try stub("chflags", "true")
        try stub(
            "dscl",
            """
            case "$2" in
              -read)
                case "$3" in /Groups/*) exit 1 ;; *) echo 'NFSHomeDirectory: /Users/kinhin-r2' ;; esac ;;
              -delete) touch "\(state.path)/deleted" ;;
            esac
            """
        )
    }

    /// A runner user could write, and plant files in, directories of system daemons that the sweep did not name
    /// (`/private/var/protected`, the asset locks, `OOPJit`); the files outlived the user. The sweep and the final
    /// check cover the same list.
    func testTheSweepCoversTheSystemDirectoriesARunnerUserCanWriteTo() throws {
        try macGuest(kills: 0)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        for dir in ["/private/var/protected", "/private/var/OOPJit", "/System/Library/AssetsV2"] {
            XCTAssertTrue(
                result.log.contains {
                    $0.hasPrefix("find \(dir)") && $0.contains("-uid 602") && $0.contains("-delete")
                },
                "\(dir) is not swept\n\(result.log)")
            XCTAssertTrue(
                result.log.contains {
                    $0.hasPrefix("find /Users /home") && $0.contains(dir) && $0.contains("-print -quit")
                },
                "\(dir) is not in the final check\n\(result.log)")
        }
    }

    /// `find -delete` as root takes `uchg` off a file, but not off the directory around it before it goes in, so a file
    /// in a locked directory stayed, and the failed check cost the sibling its guest.
    func testFilesAreUnlockedBeforeTheSweepDeletesThem() throws {
        try macGuest(kills: 1)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        for directory in ["/private/tmp", "/private/var/tmp", "/private/var/folders"] {
            let unlock = try XCTUnwrap(
                result.log.firstIndex {
                    $0.hasPrefix("find \(directory) -xdev -uid 602 -exec chflags -h nouchg,nouappnd")
                }, "\(directory) is not unlocked\n\(result.log)")
            let delete = try XCTUnwrap(
                result.log.firstIndex { $0.hasPrefix("find \(directory) -xdev -uid 602 -delete") }, "\(result.log)")
            XCTAssertLessThan(unlock, delete)
        }
        let home = try XCTUnwrap(
            result.log.firstIndex { $0 == "chflags -R -P nouchg,nouappnd /Users/kinhin-r2" }, "\(result.log)")
        let remove = try XCTUnwrap(result.log.firstIndex { $0 == "rm -rf /Users/kinhin-r2" }, "\(result.log)")
        XCTAssertLessThan(home, remove)
    }

    /// System V shared memory outlives its creator on macOS too, and no file check can see it.
    func testTheMacUsersSysVSharedMemoryIsRemoved() throws {
        try macGuest(kills: 1, ipcOwner: "kinhin-r2")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertTrue(result.log.contains("ipcrm -m 77"), "\(result.log)")
    }

    func testAMacSiblingsSharedMemoryIsLeftAlone() throws {
        try macGuest(kills: 1, ipcOwner: "kinhin-r1")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("ipcrm") }, "\(result.log)")
    }

    func testMacSharedMemoryThatSurvivesFailsTheReap() throws {
        // Once the account is gone `ipcs` names the owner by number.
        try macGuest(kills: 1, ipcOwner: "602")
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0, "an IPC object left behind is a leak to the next user of the id")
    }

    func testAUserThatIsAlreadyGoneIsSuccess() throws {
        try macGuest(userExists: false, kills: 0)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        XCTAssertFalse(result.log.contains { $0.hasPrefix("pkill") || $0.hasPrefix("dscl") })
    }

    func testProcessesAreKilledBeforeTheAccountIsRemoved() throws {
        try macGuest(kills: 2)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        let bootout = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("launchctl bootout user/602") })
        let firstKill = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("pkill") })
        let delete = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("dscl . -delete /Users/kinhin-r2") })
        XCTAssertLessThan(
            bootout, firstKill, "the launchd domain is booted out first so a KeepAlive job cannot respawn after a kill")
        XCTAssertLessThan(firstKill, delete)
        XCTAssertTrue(result.log.contains { $0.hasPrefix("kill -9 -1") }, "one signal to every process of the user")
        XCTAssertTrue(result.log.contains { $0.hasPrefix("find /private/tmp") && $0.contains("-uid 602") })
        XCTAssertTrue(result.log.contains { $0.hasPrefix("dscl . -delete /Groups/kinhin-r2") })
        XCTAssertTrue(result.log.contains { $0 == "rm -rf /Users/kinhin-r2" })
    }

    func testAProcessThatWillNotDieLeavesTheAccountAndFails() throws {
        try macGuest(kills: nil)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0, "the caller must delete the guest")
        XCTAssertFalse(
            result.log.contains { $0.hasPrefix("dscl . -delete") }, "an account with live processes is not half-removed"
        )
    }

    func testAGroupThatSurvivesTheDeletionFailsTheReap() throws {
        try macGuest(kills: 1)
        // The system refuses the group delete (or the group was recreated): the group must not be reported gone.
        try stub(
            "dscl",
            """
            case "$2" in
              -read)
                case "$3" in /Groups/*) echo 'PrimaryGroupID: 602' ;; *) echo 'NFSHomeDirectory: /Users/kinhin-r2' ;; esac ;;
              -delete)
                case "$3" in /Groups/*) : ;; *) touch "\(state.path)/deleted" ;; esac ;;
            esac
            """)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertNotEqual(result.status, 0, "the caller must delete the guest when the group cannot be removed")
    }

    func testOnlyTheNamedUsersFilesAreTouched() throws {
        try macGuest(kills: 1)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        for line in result.log where line.hasPrefix("find") && line.contains("-delete") {
            XCTAssertTrue(line.contains("-uid 602"), "a delete not limited to the user: \(line)")
        }
        XCTAssertFalse(result.log.contains { $0.hasPrefix("dscl") && $0.contains("kinhin-r1") })
    }

    /// A process that lives a moment longer than the first `bootout` can put a KeepAlive job and a crontab back, and
    /// `launchd` starts the job again long after the last check. What is there once nothing runs any more goes too.
    func testAJobPutBackWhileTheUserWasBeingKilledIsRemovedAsWell() throws {
        try macGuest(kills: 2)
        let result = try run(RunnerBootstrap.reapRunnerUserScript(index: 2))
        XCTAssertEqual(result.status, 0, result.stderr)
        let lastKill = try XCTUnwrap(result.log.lastIndex { $0.hasPrefix("pkill") })
        let firstKill = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("kill") })
        let delete = try XCTUnwrap(result.log.firstIndex { $0.hasPrefix("dscl . -delete /Users/kinhin-r2") })
        for command in ["launchctl bootout user/602", "crontab -r -u kinhin-r2"] {
            let first = try XCTUnwrap(result.log.firstIndex(of: command), "\(result.log)")
            let last = try XCTUnwrap(result.log.lastIndex(of: command))
            XCTAssertLessThan(first, firstKill, command)
            XCTAssertGreaterThan(last, lastKill, command)
            XCTAssertLessThan(last, delete, command)
        }
    }
}
