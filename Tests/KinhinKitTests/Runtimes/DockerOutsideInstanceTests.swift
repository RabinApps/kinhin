import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `DockerRuntime` for an instance whose runner stays on a Linux host, each step in a fresh Docker container; the
/// pairing that gates it, and what the host needs for it.
final class DockerOutsideInstanceTests: XCTestCase {
    private let outside = FakeOutsideRunners()
    private let shell = FakeShell()
    private let id = "kinhin-1717000000-0a1b2c3d"

    private func makeRuntime(served: Bool = true, isMacOSHost: Bool = false, exists: Bool = true) -> DockerRuntime {
        shell.scriptedResponses = DockerStepEnvironmentTests.answers(uname: "Linux")
        var runtime = DockerRuntime(
            shell: shell, image: "bb-steps", cpus: 3, memoryGB: 6, platform: .amd64, binPath: "/usr/bin/docker",
            exists: { _ in exists })
        runtime.outside = outside
        runtime.reserveDiskGB = 25
        runtime.servesOutsideSteps = served
        runtime.isMacOSHost = isMacOSHost
        return runtime
    }

    private func route() -> RepoRoute {
        RepoRoute(
            repo: "", image: "tahoe-base", ephemeral: true, bootTimeout: 42,
            isolation: IsolationPolicy.make(.strict, explicit: false), outsideRunner: true)
    }

    func testOnALinuxHostProvisionWritesADockerSpecAndStartsNothing() async throws {
        let runtime = makeRuntime()
        try await runtime.provision(id: id, route: route())
        let ip = try await runtime.awaitReady(id: id, timeout: 1)
        XCTAssertNil(ip)
        XCTAssertFalse(shell.calls.contains { $0.contains("run") }, "\(shell.calls)")
        let spec = try XCTUnwrap(outside.specs[id])
        XCTAssertEqual(spec.environment, .docker)
        XCTAssertEqual(spec.image, "bb-steps", "the pool's image, not the Tart one")
        XCTAssertEqual([spec.cpu, spec.memoryMB, spec.reserveDiskGB, spec.bootTimeout], [3, 6144, 25, 42])
        XCTAssertNil(spec.diskGB)
        XCTAssertEqual(spec.platform, "linux/amd64")
        XCTAssertEqual(spec.containerPath, "/usr/bin/docker")
        XCTAssertNil(spec.tartPath)
        // What the helper makes from it.
        let environment = try StepEnvironments.make(spec) { _ in FakeSSH() }
        XCTAssertEqual(environment.kind, .docker)
        XCTAssertEqual((environment as? DockerStepEnvironment)?.runtime.platform, .amd64)
    }

    func testOnMacOSItIsRefusedEvenWhenServed() async throws {
        await assertFails(makeRuntime(isMacOSHost: true), "only on a Linux host")
        XCTAssertTrue(outside.events.isEmpty)
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testWhileDockerStepsAreOffNothingIsWritten() async throws {
        await assertFails(makeRuntime(served: false), "only once that has passed a live run")
        XCTAssertTrue(outside.events.isEmpty)
    }

    func testAMissingCLIOrPrerequisiteOrImageIsNamedFirst() async throws {
        await assertFails(makeRuntime(exists: false), "kinhin setup repair docker")
        let runtime = makeRuntime()
        outside.missing =
            "bwrap, for the Bitbucket runner's sandbox, is not installed: sudo apt-get install -y bubblewrap"
        await assertFails(runtime, "sudo apt-get install -y bubblewrap")
        outside.missing = nil
        shell.scriptedResponses = []
        await assertFails(runtime, "kinhin image prepare --docker")
        XCTAssertTrue(outside.events.isEmpty)
    }

    private func assertFails(_ runtime: DockerRuntime, _ expected: String, line: UInt = #line) async {
        do {
            try await runtime.provision(id: id, route: route())
            XCTFail("provisioned", line: line)
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(expected), error.localizedDescription, line: line)
        }
    }

    func testEachRuntimeListsOnlyItsOwnOutsideInstances() async throws {
        outside.seed("kinhin-vm-steps")
        outside.seed("kinhin-docker-steps", environment: .docker)
        let docker = makeRuntime()
        let ids = try await docker.existingInstanceIDs()
        XCTAssertEqual(ids, ["kinhin-docker-steps"])
        XCTAssertTrue(docker.isOutsideInstance("kinhin-docker-steps"))
        XCTAssertFalse(docker.isOutsideInstance("kinhin-vm-steps"))
        let tart = TartRuntime(tart: FakeTart(), bootTimeout: { 30 }, outside: outside)
        XCTAssertFalse(tart.isOutsideInstance("kinhin-docker-steps"))
        let running = try await docker.state(id: "kinhin-docker-steps")
        XCTAssertEqual(running, .running)
        outside.crash("kinhin-docker-steps")
        let stopped = try await docker.state(id: "kinhin-docker-steps")
        XCTAssertEqual(stopped, .stopped)
    }

