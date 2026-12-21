import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `AppleContainerRuntime` for an instance whose runner stays on this Mac, and the pairing table that gates it.
final class AppleContainerOutsideInstanceTests: XCTestCase {
    private let outside = FakeOutsideRunners()
    private let shell = FakeShell()
    private let id = "kinhin-1717000000-0a1b2c3d"

    private func makeRuntime(served: Bool = true) -> AppleContainerRuntime {
        shell.scriptedResponses = AppleContainerStepEnvironmentTests.answers(uname: "Linux")
        var runtime = AppleContainerRuntime(
            shell: shell, image: "bb-steps", cpus: 3, memoryGB: 6, platform: .amd64,
            binPath: "/usr/local/bin/container", exists: { _ in true })
        runtime.outside = outside
        runtime.reserveDiskGB = 25
        runtime.diskGB = 40
        runtime.servesOutsideSteps = served
        return runtime
    }

    private func route() -> RepoRoute {
        RepoRoute(
            repo: "", image: "tahoe-base", ephemeral: true, bootTimeout: 42,
            isolation: IsolationPolicy.make(.strict, explicit: false), outsideRunner: true)
    }

    func testProvisionWritesAContainerSpecAndStartsNothing() async throws {
        let runtime = makeRuntime()
        try await runtime.provision(id: id, route: route())
        let ip = try await runtime.awaitReady(id: id, timeout: 1)
        XCTAssertNil(ip)
        XCTAssertFalse(shell.calls.contains { $0.contains("run") }, "\(shell.calls)")
        let spec = try XCTUnwrap(outside.specs[id])
        XCTAssertEqual(spec.environment, .appleContainer)
        XCTAssertEqual(spec.image, "bb-steps", "the pool's image, not the Tart one")
        XCTAssertEqual(
            [spec.cpu, spec.memoryMB, spec.diskGB, spec.reserveDiskGB, spec.bootTimeout], [3, 6144, 40, 25, 42])
        XCTAssertEqual(spec.platform, "linux/amd64")
        XCTAssertEqual(spec.containerPath, "/usr/local/bin/container")
        XCTAssertNil(spec.tartPath)
        // What the helper makes from it.
        let environment = try StepEnvironments.make(spec) { _ in FakeSSH() }
        XCTAssertEqual(environment.kind, .appleContainer)
        XCTAssertEqual((environment as? AppleContainerStepEnvironment)?.runtime.platform, .amd64)
        XCTAssertEqual(OutsideRunnerDiskLimit(spec, layout: try scratchLayout()).limit, 40 << 30)
    }

    private func scratchLayout() throws -> OutsideRunnerLayout {
        let scratch = try OutsideRunnerScratch()
        addTeardownBlock { scratch.remove() }
        return scratch.layout
    }

    func testProvisionNamesTheMissingContainerCLI() async throws {
        var runtime = AppleContainerRuntime(
            shell: shell, image: "bb-steps", cpus: 3, memoryGB: 6,
            binPath: "/missing/container", exists: { _ in false })
        runtime.outside = outside
        runtime.servesOutsideSteps = true
        do {
            try await runtime.provision(id: id, route: route())
            XCTFail("provisioned without the container CLI")
        } catch let error as TartError {
            XCTAssertEqual(
                error.localizedDescription,
                "\(id) keeps its runner outside the container: the Apple container CLI is not installed at "
                    + "'/missing/container': brew install container && container system start --enable-kernel-install")
            guard case .outsideRunnerContainerCLIMissing(let vm, let path) = error else {
                return XCTFail("expected the named missing-CLI error, got \(error)")
            }
            XCTAssertEqual(vm, id)
            XCTAssertEqual(path, "/missing/container")
        }
        XCTAssertTrue(outside.events.isEmpty)
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testWhileContainerStepsAreOffNothingIsWritten() async throws {
        do {
            try await makeRuntime(served: false).provision(id: id, route: route())
            XCTFail("provisioned")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("only once that has passed a live run"), "\(error)")
        }
        XCTAssertTrue(outside.events.isEmpty)
    }

    func testAPoolStrictRefusesAndAMissingImageOrRunnerAreNamedFirst() async throws {
        var docker = makeRuntime()
        docker = AppleContainerRuntime(
            shell: shell, image: "bb-steps", docker: true,
            binPath: "/usr/local/bin/container", exists: { _ in true })
        docker.outside = outside
        docker.servesOutsideSteps = true
        await assertFails(docker, "Docker inside the container")

        let runtime = makeRuntime()
        outside.missing = "the Bitbucket runner is not installed on this Mac: kinhin setup repair host-agent"
        await assertFails(runtime, "kinhin setup repair host-agent")
        outside.missing = nil
        shell.scriptedResponses = []
        await assertFails(runtime, "kinhin image prepare")
        XCTAssertTrue(outside.events.isEmpty)
    }

