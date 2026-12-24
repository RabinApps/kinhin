import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A `strict` container keeps a gitea-runner's credential from its job (`RunnerBootstrap+GiteaCredential.swift`).
final class GiteaCredentialTests: XCTestCase {
    private func script(hide: Bool, labels: [String] = ["kinhin-linux", "ubuntu:docker://node:20"]) -> String {
        RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example.com", token: "REGTOKEN", labels: labels, name: "kinhin-1",
            ephemeral: true, hideCredential: hide)
    }

    func testTheHiddenStartHandsTheRegistrationOverLast() throws {
        let hidden = script(hide: true)
        XCTAssertTrue(hidden.contains("daemon --once --config config.yaml"), hidden)
        XCTAssertTrue(hidden.contains("mkfifo -m 600 .runner"), hidden)
        XCTAssertTrue(hidden.contains("kinhin_one_job_fallback=0"), hidden)
        // The handover, then nothing but replacing .runner with a directory.
        let handover = try XCTUnwrap(hidden.range(of: "( printf '%s' \"$kinhin_reg\" > .runner ) &"))
        let probe = try XCTUnwrap(hidden.range(of: "cat \"/proc/$kinhin_daemon/environ\""))
        XCTAssertLessThan(probe.lowerBound, handover.lowerBound, "the daemon is checked before it gets its credential")
        XCTAssertTrue(
            hidden.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("mkdir -m 000 .runner"), hidden)
        XCTAssertFalse(hidden[handover.upperBound...].contains("nohup"))
        // The registration token reaches register as a file, never in an argv.
        XCTAssertTrue(hidden.contains("--token-file .kinhin-token"))
        XCTAssertFalse(hidden.contains("--token 'REGTOKEN'"))
    }

    func testAnOldServerFallsBackToOneJobOnlyWhenTheCredentialIsHidden() {
        let hidden = script(hide: true)
        XCTAssertTrue(hidden.contains("*'cannot register new runner as ephemeral'*) kinhin_one_job_fallback=1 ;;"))
        XCTAssertTrue(
            hidden.contains(RunnerBootstrap.giteaReadableRunnerNote.replacingOccurrences(of: "'", with: "'\\''")))
        let plain = script(hide: false)
        XCTAssertTrue(plain.contains("exit 1 ;;"), "a VM still stops on an old server")
        XCTAssertFalse(plain.contains("kinhin_one_job_fallback"))
        XCTAssertFalse(plain.contains("--once"))
        XCTAssertFalse(plain.contains("mkfifo"))
    }

    /// gitea-runner rewrites `.runner`, credential and all, when its labels are not in canonical form.
    func testLabelsAreRegisteredInTheFormTheDaemonKeeps() {
        XCTAssertTrue(script(hide: true).contains("--labels 'kinhin-linux:host,ubuntu:docker://node:20'"))
        XCTAssertTrue(script(hide: false).contains("--labels 'kinhin-linux,ubuntu:docker://node:20'"))
        XCTAssertEqual(RunnerBootstrap.giteaCanonicalLabel("linux"), "linux:host")
        XCTAssertEqual(RunnerBootstrap.giteaCanonicalLabel("linux:host"), "linux:host")
    }

    /// A `strict` container has one runner and no sandbox; the hidden start never takes the many-runner layout.
    func testTheHiddenStartKeepsOneRunner() {
        let hidden = RunnerBootstrap.linuxGiteaRegistrationScript(
            instance: "https://gitea.example.com", token: "t", labels: ["l"], name: "kinhin-1", runnerCount: 3,
            ephemeral: true, hideCredential: true)
        XCTAssertTrue(hidden.contains("runner 1 of 1"), hidden)
        XCTAssertFalse(hidden.contains("run-2"))
    }

    func testTheScriptsAreValidBash() async throws {
        let scripts = [
            script(hide: true), script(hide: false),
            RunnerBootstrap.linuxGiteaRunnerInstallScript(version: "3.5.0", arch: "amd64"),
            RunnerBootstrap.linuxGiteaRunnerInstallScript(version: "9.9.9"),
        ]
        for script in scripts {
            let result = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
            XCTAssertTrue(result.succeeded, result.stderr)
        }
    }

    func testTheBakeBuildsANonDumpableRunnerFromAPinnedCommit() {
        let known = RunnerBootstrap.linuxGiteaRunnerInstallScript(version: "3.5.0", arch: "amd64")
        XCTAssertTrue(known.contains("--branch 'v3.5.0'"), known)
        XCTAssertTrue(known.contains("!= '699a97fc8cbd58e1381717710a7431aac70893a3'"), known)
        XCTAssertTrue(known.contains("unix.Prctl(unix.PR_SET_DUMPABLE, 0, 0, 0, 0)"))
        XCTAssertTrue(known.contains("CGO_ENABLED=0"))
        XCTAssertTrue(known.contains("ver.version=v3.5.0"))
        XCTAssertTrue(known.contains("touch '/opt/gitea-runner/.kinhin-nodump-v3.5.0'"))
        XCTAssertTrue(known.contains("go1.27.5.linux-amd64.tar.gz.sha256"))
        // The heredoc's end marker must start its line.
        XCTAssertTrue(known.contains("\nKINHIN_GO\n"))
        // Go and its caches stay out of the image when the toolchain cache is not mounted.
        XCTAssertTrue(known.contains("rm -rf \"$kinhin_temporary\""))
        let newer = RunnerBootstrap.linuxGiteaRunnerInstallScript(version: "9.9.9")
        XCTAssertFalse(newer.contains("rev-parse HEAD"), "an unknown release is trusted by its tag")
    }
}