    func testNoScriptRunsInItAndTeardownEndsTheHelperThenTheContainer() async throws {
        outside.seed(id, environment: .docker)
        let runtime = makeRuntime()
        do {
            _ = try await runtime.execRegistration(id, ip: nil, "echo", timeout: 5)
            XCTFail("a script ran")
        } catch {}
        do {
            _ = try await runtime.registrationScript(
                forge: FakeGitea(), token: "t", runnerTokens: [:], name: id, runnerCount: 1, route: route(),
                labels: nil)
            XCTFail("a script was made")
        } catch {}
        do {
            try await runtime.streamExec(id, ip: nil, "echo", timeout: 5) { _ in }
            XCTFail("a script streamed")
        } catch {}
        try await runtime.teardown(id: id)
        XCTAssertEqual(outside.events, ["stop:\(id)", "remove:\(id)"])
        XCTAssertTrue(shell.calls.contains { $0.prefix(4) == ["/usr/bin/docker", "rm", "--force", id] })
    }

    // MARK: - The pairing

    func testDockerStepsWaitForALiveRunBehindTheirSwitch() {
        XCTAssertEqual(StepPairing.bitbucketDocker, StepPairing(.atlassianTart, .docker, .linux))
        XCTAssertFalse(StepPairings.liveTested.contains(.bitbucketDocker))
        XCTAssertEqual(StepPairings.trialSwitches, [.bitbucketDocker: "KINHIN_TRIAL_BITBUCKET_DOCKER"])
        XCTAssertTrue(StepPairings.built.contains(.bitbucketDocker))
        XCTAssertFalse(StepPairings.serves(.bitbucketDocker, environment: [:]))
        XCTAssertFalse(StepPairings.serves(.bitbucketDocker, environment: ["KINHIN_TRIAL_BITBUCKET_DOCKER": "0"]))
        #if DEBUG
            XCTAssertTrue(StepPairings.serves(.bitbucketDocker, environment: ["KINHIN_TRIAL_BITBUCKET_DOCKER": "1"]))
            XCTAssertTrue(
                StepPairings.serves(.atlassianTart, in: .docker, environment: ["KINHIN_TRIAL_BITBUCKET_DOCKER": "1"]))
        #endif
        XCTAssertEqual(StepEnvironmentKind.docker.runtime, .docker)
        XCTAssertEqual(StepEnvironmentKind.docker.systems, [.linux])
        XCTAssertEqual(StepEnvironmentKind.docker.displayName, "Docker container")
        XCTAssertEqual(StepEnvironmentKind(rawValue: "docker"), .docker)
    }

    // MARK: - What the host needs

    private func live(missing: Set<String> = [], files: [String: String] = LinuxFiles.ready) -> LiveOutsideRunners {
        var live = LiveOutsideRunners(
            agentDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("none-\(UUID().uuidString)"),
            findExecutable: { name, _ in missing.contains(name) ? nil : "/usr/bin/\(name)" })
        live.readFile = { files[$0] }
        return live
    }

    private enum LinuxFiles {
        static let ready = [
            "/etc/fuse.conf": "# mount_max = 1000\nuser_allow_other\n",
            "/sys/kernel/security/lsm": "lockdown,capability,landlock,yama,apparmor\n",
        ]
    }

    func testEachMissingPrerequisiteIsNamedWithItsRepairInOrder() throws {
        let cases: [(Set<String>, String)] = [
            (["docker", "bwrap"], "kinhin setup repair docker"),
            (["bwrap", "socat"], "sudo apt-get install -y bubblewrap"),
            (["socat"], "sudo apt-get install -y socat"),
            (["fuse2fs"], "sudo apt-get install -y fuse2fs"),
            (["fusermount3"], "sudo apt-get install -y fuse3"),
        ]
        for (missing, repair) in cases {
            let named = try XCTUnwrap(live(missing: missing).missingDockerPrerequisite(), "\(missing)")
            XCTAssertTrue(named.contains(repair), named)
        }
        var files = LinuxFiles.ready
        files["/etc/fuse.conf"] = "# user_allow_other\n"
        XCTAssertTrue(live(files: files).missingDockerPrerequisite()?.contains("user_allow_other") == true)
        files = LinuxFiles.ready
        files["/sys/kernel/security/lsm"] = "lockdown,capability,yama,apparmor\n"
        XCTAssertTrue(live(files: files).missingDockerPrerequisite()?.contains("Landlock") == true)
        // All there: the runner package, last.
        let agent = try XCTUnwrap(live().missingDockerPrerequisite())
        XCTAssertTrue(agent.contains("kinhin setup repair host-agent"), agent)
    }

    func testTheFuseAndLandlockReadsTakeOnlyARealSetting() {
        XCTAssertTrue(LiveOutsideRunners.allowsOtherUsers(fuseConf: "user_allow_other"))
        XCTAssertTrue(LiveOutsideRunners.allowsOtherUsers(fuseConf: "  user_allow_other  # for kinhin\n"))
        XCTAssertFalse(LiveOutsideRunners.allowsOtherUsers(fuseConf: "#user_allow_other\n"))
        XCTAssertFalse(LiveOutsideRunners.allowsOtherUsers(fuseConf: "user_allow_others\n"))
        XCTAssertFalse(LiveOutsideRunners.allowsOtherUsers(fuseConf: nil))
        XCTAssertTrue(LiveOutsideRunners.enablesLandlock(lsm: "capability,landlock\n"))
        XCTAssertFalse(LiveOutsideRunners.enablesLandlock(lsm: "capability,landlockx"))
        XCTAssertFalse(LiveOutsideRunners.enablesLandlock(lsm: nil))
    }
}
