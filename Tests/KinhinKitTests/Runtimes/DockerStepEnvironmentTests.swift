import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A Bitbucket step in a Docker container on a Linux host (`DockerStepEnvironment`): the container a strict Docker runner
/// gets, the step's folders as bind mounts, its files handed back to the host's user after every command and once more
/// by a janitor, and nothing left afterwards.
final class DockerStepEnvironmentTests: XCTestCase {
    private static let bin = "/usr/bin/docker"
    private static let id = "kinhin-or-test"
    private var shell: FakeShell!
    private var streamed: FakeShell!

    override func setUp() {
        shell = FakeShell()
        shell.scriptedResponses = Self.answers(uname: "Linux")
        streamed = FakeShell()
    }

    static func answers(uname: String) -> [ScriptedResponse] {
        ScriptedResponse.guestFirewall + [
            ScriptedResponse(
                whenContainsAll: ["images", "--format"],
                ShellResult(exitCode: 0, stdout: "alpine:3\nbb-steps:latest\n", stderr: "")),
            ScriptedResponse(
                whenContainsAll: ["exec", "uname -s\n"], ShellResult(exitCode: 0, stdout: "\(uname)\n", stderr: "")),
        ]
    }

    static func environment(_ shell: FakeShell, streamed: FakeShell? = nil) -> DockerStepEnvironment {
        var runtime = DockerRuntime(shell: shell, image: "bb-steps", cpus: 3, memoryGB: 6, binPath: bin)
        runtime.isMacOSHost = false
        runtime.hostAddresses = { [HostAddresses.Interface(name: "eth0", address: "192.168.64.5", prefix: 24)] }
        var environment = DockerStepEnvironment(id: id, runtime: runtime, bootTimeout: 30)
        environment.imageWindow = .milliseconds(30)
        environment.interval = .milliseconds(5)
        environment.hostUID = 1000
        environment.hostGID = 1001
        if let streamed { environment.streaming = { _ in streamed } }
        return environment
    }

    private let shares = "/home/ci/.local/share/kinhin/outside-runners/kinhin-or-test/work"
    private var mounts: [StepMount] {
        ["build", "tmp"].map {
            StepMount(name: $0, hostPath: "\(shares)/\($0)", guestPath: "/Volumes/My Shared Files/\($0)")
        }
    }
    private let handle = StepEnvironmentHandle(address: "192.0.2.1", system: .linux)

    private func pairs(_ argv: [String]) -> [(String, String)] { Array(zip(argv, argv.dropFirst())) }

    private static let chown = [
        bin, "exec", "--user", "0", id, "chown", "-R", "-h", "1000:1001", "--", "/Volumes/My Shared Files/build",
        "/Volumes/My Shared Files/tmp",
    ]

    // MARK: - Start

    func testAStepGetsAStrictContainerWithItsFoldersAsBindMounts() async throws {
        let environment = Self.environment(shell)
        try await environment.prepare()
        let started = try await environment.start(mounts: mounts) { XCTAssertEqual($0, .linux) }
        XCTAssertEqual(started, handle)

        let argv = try XCTUnwrap(shell.calls.first { $0.contains("--detach") })
        XCTAssertEqual(Array(argv.prefix(3)), [Self.bin, "run", "--detach"])
        for (flag, value) in [
            ("--name", Self.id), ("--cpus", "3"), ("--memory", "6144M"), ("--cap-drop", "ALL"),
            ("--security-opt", "no-new-privileges"),
            ("--mount", "type=bind,source=\(shares)/build,target=/Volumes/My Shared Files/build"),
            ("--mount", "type=bind,source=\(shares)/tmp,target=/Volumes/My Shared Files/tmp"),
        ] {
            XCTAssertTrue(pairs(argv).contains { $0 == flag && $1 == value }, "\(flag) \(value)")
        }
        XCTAssertFalse(argv.contains("--volume"), "a missing source must fail, not be made as root")
        XCTAssertTrue(argv.contains("--rm"))
        // Nothing that widens a strict container: no sandbox capability, no privileges, only the kept capabilities.
        let added = pairs(argv).filter { $0.0 == "--cap-add" }.map(\.1)
        XCTAssertEqual(added, ContainerHardening.keptCapabilities)
        XCTAssertFalse(argv.contains("--privileged"))
        let own: Set<String> = ["--cap-add", "--mount"]
        XCTAssertEqual(StrictRefusal.wideningFlags(in: argv).filter { !own.contains($0) }, [])
        // Its firewall is loaded from outside and probed, then it is asked what it is, before the front end gets it.
        XCTAssertTrue(shell.calls.contains { $0.contains("container:\(Self.id)") && $0.contains("NET_ADMIN") })
        XCTAssertTrue(shell.calls.contains { $0.joined().contains(GuestFirewall.probeMarker) }, "probed")
        let uname = try XCTUnwrap(shell.calls.last)
        XCTAssertEqual(Array(uname.prefix(6)), [Self.bin, "exec", "-i", Self.id, "/bin/sh", "-s"])
        XCTAssertEqual(environment.mountCommands(for: .linux, root: "\"$shares\""), "", "bind mounts already")
        XCTAssertEqual(environment.kind, .docker)
        // The front end's paths, as for every Linux step, and the instance's own id as the container's name.
        XCTAssertEqual(OutsideRunnerLinuxGuest.guestPath(of: "build"), mounts[0].guestPath)
    }

