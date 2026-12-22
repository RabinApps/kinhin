import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `runner_sandbox`: a sandboxed job must not get a session outside its sandbox, over SSH or a per-user service. The
/// prelude runs here under stubs for everything it asks of the guest.
final class RunnerSandboxSSHTests: XCTestCase {
    private struct Guest {
        var hasSSHD = true
        /// sshd reads `sshd_config.d`, so the drop-in takes effect.
        var honoursDropIn = true
        var systemdReloads = true
        var listenerRunning = true
    }

    private func runPrelude(_ guest: Guest) async throws -> (result: ShellResult, dropIn: String, log: String) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sshd-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let dropIn = dir.appendingPathComponent("dropin")
        let log = dir.appendingPathComponent("log")
        let stubs = """
            uname() { echo Linux; }
            command() {
              if [ "${2:-}" = sshd ]; then \(guest.hasSSHD ? "echo fake_sshd" : "return 1"); else builtin command "$@"; fi
            }
            grep() { return \(guest.listenerRunning ? 0 : 1); }
            fake_sudo() {
              case "$1" in
                tee) cat > \(RunnerBootstrap.shellQuote(dropIn.path)); echo "tee $2" >> \(RunnerBootstrap.shellQuote(log.path)) ;;
                systemctl) echo "$*" >> \(RunnerBootstrap.shellQuote(log.path)); return \(guest.systemdReloads ? 0 : 1) ;;
                service|sh) return 1 ;;
                fake_sshd)
                  echo "port 22"
                  if \(guest.honoursDropIn ? "true" : "false") && [ -f \(RunnerBootstrap.shellQuote(dropIn.path)) ]; then
                    echo "denyusers kinhin-r*"
                  fi ;;
              esac
            }
            kinhin_sudo=fake_sudo
            """
        let script = "set -euo pipefail\n\(stubs)\n\(RunnerBootstrap.sandboxPrelude)\necho PRELUDE-DONE"
        let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 20)
        func read(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
        return (result, read(dropIn), read(log))
    }

    func testRunnerUsersAreDeniedSSHAndSSHDIsReloaded() async throws {
        let run = try await runPrelude(Guest())
        XCTAssertTrue(run.result.succeeded, run.result.stderr)
        XCTAssertTrue(run.dropIn.contains("DenyUsers kinhin-r*"), run.dropIn)
        XCTAssertTrue(run.log.contains("tee /etc/ssh/sshd_config.d/"), run.log)
        XCTAssertTrue(run.log.contains("systemctl reload ssh"), run.log)
    }

    func testItFailsClosedWhenTheRuleDoesNotTakeEffect() async throws {
        let run = try await runPrelude(Guest(honoursDropIn: false))
        XCTAssertFalse(run.result.succeeded)
        XCTAssertFalse(run.result.stdout.contains("PRELUDE-DONE"))
        XCTAssertTrue(run.result.stderr.contains("SSH"), run.result.stderr)
    }

    func testItFailsClosedWhenARunningSSHDCannotBeReloaded() async throws {
        let run = try await runPrelude(Guest(systemdReloads: false))
        XCTAssertFalse(run.result.succeeded)
        XCTAssertTrue(run.result.stderr.contains("reload"), run.result.stderr)
    }

    func testAnSSHDThatIsNotRunningNeedsNoReload() async throws {
        let run = try await runPrelude(Guest(systemdReloads: false, listenerRunning: false))
        XCTAssertTrue(run.result.succeeded, run.result.stderr)
    }

    func testAGuestWithoutSSHDStillWorks() async throws {
        let run = try await runPrelude(Guest(hasSSHD: false))
        XCTAssertTrue(run.result.succeeded, run.result.stderr)
        XCTAssertTrue(run.result.stdout.contains("PRELUDE-DONE"))
        XCTAssertEqual(run.dropIn, "")
    }

    /// A user manager (and the system bus, which can start one for a lingering user) runs jobs outside the sandbox.
    func testTheSandboxHidesTheUserManagerAndTheSystemBus() {
        XCTAssertTrue(RunnerBootstrap.sandboxInitScript.contains(" /run/user;"))
        XCTAssertTrue(RunnerBootstrap.sandboxInitScript.contains("/run/dbus/system_bus_socket"))
    }
}
