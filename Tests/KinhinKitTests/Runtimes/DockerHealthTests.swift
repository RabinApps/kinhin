import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What Docker's health says to do about a missing or unusable Docker, on each host.
final class DockerHealthTests: XCTestCase {
    private func health(
        isMacOSHost: Bool, installed: Bool = true, stderr: String = "Cannot connect to the Docker daemon",
        version: String = "Docker version 29.1.3, build 1\n", shell: FakeShell = FakeShell()
    ) async -> RuntimeHealth {
        // The Podman answer is remembered for each path, so each kind of `docker` gets a path of its own.
        let path = "/usr/bin/docker-\(version.prefix(6))"
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "info", ShellResult(exitCode: 1, stdout: "", stderr: stderr)),
            ScriptedResponse(whenContains: "--version", ShellResult(exitCode: 0, stdout: version, stderr: "")),
        ]
        var docker = DockerRuntime(shell: shell, image: "i", binPath: path, exists: { _ in installed })
        docker.isMacOSHost = isMacOSHost
        return await docker.health()
    }

    private func advice(_ health: RuntimeHealth) -> String {
        switch health {
        case .ready: return "ready"
        case .missing(_, let fix): return fix
        case .broken(let why): return why
        }
    }

    func testOnLinuxEachProblemNamesItsOwnFix() async {
        let missing = advice(await health(isMacOSHost: false, installed: false))
        XCTAssertTrue(missing.contains("kinhin setup repair docker"), missing)
        let refused = advice(
            await health(
                isMacOSHost: false,
                stderr: "permission denied while trying to connect to the docker API at unix:///var/run/docker.sock"))
        XCTAssertTrue(refused.contains("kinhin setup repair docker"), refused)
        let podman = advice(await health(isMacOSHost: false, version: "podman version 4.9.3\n"))
        XCTAssertTrue(podman.contains("Podman"), podman)
        let stopped = advice(await health(isMacOSHost: false))
        XCTAssertTrue(stopped.contains("sudo systemctl start docker"), stopped)
        for text in [missing, refused, podman, stopped] {
            XCTAssertFalse(text.contains("Docker Desktop"), text)
            XCTAssertFalse(text.contains("colima"), text)
        }
    }

    func testADaemonThatStaysDownIsAskedForItsVersionOnce() async {
        let shell = FakeShell()
        for _ in 0..<3 {
            let text = advice(
                await health(isMacOSHost: false, version: "Docker version 28.0.0, build 2\n", shell: shell))
            XCTAssertTrue(text.contains("sudo systemctl start docker"), text)
        }
        XCTAssertEqual(shell.calls.filter { $0.contains("--version") }.count, 1)
        XCTAssertEqual(shell.calls.filter { $0.contains("info") }.count, 3)
    }

    func testOnAMacTheAdviceIsDockerDesktopOrColima() async {
        let missing = advice(await health(isMacOSHost: true, installed: false))
        XCTAssertEqual(missing, "install Docker Desktop (or colima: brew install colima && colima start)")
        let stopped = advice(await health(isMacOSHost: true))
        XCTAssertEqual(stopped, "the Docker daemon is not reachable — start Docker Desktop (or: colima start)")
    }
}