    func testEachStartHasAnAddressOfItsOwnThatNoPacketReaches() async throws {
        let environment = Self.environment(shell)
        var seen: [String] = []
        for _ in 0..<3 { seen.append(try await environment.start(mounts: []) { _ in }.address) }
        XCTAssertEqual(seen, ["192.0.2.1", "192.0.2.2", "192.0.2.3"])
        XCTAssertTrue(seen.allSatisfy(TartController.isValidIPv4), "the runner hands it to sshpass")
    }

    func testAMountTheFlagCannotCarryIsRefusedBeforeAnythingStarts() async throws {
        for (host, guest) in [
            ("/a,readonly=false/build", "/Volumes/My Shared Files/build"),
            ("/a/build", "/Volumes/x,source=/etc"),
            ("relative/build", "/Volumes/My Shared Files/build"),
            ("/a/build", "Volumes/My Shared Files/build"),
            ("/a/\"build", "/b"),
            ("/a/'build", "/b"),
            ("/a/build\n--privileged", "/b"),
            ("/a/build\u{7F}", "/b"),
        ] {
            do {
                _ = try await Self.environment(shell).start(mounts: [
                    StepMount(name: "build", hostPath: host, guestPath: guest)
                ]) { _ in }
                XCTFail("\(host) → \(guest) was mounted")
            } catch is OutsideRunnerRequest.Refused {}
        }
        XCTAssertTrue(shell.calls.isEmpty, "\(shell.calls)")
    }