    private func assertFails(_ runtime: AppleContainerRuntime, _ expected: String, line: UInt = #line) async {
        do {
            try await runtime.provision(id: id, route: route())
            XCTFail("provisioned", line: line)
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(expected), error.localizedDescription, line: line)
        }
    }

    func testEachRuntimeListsOnlyItsOwnOutsideInstances() async throws {
        outside.seed("kinhin-vm-steps")
        outside.seed("kinhin-container-steps", environment: .appleContainer)
        let container = makeRuntime()
        let tart = TartRuntime(tart: FakeTart(), bootTimeout: { 30 }, outside: outside)
        let containerIDs = try await container.existingInstanceIDs()
        XCTAssertEqual(containerIDs, ["kinhin-container-steps"])
        let tartIDs = try await tart.existingInstanceIDs()
        XCTAssertEqual(tartIDs, ["kinhin-vm-steps"])
        XCTAssertTrue(container.isOutsideInstance("kinhin-container-steps"))
        XCTAssertFalse(container.isOutsideInstance("kinhin-vm-steps"))
        XCTAssertFalse(tart.isOutsideInstance("kinhin-container-steps"))
        let running = try await container.state(id: "kinhin-container-steps")
        XCTAssertEqual(running, .running)
        outside.crash("kinhin-container-steps")
        let stopped = try await container.state(id: "kinhin-container-steps")
        XCTAssertEqual(stopped, .stopped)
    }

    func testNoScriptRunsInItAndTeardownEndsTheHelperThenTheContainer() async throws {
        outside.seed(id, environment: .appleContainer)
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
        try await runtime.teardown(id: id)
        XCTAssertEqual(outside.events, ["stop:\(id)", "remove:\(id)"])
        XCTAssertTrue(shell.calls.contains { $0.prefix(4) == ["/usr/local/bin/container", "delete", "--force", id] })
    }

    // MARK: - The pairing table

    func testOnlyBitbucketOnMacOSTartVMsIsLiveTested() {
        XCTAssertEqual(StepPairings.liveTested, [.bitbucketMacOSTart])
        XCTAssertEqual(
            StepPairings.built, [.bitbucketMacOSTart, .bitbucketLinuxTart, .bitbucketAppleContainer])
        XCTAssertTrue(StepPairings.serves(.bitbucketMacOSTart, environment: [:]))
        XCTAssertFalse(StepPairings.serves(.bitbucketAppleContainer, environment: [:]))
        XCTAssertFalse(StepPairings.serves(.bitbucketLinuxTart, environment: [:]))
        XCTAssertFalse(StepPairings.serves(.atlassianTart, in: .appleContainer, environment: [:]))
        XCTAssertTrue(StepPairings.serves(.atlassianTart, in: .tartVM, environment: [:]))
        // Each switch turns on its own pairing, in a debug build only.
        let trial = [OutsideRunner.containerStepsTrial: "1"]
        #if DEBUG
            XCTAssertTrue(StepPairings.serves(.bitbucketAppleContainer, environment: trial))
        #else
            XCTAssertFalse(StepPairings.serves(.bitbucketAppleContainer, environment: trial))
        #endif
        XCTAssertFalse(StepPairings.serves(.bitbucketLinuxTart, environment: trial))
        XCTAssertFalse(
            StepPairings.serves(.bitbucketAppleContainer, environment: [OutsideRunner.containerStepsTrial: "0"]))
    }

    func testEveryKindIsMadeFromItsSpecAndAnEarlierSpecMeansTart() throws {
        let earlier = OutsideRunner.Spec(
            id: "kinhin-x", image: "tahoe-base", cpu: 4, memoryMB: 8192, diskGB: nil, tartPath: nil, bootTimeout: 30,
            program: "/p")
        XCTAssertEqual(StepEnvironments.kind(of: earlier), .tartVM)
        let decoded = try JSONDecoder().decode(
            OutsideRunner.Spec.self,
            from: Data(
                #"{"id":"kinhin-x","image":"i","cpu":1,"memoryMB":1024,"bootTimeout":3,"program":"/p"}"#.utf8))
        XCTAssertNil(decoded.environment)
        XCTAssertEqual(StepSystem(uname: "Linux\n"), .linux)
        XCTAssertEqual(StepSystem(uname: "Darwin"), .macOS)
        XCTAssertNil(StepSystem(uname: "FreeBSD"))
        XCTAssertEqual(StepEnvironmentKind.appleContainer.runtime, .appleContainer)
        XCTAssertEqual(StepEnvironmentKind.tartVM.runtime, .tart)
    }

    func testTheLiveRunnersReadTheKindFromTheSpecOnDisk() throws {
        let scratch = try OutsideRunnerScratch()
        defer { scratch.remove() }
        let live = LiveOutsideRunners(base: scratch.base)
        XCTAssertTrue(live.owns(scratch.spec.id, environment: .tartVM), "an earlier kinhin's spec")
        var spec = scratch.spec
        spec.environment = .appleContainer
        try OutsideRunner.prepare(spec, in: scratch.base)
        XCTAssertEqual(live.spec(of: spec.id)?.environment, .appleContainer)
        XCTAssertTrue(live.owns(spec.id, environment: .appleContainer))
        XCTAssertFalse(live.owns(spec.id, environment: .tartVM))
        XCTAssertFalse(live.owns("kinhin-none", environment: .tartVM))
    }
}
