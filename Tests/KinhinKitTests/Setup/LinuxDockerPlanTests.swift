import Synchronization
import XCTest

@testable import KinhinKit

/// What `kinhin setup repair docker` would do on each kind of Linux host, and how it runs the commands.
final class LinuxDockerPlanTests: XCTestCase {
    private func host(
        docker: LinuxDockerHost.Docker = .missing, distribution: String = "ubuntu", version: String = "24.04",
        name: String = "Ubuntu 24.04.3 LTS"
    ) -> LinuxDockerHost {
        LinuxDockerHost(docker: docker, distribution: distribution, version: version, name: name, user: "me")
    }

    private func steps(
        _ host: LinuxDockerHost, file: StaticString = #filePath, line: UInt = #line
    ) throws -> LinuxDockerPlan.Steps {
        guard case .run(let steps) = LinuxDockerPlan.make(for: host) else {
            XCTFail("expected commands, got \(LinuxDockerPlan.make(for: host))", file: file, line: line)
            throw CancellationError()
        }
        return steps
    }

    private func reason(
        _ host: LinuxDockerHost, file: StaticString = #filePath, line: UInt = #line
    ) throws -> String {
        guard case .stop(let why) = LinuxDockerPlan.make(for: host) else {
            XCTFail("expected a refusal, got \(LinuxDockerPlan.make(for: host))", file: file, line: line)
            throw CancellationError()
        }
        return why
    }

    // MARK: - Installing

    func testUbuntuInstallsItsOwnPackagesAndAddsTheUser() throws {
        for version in ["22.04", "24.04", "26.04"] {
            let steps = try steps(host(version: version))
            XCTAssertEqual(
                steps.commands,
                [
                    ["sudo", "apt-get", "update"],
                    ["sudo", "apt-get", "install", "-y", "--no-remove", "docker.io", "docker-buildx"],
                    ["sudo", "usermod", "-aG", "docker", "me"],
                ], version)
            XCTAssertEqual(steps.notes.count, 1)
            XCTAssertTrue(steps.notes[0].contains("like root"), "says what the docker group can do")
        }
    }

    func testRootNeedsNoSudo() throws {
        var root = host()
        root.isRoot = true
        XCTAssertEqual(try steps(root).commands.map(\.first), ["apt-get", "apt-get", "usermod"])
    }

    func testAPlainRootLoginAddsNobodyToTheGroup() throws {
        var root = host()
        root.isRoot = true
        root.user = nil
        let steps = try steps(root)
        XCTAssertEqual(steps.commands.map(\.first), ["apt-get", "apt-get"])
        XCTAssertFalse(steps.notes.contains { $0.contains("docker group") })
        XCTAssertTrue(steps.afterwards.contains("Only root"), steps.afterwards)
    }

    func testAUserAlreadyInTheGroupIsNotAddedAgain() throws {
        var member = host()
        member.isInDockerGroup = true
        let steps = try steps(member)
        XCTAssertFalse(steps.commands.contains { $0.contains("usermod") })
        XCTAssertEqual(steps.notes, [])
    }

    func testOtherDistributionsGetTheLinkAndNoCommands() throws {
        let others = [
            host(distribution: "debian", version: "12", name: "Debian GNU/Linux 12 (bookworm)"),
            host(distribution: "linuxmint", version: "22.1", name: "Linux Mint 22.1"),
            host(version: "24.10", name: "Ubuntu 24.10"),
            host(distribution: "", version: "", name: "this distribution"),
        ]
        for other in others {
            let why = try reason(other)
            XCTAssertTrue(why.contains(other.name), why)
            XCTAssertTrue(why.contains(LinuxDockerPlan.instructionsURL), why)
            XCTAssertTrue(why.contains("docker group"), why)
        }
    }

    func testWithoutSystemdNothingIsInstalled() throws {
        var bare = host()
        bare.hasSystemd = false
        XCTAssertTrue(try reason(bare).contains("systemd"))
        bare.isWSL = true
        let why = try reason(bare)
        XCTAssertTrue(why.contains("systemd=true"), why)
        XCTAssertTrue(why.contains("wsl --shutdown"), why)
    }

    func testWSLWarnsAboutDockerDesktopFirst() throws {
        var wsl = host()
        wsl.isWSL = true
        let steps = try steps(wsl)
        XCTAssertTrue(steps.notes.first?.contains("Docker Desktop on Windows") ?? false, "\(steps.notes)")
        XCTAssertEqual(steps.commands.count, 3)
    }

    // MARK: - Docker is there already

    func testWorkingDockerNeedsNothing() {
        XCTAssertEqual(LinuxDockerPlan.make(for: host(docker: .ready)), .ready)
        XCTAssertEqual(
            LinuxDockerPlan.make(for: host(docker: .ready, distribution: "fedora", version: "45")), .ready,
            "on any distribution")
    }

    func testUnderSudoRootsAccessDoesNotCountForTheUser() throws {
        var host = host(docker: .ready)
        host.isRoot = true
        XCTAssertEqual(try steps(host).commands, [["usermod", "-aG", "docker", "me"]])
        host.isInDockerGroup = true
        XCTAssertEqual(LinuxDockerPlan.make(for: host), .ready)
        host.isInDockerGroup = false
        host.user = nil
        XCTAssertEqual(LinuxDockerPlan.make(for: host), .ready, "a plain root login runs kinhin itself")
    }

