import Foundation
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A Bitbucket step in an Apple container (`AppleContainerStepEnvironment`): the container a strict runner gets, the
/// step's folders where Atlassian's runner looks, commands over `container exec`, and nothing left afterwards.
final class AppleContainerStepEnvironmentTests: XCTestCase {
    private static let bin = "/usr/local/bin/container"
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
                whenContainsAll: ["image", "list", "--quiet"],
                ShellResult(exitCode: 0, stdout: "alpine:3\nbb-steps:latest\n", stderr: "")),
            ScriptedResponse(
                whenContainsAll: ["exec", "uname -s\n"], ShellResult(exitCode: 0, stdout: "\(uname)\n", stderr: "")),
        ]
    }

    static func environment(_ shell: FakeShell, streamed: FakeShell? = nil, id: String = "kinhin-or-test")
        -> AppleContainerStepEnvironment
    {
        var runtime = AppleContainerRuntime(
            shell: shell, image: "bb-steps", cpus: 3, memoryGB: 6, binPath: bin)
        runtime.hostAddresses = { [HostAddresses.Interface(name: "en0", address: "192.168.64.5", prefix: 24)] }
        var environment = AppleContainerStepEnvironment(id: id, runtime: runtime, bootTimeout: 30)
        environment.imageWindow = .milliseconds(30)
        environment.interval = .milliseconds(5)
        if let streamed { environment.streaming = { _ in streamed } }
        return environment
    }

    private let shares = "/tmp/kinhin or tests/work"
    private var mounts: [StepMount] {
        ["build", "tmp"].map {
            StepMount(name: $0, hostPath: "\(shares)/\($0)", guestPath: "/Volumes/My Shared Files/\($0)")
        }
    }

    private func runArgv() throws -> [String] {
        try XCTUnwrap(shell.calls.first { $0.contains("--detach") })
    }

    func testAStepGetsAStrictContainerWithItsFoldersWhereTheRunnerLooks() async throws {
        let environment = Self.environment(shell)
        try await environment.prepare()
        let handle = try await environment.start(mounts: mounts) { XCTAssertEqual($0, .linux) }
        XCTAssertEqual(handle, StepEnvironmentHandle(address: "192.0.2.1", system: .linux))

        let argv = try runArgv()
        XCTAssertEqual(Array(argv.prefix(3)), [Self.bin, "run", "--detach"])
        for (flag, value) in [
            ("--name", "kinhin-or-test"), ("--cpus", "3"), ("--memory", "6144M"), ("--cap-drop", "ALL"),
            ("--volume", "\(shares)/build:/Volumes/My Shared Files/build"),
            ("--volume", "\(shares)/tmp:/Volumes/My Shared Files/tmp"),
            ("--network", ContainerNetworks.name(for: "kinhin-or-test")),
        ] {
            XCTAssertTrue(zip(argv, argv.dropFirst()).contains { $0 == flag && $1 == value }, "\(flag) \(value)")
        }
        XCTAssertTrue(argv.contains("--init-image"), "the strict firewall")
        XCTAssertTrue(argv.contains("--rm"))
        // Nothing that widens a strict container: no Docker, no sandbox capability, no pool flags.
        XCTAssertFalse(zip(argv, argv.dropFirst()).contains { $0 == "--cap-add" && ["ALL", "SYS_ADMIN"].contains($1) })
        // kinhin's own: the kept capabilities, the step's folders, its network and its firewall.
        let own: Set<String> = ["--cap-add", "--volume", "--network", "--init-image", "--kernel-arg"]
        XCTAssertEqual(StrictRefusal.wideningFlags(in: argv).filter { !own.contains($0) }, [])
        // Probed by the firewall, then asked what it is, before the front end gets it.
        let uname = try XCTUnwrap(shell.calls.last)
        XCTAssertEqual(Array(uname.prefix(6)), [Self.bin, "exec", "-i", "kinhin-or-test", "/bin/sh", "-s"])
        XCTAssertTrue(shell.calls.contains { $0.joined().contains(GuestFirewall.probeMarker) }, "probed")
        XCTAssertEqual(
            environment.mountCommands(for: .linux, root: "\"$shares\""), "", "bind mounts need nothing in the guest")
    }

    func testEachStartHasAnAddressOfItsOwnThatNoPacketReaches() async throws {
        let environment = Self.environment(shell)
        var seen: [String] = []
        for _ in 0..<3 { seen.append(try await environment.start(mounts: []) { _ in }.address) }
        XCTAssertEqual(seen, ["192.0.2.1", "192.0.2.2", "192.0.2.3"])
        XCTAssertEqual(AppleContainerStepEnvironment.address(255), "192.0.2.1")
        XCTAssertTrue(seen.allSatisfy(TartController.isValidIPv4), "the runner hands it to sshpass")
    }

    func testARefusedSystemEndsTheStartBeforeAnythingRunsInIt() async throws {
        let environment = Self.environment(shell)
        struct No: Error {}
        do {
            _ = try await environment.start(mounts: mounts) { _ in throw No() }
            XCTFail("started")
        } catch is No {}
        let execs = shell.calls.filter { $0.contains("exec") && $0.contains("-i") }
        XCTAssertEqual(execs.count, 1, "only uname: \(execs)")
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

    func testAMountTheVolumeFlagCannotCarryIsRefusedBeforeAnythingStarts() async throws {
        for mount in [
            StepMount(name: "build", hostPath: "/a:b/build", guestPath: "/Volumes/My Shared Files/build"),
            StepMount(name: "build", hostPath: "/a/build", guestPath: "/Volumes/x:/etc"),
            StepMount(name: "build", hostPath: "relative/build", guestPath: "/Volumes/My Shared Files/build"),
            StepMount(name: "build", hostPath: "/a/build\n--privileged", guestPath: "/b"),
        ] {
            do {
                _ = try await Self.environment(shell).start(mounts: [mount]) { _ in }
                XCTFail("\(mount) was mounted")
            } catch {}
        }
        XCTAssertFalse(shell.calls.contains { $0.contains("--detach") })
    }

    func testACommandGoesOverStdinAndItsOutputStreams() async throws {
        let environment = Self.environment(shell, streamed: streamed)
        let handle = StepEnvironmentHandle(address: "192.0.2.1", system: .linux)
        streamed.defaultResult = ShellResult(exitCode: 4, stdout: "", stderr: "")
        let result = try await environment.exec("echo secret-free\n", in: handle, output: CollectedOutput(), timeout: 9)
        XCTAssertEqual(result.exitCode, 4)
        XCTAssertEqual(
            streamed.calls,
            [[Self.bin, "exec", "-i", "kinhin-or-test", "/bin/sh", "-s", "<stdin>", "echo secret-free\n"]])
        XCTAssertTrue(shell.calls.isEmpty, "a streamed command does not go through the plain shell")
    }

    func testDestroyDeletesTheContainerAndItsNetwork() async throws {
        let name = ContainerNetworks.name(for: "kinhin-or-test")
        shell.scriptedResponses = [
            ScriptedResponse(
                whenContainsAll: ["network", "list"],
                ShellResult(
                    exitCode: 0,
                    stdout:
                        #"[{"id":"\#(name)","configuration":{"labels":{"\#(ContainerNetworks.instanceLabel)":"kinhin-or-test"}}}]"#,
                    stderr: ""))
        ]
        try await Self.environment(shell).destroy(force: false)
        XCTAssertEqual(shell.calls.first, [Self.bin, "delete", "--force", "kinhin-or-test"])
        XCTAssertTrue(shell.calls.contains { $0.contains("network") && $0.contains("list") }, "\(shell.calls)")
    }

    func testAMissingImageFailsTheStepWithTheCommandThatMakesIt() async throws {
        shell.scriptedResponses = []
        do {
            try await Self.environment(shell).prepare()
            XCTFail("prepared")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("kinhin image prepare"), error.localizedDescription)
        }
    }
}
