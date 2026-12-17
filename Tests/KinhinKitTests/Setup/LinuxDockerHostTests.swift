import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What the Docker installer learns about a Linux host, with every command and file faked.
final class LinuxDockerHostTests: XCTestCase {
    private static let ubuntu = """
        PRETTY_NAME="Ubuntu 24.04.3 LTS"
        NAME="Ubuntu"
        VERSION_ID="24.04"
        ID=ubuntu
        ID_LIKE=debian
        """

    /// Answers `id` for the user "me" and the `docker` command as given.
    private func shell(
        groups: String = "me sudo", dockerVersion: String = "Docker version 29.1.3, build 1\n",
        info: ShellResult = ShellResult(exitCode: 0, stdout: "29.1.3\n", stderr: "")
    ) -> FakeShell {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "-un", ShellResult(exitCode: 0, stdout: "me\n", stderr: "")),
            ScriptedResponse(whenContains: "-nG", ShellResult(exitCode: 0, stdout: groups + "\n", stderr: "")),
            ScriptedResponse(whenContains: "--version", ShellResult(exitCode: 0, stdout: dockerVersion, stderr: "")),
            ScriptedResponse(whenContains: "info", info),
        ]
        return shell
    }

    private func probe(
        _ shell: FakeShell, docker: String? = nil, id: String? = "/usr/bin/id", environment: [String: String] = [:],
        isRoot: Bool = false,
        release: String? = LinuxDockerHostTests.ubuntu, kernel: String = "6.8.0-90-generic\n",
        existing: Set<String> = ["/run/systemd/system"]
    ) async throws -> LinuxDockerHost {
        try await LinuxDockerHost.probe(
            shell: shell, docker: docker, id: id, environment: environment, isRoot: isRoot,
            readFile: { path in
                switch path {
                case "/etc/os-release": return release
                case "/proc/sys/kernel/osrelease": return kernel
                default: return nil
                }
            }, fileExists: { existing.contains($0) })
    }

    // MARK: - The machine

    func testAPlainUbuntuHostWithoutDocker() async throws {
        let host = try await probe(shell())
        XCTAssertEqual(
            host,
            LinuxDockerHost(
                docker: .missing, distribution: "ubuntu", version: "24.04", name: "Ubuntu 24.04.3 LTS", user: "me"))
    }

    func testWSLIsReadFromTheKernelName() async throws {
        let wsl = try await probe(shell(), kernel: "5.15.167.4-microsoft-standard-WSL2\n")
        XCTAssertTrue(wsl.isWSL)
        let old = try await probe(shell(), kernel: "4.4.0-19041-Microsoft\n")
        XCTAssertTrue(old.isWSL)
        let plain = try await probe(shell())
        XCTAssertFalse(plain.isWSL)
    }

    func testAHostWithoutSystemd() async throws {
        let host = try await probe(shell(), existing: [])
        XCTAssertFalse(host.hasSystemd)
    }

    func testLingeringIsReadForThisUserOnly() async throws {
        let mine = try await probe(shell(), existing: ["/var/lib/systemd/linger/me"])
        XCTAssertTrue(mine.lingers)
        let someoneElse = try await probe(shell(), existing: ["/var/lib/systemd/linger/other"])
        XCTAssertFalse(someoneElse.lingers)
    }

    func testOsReleaseValuesLoseTheirQuotes() {
        let values = LinuxDockerHost.osRelease("ID='debian'\nVERSION_ID=\"12\"\n# note\nNAME=\"a=b\"\nBROKEN\n")
        XCTAssertEqual(values, ["ID": "debian", "VERSION_ID": "12", "NAME": "a=b"])
    }

    func testAMissingOsReleaseIsNoKnownDistribution() async throws {
        let host = try await probe(shell(), release: nil)
        XCTAssertEqual(host.distribution, "")
        XCTAssertEqual(host.name, "this distribution")
    }

    // MARK: - The user

    func testGroupsComeFromTheDatabaseNotFromThisLogin() async throws {
        let shell = shell(groups: "me sudo docker")
        let host = try await probe(shell)
        XCTAssertTrue(host.isInDockerGroup)
        XCTAssertTrue(shell.calls.contains(["/usr/bin/id", "-nG", "me"]), "with a name, id reads the database")
    }

    func testAGroupThatOnlyContainsTheWordDockerDoesNotCount() async throws {
        let host = try await probe(shell(groups: "me docker-users"))
        XCTAssertFalse(host.isInDockerGroup)
    }

    func testUnderSudoTheUserIsTheOneWhoCalledIt() async throws {
        let shell = shell()
        let host = try await probe(shell, environment: ["SUDO_USER": "me"], isRoot: true)
        XCTAssertTrue(host.isRoot)
        XCTAssertEqual(host.user, "me")
        XCTAssertFalse(shell.calls.contains(["/usr/bin/id", "-un"]))
    }

    func testAPlainRootLoginHasNoUser() async throws {
        for environment in [[:], ["SUDO_USER": ""], ["SUDO_USER": "root"]] {
            let host = try await probe(shell(), environment: environment, isRoot: true)
            XCTAssertNil(host.user, "\(environment)")
            XCTAssertFalse(host.isInDockerGroup)
            XCTAssertFalse(host.lingers)
        }
    }

    func testAFailingIdStopsTheProbe() async {
        let shell = FakeShell()
        shell.failAll = "id: cannot find name for user ID 1000"
        do {
            _ = try await probe(shell)
            XCTFail("expected a throw")
        } catch { XCTAssertEqual(error as? RuntimeInstallerError, .unknownUser) }
    }

    func testAFailingGroupLookupIsNotReadAsNoGroup() async {
        let shell = FakeShell()
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "-un", ShellResult(exitCode: 0, stdout: "me\n", stderr: "")),
            ScriptedResponse(whenContains: "-nG", ShellResult(exitCode: 1, stdout: "", stderr: "id: no such user")),
        ]
        do {
            _ = try await probe(shell)
            XCTFail("expected a throw")
        } catch { XCTAssertEqual(error as? RuntimeInstallerError, .unknownUser) }
    }

    func testAHostWithoutIdStillGetsTheLinkWhereKinhinCannotInstall() async throws {
        let host = try await probe(FakeShell(), id: nil, release: "ID=nixos\nVERSION_ID=\"25.11\"\n")
        XCTAssertNil(host.user)
        guard case .stop(let text) = LinuxDockerPlan.make(for: host) else { return XCTFail("expected a stop") }
        XCTAssertTrue(text.contains(LinuxDockerPlan.instructionsURL), text)
    }

    func testOnUbuntuAMissingIdStopsTheProbe() async {
        do {
            _ = try await probe(shell(), id: nil)
            XCTFail("expected a throw")
        } catch { XCTAssertEqual(error as? RuntimeInstallerError, .unknownUser) }
    }

    // MARK: - The docker command

    func testDockerThatAnswersIsReady() async throws {
        let host = try await probe(shell(), docker: "/usr/bin/docker")
        XCTAssertEqual(host.docker, .ready)
    }

    func testPodmansStandInIsNotDocker() async throws {
        let shell = shell(dockerVersion: "podman version 4.9.3\n")
        let host = try await probe(shell, docker: "/usr/bin/docker")
        XCTAssertEqual(host.docker, .podman)
        XCTAssertFalse(shell.calls.contains { $0.contains("info") }, "its daemon is not asked")
    }

    func testARefusedSocketIsNoAccess() async throws {
        let refused = ShellResult(
            exitCode: 1, stdout: "",
            stderr: "permission denied while trying to connect to the docker API at unix:///var/run/docker.sock")
        let host = try await probe(shell(info: refused), docker: "/usr/bin/docker")
        XCTAssertEqual(host.docker, .noAccess)
    }

    func testAnSSHHostThatRefusesAKeyIsNotAGroupProblem() {
        let ssh = ShellResult(
            exitCode: 1, stdout: "", stderr: "error during connect: me@ci: Permission denied (publickey).")
        XCTAssertFalse(LinuxDockerHost.isAccessDenied(ssh))
    }

    func testADaemonThatIsDownIsNotAnswering() async throws {
        let down = ShellResult(
            exitCode: 1, stdout: "", stderr: "Cannot connect to the Docker daemon at unix:///var/run/docker.sock.")
        // `docker info` can also exit 0 with no server version.
        for info in [down, ShellResult(exitCode: 0, stdout: "\n", stderr: "")] {
            let host = try await probe(shell(info: info), docker: "/usr/bin/docker")
            XCTAssertEqual(host.docker, .notAnswering)
        }
    }
}