    func testPodmanIsLeftAlone() throws {
        let why = try reason(host(docker: .podman))
        XCTAssertTrue(why.contains("Podman"), why)
        XCTAssertTrue(why.contains("Nothing was changed"), why)
    }

    func testAStoppedDaemonIsTheUsersToStart() throws {
        let why = try reason(host(docker: .notAnswering))
        XCTAssertTrue(why.contains("sudo systemctl start docker"), why)
        XCTAssertFalse(why.contains("WSL"), why)
        var wsl = host(docker: .notAnswering)
        wsl.isWSL = true
        XCTAssertTrue(try reason(wsl).contains("WSL Integration"))
    }

    func testWithoutAccessOnlyTheGroupStepRuns() throws {
        // Not only on Ubuntu: nothing is installed here.
        for distribution in ["ubuntu", "debian"] {
            let steps = try steps(host(docker: .noAccess, distribution: distribution, version: "12"))
            XCTAssertEqual(steps.commands, [["sudo", "usermod", "-aG", "docker", "me"]])
            XCTAssertTrue(steps.notes.contains { $0.contains("like root") })
        }
    }

    func testAMemberWithoutAccessOnlyNeedsANewLogin() throws {
        var member = host(docker: .noAccess)
        member.isInDockerGroup = true
        XCTAssertTrue(try reason(member).contains("Log out"))
    }

    func testRootThatDockerRefusesGetsNoCommands() throws {
        var root = host(docker: .noAccess)
        root.isRoot = true
        root.user = nil
        XCTAssertTrue(try reason(root).contains("refuses root"))
    }

    // MARK: - The new login

    func testAfterwardsSaysHowTheGroupTakesEffect() throws {
        let plain = host()
        XCTAssertTrue(try steps(plain).afterwards.contains("Log out of every session"))
        var lingering = host()
        lingering.lingers = true
        XCTAssertTrue(try steps(lingering).afterwards.contains("Restart this machine"))
        XCTAssertFalse(try steps(lingering).afterwards.contains("Log out of every session"))
        var wsl = host()
        wsl.isWSL = true
        XCTAssertTrue(try steps(wsl).afterwards.contains("wsl --shutdown"))
        for host in [plain, lingering, wsl] {
            let text = try steps(host).afterwards
            XCTAssertTrue(text.contains("Restarting only the kinhin service is not enough"), text)
        }
    }

    // MARK: - Running the commands

    /// Records each command and answers with the queued statuses, then 0.
    private final class FakeTerminal: TerminalCommandRunning, Sendable {
        private let state: Mutex<(calls: [[String]], statuses: [Int32])>

        init(statuses: [Int32] = []) { state = Mutex((calls: [], statuses: statuses)) }

        var calls: [[String]] { state.withLock { $0.calls } }

        func run(_ argv: [String]) throws -> Int32 {
            state.withLock { state in
                state.calls.append(argv)
                return state.statuses.isEmpty ? 0 : state.statuses.removeFirst()
            }
        }
    }

    func testCommandsRunInOrderWithAnAbsolutePath() throws {
        let terminal = FakeTerminal()
        try steps(host()).run(interactive: true, terminal: terminal, find: { "/usr/bin/\($0)" })
        XCTAssertEqual(
            terminal.calls,
            [
                ["/usr/bin/sudo", "apt-get", "update"],
                ["/usr/bin/sudo", "apt-get", "install", "-y", "--no-remove", "docker.io", "docker-buildx"],
                ["/usr/bin/sudo", "usermod", "-aG", "docker", "me"],
            ])
    }

    func testWithoutATerminalSudoNeverWaitsForAPassword() throws {
        let terminal = FakeTerminal()
        try steps(host()).run(interactive: false, terminal: terminal, find: { "/usr/bin/\($0)" })
        XCTAssertEqual(terminal.calls.count, 3)
        for call in terminal.calls { XCTAssertEqual(Array(call.prefix(2)), ["/usr/bin/sudo", "-n"]) }
        var root = host()
        root.isRoot = true
        let rootTerminal = FakeTerminal()
        try steps(root).run(interactive: false, terminal: rootTerminal, find: { "/usr/bin/\($0)" })
        XCTAssertFalse(rootTerminal.calls.contains { $0.contains("-n") }, "only sudo takes -n")
    }

    func testTheFirstFailureStopsTheRest() throws {
        let terminal = FakeTerminal(statuses: [0, 100])
        XCTAssertThrowsError(
            try steps(host()).run(interactive: true, terminal: terminal, find: { "/usr/bin/\($0)" })
        ) {
            XCTAssertEqual(
                $0 as? RuntimeInstallerError,
                .commandFailed(
                    command: "sudo apt-get install -y --no-remove docker.io docker-buildx", output: "exit status 100"))
        }
        XCTAssertEqual(terminal.calls.count, 2, "the user is not added to the group")
    }

    func testAHostWithoutSudoRunsNothing() throws {
        let terminal = FakeTerminal()
        XCTAssertThrowsError(try steps(host()).run(interactive: true, terminal: terminal, find: { _ in nil })) {
            XCTAssertTrue($0.localizedDescription.contains("sudo was not found"), $0.localizedDescription)
        }
        XCTAssertEqual(terminal.calls, [])
    }
}