    func testAContainerThatIsNotLinuxIsRefused() async throws {
        shell.scriptedResponses = Self.answers(uname: "Darwin")
        do {
            _ = try await Self.environment(shell).start(mounts: []) { _ in XCTFail("admitted") }
            XCTFail("started")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("not Linux"), error.localizedDescription)
        }
    }

    func testAMissingImageFailsTheStepWithTheCommandThatMakesIt() async throws {
        shell.scriptedResponses = []
        do {
            try await Self.environment(shell).prepare()
            XCTFail("prepared")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("kinhin image prepare --docker"), "\(error)")
        }
    }

    // MARK: - Commands

    func testAfterEveryCommandTheFoldersGoBackToTheHostUserAndTheResultStands() async throws {
        let environment = Self.environment(shell, streamed: streamed)
        _ = try await environment.start(mounts: mounts) { _ in }
        let before = shell.calls.count
        streamed.defaultResult = ShellResult(exitCode: 4, stdout: "", stderr: "")
        let result = try await environment.exec("echo secret-free\n", in: handle, output: CollectedOutput(), timeout: 9)
        XCTAssertEqual(result.exitCode, 4, "the step's own status")
        XCTAssertEqual(
            streamed.calls, [[Self.bin, "exec", "-i", Self.id, "/bin/sh", "-s", "<stdin>", "echo secret-free\n"]])
        XCTAssertEqual(Array(shell.calls.dropFirst(before)), [Self.chown], "as root, no shell, links themselves")

        shell.defaultResult = ShellResult(exitCode: 0, stdout: "plain\n", stderr: "")
        let plain = try await environment.exec("true\n", in: handle, output: nil, timeout: 9)
        XCTAssertEqual(plain.stdout, "plain\n")
        XCTAssertEqual(shell.calls.last, Self.chown)
    }

    func testAFailedHandBackIsLoggedUnlessTheContainerIsGone() async throws {
        let environment = Self.environment(shell, streamed: streamed)
        _ = try await environment.start(mounts: mounts) { _ in }
        streamed.defaultResult = ShellResult(exitCode: 0, stdout: "", stderr: "")
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "chown", ShellResult(exitCode: 1, stdout: "", stderr: "chown: Operation not permitted"))
        ]
        let kept = try await environment.exec("true\n", in: handle, output: CollectedOutput(), timeout: 9)
        XCTAssertEqual(kept.exitCode, 0)

        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "chown",
                ShellResult(exitCode: 1, stdout: "", stderr: "Error response from daemon: No such container: x"))
        ]
        do {
            _ = try await environment.exec("true\n", in: handle, output: CollectedOutput(), timeout: 9)
            XCTFail("a gone container's files stay root's, and that ends the step")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("gone"), error.localizedDescription)
        }
    }

    func testWithoutMountsNothingIsHandedBack() async throws {
        let environment = Self.environment(shell)
        _ = try await environment.start(mounts: []) { _ in }
        let before = shell.calls.count
        _ = try await environment.exec("true\n", in: handle, output: nil, timeout: 9)
        XCTAssertEqual(shell.calls.count, before + 1, "the command alone")
    }

    // MARK: - Destroy

    func testDestroyStopsTheStepThenAJanitorHandsBackThenTheContainerGoes() async throws {
        let environment = Self.environment(shell)
        _ = try await environment.start(mounts: mounts) { _ in }
        let before = shell.calls.count
        try await environment.destroy(force: false)
        let calls = Array(shell.calls.dropFirst(before))
        XCTAssertEqual(calls.count, 3, "\(calls)")
        XCTAssertEqual(calls[0], [Self.bin, "kill", Self.id])
        let janitor = calls[1]
        XCTAssertEqual(
            Array(janitor.prefix(8)), [Self.bin, "run", "--rm", "--pull", "never", "--network", "none", "--cap-drop"])
        XCTAssertEqual(pairs(janitor).filter { $0.0 == "--cap-add" }.map(\.1), ["CHOWN", "DAC_OVERRIDE", "FOWNER"])
        XCTAssertTrue(pairs(janitor).contains { $0 == ("--security-opt", "no-new-privileges") })
        XCTAssertTrue(
            pairs(janitor).contains {
                $0 == ("--mount", "type=bind,source=\(shares)/build,target=/Volumes/My Shared Files/build")
            })
        XCTAssertFalse(janitor.contains(Self.id), "a throwaway container, not the step's")
        XCTAssertEqual(
            Array(janitor.suffix(8)),
            [
                "bb-steps", "chown", "-R", "-h", "1000:1001", "--", "/Volumes/My Shared Files/build",
                "/Volumes/My Shared Files/tmp",
            ])
        XCTAssertEqual(calls[2], [Self.bin, "rm", "--force", Self.id])

        // Again: nothing to hand back, and a container that is gone is success.
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContains: "rm",
                ShellResult(exitCode: 1, stdout: "", stderr: "Error response from daemon: No such container: x"))
        ]
        let again = shell.calls.count
        try await environment.destroy(force: true)
        XCTAssertEqual(Array(shell.calls.dropFirst(again)), [[Self.bin, "rm", "--force", Self.id]])
    }

    func testAFailedJanitorStillRemovesTheContainerAndIsThrown() async throws {
        let environment = Self.environment(shell)
        _ = try await environment.start(mounts: mounts) { _ in }
        shell.scriptedResponses = [
            ScriptedResponse(whenContains: "none", ShellResult(exitCode: 125, stdout: "", stderr: "no such image")),
            ScriptedResponse(
                whenContains: "kill",
                ShellResult(exitCode: 1, stdout: "", stderr: "Error response from daemon: container x is not running")),
        ]
        do {
            try await environment.destroy(force: false)
            XCTFail("a janitor that failed is not success")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("no such image"), error.localizedDescription)
        }
        XCTAssertEqual(shell.calls.last, [Self.bin, "rm", "--force", Self.id])
        // Tried again next time, since the folders may still be root's.
        shell.scriptedResponses = []
        try await environment.destroy(force: false)
        XCTAssertTrue(shell.calls.suffix(2).first?.contains("none") == true, "\(shell.calls.suffix(2))")
    }

    func testTheHelperMakesItFromItsSpecAsTheHostUser() async throws {
        let spec = OutsideRunner.Spec(
            id: Self.id, image: "bb-steps", cpu: 2, memoryMB: 4096, diskGB: nil, tartPath: nil, bootTimeout: 30,
            program: "/p", environment: .docker, containerPath: Self.bin, platform: "linux/amd64")
        let environment = try XCTUnwrap(try StepEnvironments.make(spec) { _ in FakeSSH() } as? DockerStepEnvironment)
        XCTAssertEqual(environment.runtime.bin, Self.bin)
        XCTAssertEqual(environment.runtime.image, "bb-steps")
        XCTAssertEqual(environment.runtime.platform, .amd64)
        XCTAssertEqual([environment.runtime.cpus, Int(environment.runtime.memoryBytes >> 30)], [2, 4])
        XCTAssertEqual(environment.hostUID, getuid())
        XCTAssertEqual(environment.hostGID, getgid())
    }
}
