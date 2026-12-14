import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// How `isolation:` shapes what the runtimes boot: cache layers, Softnet, container hardening.
final class IsolationRuntimeTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-iso-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)  // test scratch dir
    }

    private func layers(_ shell: ShellRunning) -> ToolchainCacheLayers {
        let base = root!
        return ToolchainCacheLayers(
            shell: shell, root: { base.appendingPathComponent("layers", isDirectory: true) },
            seed: { scope in base.appendingPathComponent("seed/\(scope ?? "all")", isDirectory: true) })
    }

    private func route(
        cache: Bool = true, scope: String? = "key", _ policy: IsolationPolicy = .standard
    ) -> RepoRoute {
        RepoRoute(
            repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, cacheMount: cache, cacheScope: scope,
            isolation: policy)
    }

    private var strict: IsolationPolicy { .make(.strict, explicit: true, origin: .fork) }

    // MARK: - Route

    func testCacheAccessNeedsTheProjectToAskAndThePolicyToAllow() {
        XCTAssertEqual(route(cache: false).cacheAccess, .off)
        XCTAssertEqual(route().cacheAccess, .seeded, "the default policy gives a private copy")
        XCTAssertEqual(route(strict).cacheAccess, .off, "strict never mounts the cache")
        XCTAssertEqual(route(.make(.off, explicit: true)).cacheAccess, .writable)
        XCTAssertEqual(route(cache: false, .make(.off, explicit: true)).cacheAccess, .off)
    }

    func testRouteFromConfigCarriesThePolicy() {
        let route = RepoRoute.from(config: .default, isolation: strict)
        XCTAssertEqual(route.isolation, strict)
        XCTAssertEqual(RepoRoute.from(config: .default).isolation, .standard)
    }

    // MARK: - Tart

    func testTartMountsAPrivateCloneInsteadOfTheSharedCache() async throws {
        let tart = FakeTart()
        let shell = FakeShell()
        let store = layers(shell)
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: store)
        try await runtime.provision(id: "kinhin-1", route: route())
        XCTAssertEqual(tart.runMounts, [[ToolchainCacheMount.tartDirectorySpec(host: store.layerURL(id: "kinhin-1"))]])
        XCTAssertEqual(shell.calls.first?.prefix(3), ["/bin/cp", "-c", "-R"])
        XCTAssertEqual(tart.runSoftnetRequired, [false])
    }

    func testTartWithTheCacheOffTouchesNothing() async throws {
        let tart = FakeTart()
        let shell = FakeShell()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: layers(shell))
        try await runtime.provision(id: "kinhin-1", route: route(cache: false))
        XCTAssertEqual(tart.runMounts, [[]])
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testStrictBootsBehindSoftnetWithoutTheCache() async throws {
        let tart = FakeTart()
        let shell = FakeShell()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: layers(shell))
        try await runtime.provision(id: "kinhin-1", route: route(strict))
        XCTAssertEqual(tart.runSoftnetRequired, [true])
        XCTAssertEqual(tart.runMounts, [[]], "a project's share_cache is ignored under strict")
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testStrictAlsoAppliesWhenRecoveringAStoppedVM() async throws {
        let tart = FakeTart()
        tart.vms["kinhin-1"] = TartVM(name: "kinhin-1", source: "img", status: "stopped")
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: layers(FakeShell()))
        try await runtime.provision(id: "kinhin-1", route: route(strict))
        XCTAssertEqual(tart.runSoftnetRequired, [true])
    }

    func testIsolationNoneMountsTheSharedCacheItself() async throws {
        let tart = FakeTart()
        let shell = FakeShell()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: layers(shell))
        try await runtime.provision(id: "kinhin-1", route: route(.make(.off, explicit: true)))
        XCTAssertEqual(tart.runMounts, [[ToolchainCacheMount.tartDirectorySpec(scope: "key")]])
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testTeardownDiscardsTheLayerAfterTheVMIsGone() async throws {
        let tart = FakeTart()
        let store = layers(FakeShell())
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: store)
        try await runtime.provision(id: "kinhin-1", route: route())
        try FileManager.default.createDirectory(at: store.layerURL(id: "kinhin-1"), withIntermediateDirectories: true)
        try await runtime.teardown(id: "kinhin-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.layerURL(id: "kinhin-1").path))
    }

    func testTeardownKeepsTheLayerWhenTheVMCouldNotBeDeleted() async throws {
        let tart = FakeTart()
        tart.failNext("delete", stderr: "disk busy")
        let store = layers(FakeShell())
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 }, cacheLayers: store)
        try FileManager.default.createDirectory(at: store.layerURL(id: "kinhin-1"), withIntermediateDirectories: true)
        do {
            try await runtime.teardown(id: "kinhin-1")
            XCTFail("a failed delete must surface")
        } catch {
            XCTAssertTrue(FileManager.default.fileExists(atPath: store.layerURL(id: "kinhin-1").path))
        }
    }

    func testTheRegistrationScriptSkipsCacheExportsWhenStrictDeniesTheCache() async throws {
        let runtime = TartRuntime(tart: FakeTart(), bootTimeout: { 300 }, cacheLayers: layers(FakeShell()))
        let forge = GitHubForge(
            credentials: .github(token: "t", scope: "acme/web"), labels: ["kinhin"], client: FakeGitHub())
        let toolchains = KinhinConfig.ToolchainsConfig(specs: ["node@22"])
        func script(_ policy: IsolationPolicy) async throws -> String {
            let route = RepoRoute(
                repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, cacheMount: true,
                toolchains: toolchains, cacheScope: "key", isolation: policy)
            return try await runtime.registrationScript(
                forge: forge, token: "RT", name: "kinhin-1", runnerCount: 1, route: route, labels: nil)
        }
        let strictScript = try await script(strict)
        let sharedScript = try await script(.standard)
        XCTAssertFalse(strictScript.contains("NPM_CONFIG_CACHE"))
        XCTAssertTrue(sharedScript.contains("NPM_CONFIG_CACHE"))
    }

    func testTartControllerRefusesToBootStrictWithoutSoftnet() async throws {
        try XCTSkipIf(Paths.findExecutable(named: "softnet", override: nil) != nil, "softnet is installed here")
        let controller = try TartController(configuredPath: "/usr/bin/true", shell: FakeShell(), softnet: false)
        do {
            try await controller.run(name: "kinhin-1", mounts: [], requireSoftnet: true)
            XCTFail("a strict VM must never boot on the shared network")
        } catch let error as TartError {
            XCTAssertTrue(error.localizedDescription.contains("softnet"), error.localizedDescription)
        }
    }

    // MARK: - Containers

    private func dockerRuntime(_ shell: FakeShell) -> DockerRuntime {
        var runtime = DockerRuntime(shell: shell, image: "img", cpus: 2, memoryGB: 4, binPath: "/usr/local/bin/docker")
        runtime.cacheLayers = layers(shell)
        return runtime
    }

    private func runArgv(_ shell: FakeShell, _ id: String) throws -> [String] {
        try XCTUnwrap(shell.calls.first { $0.contains("run") && $0.contains(id) })
    }

    func testAContainerGetsAPrivateCloneOfTheCache() async throws {
        let shell = FakeShell()
        let runtime = dockerRuntime(shell)
        try await runtime.provision(id: "kinhin-1", route: route())
        let layer = layers(shell).layerURL(id: "kinhin-1")
        XCTAssertTrue(try runArgv(shell, "kinhin-1").contains(ToolchainCacheMount.volumeSpec(host: layer.path)))
    }

    func testAStrictContainerDropsCapabilitiesAndHasNoCache() async throws {
        let shell = FakeShell()
        try await dockerRuntime(shell).provision(id: "kinhin-1", route: route(strict))
        let argv = try runArgv(shell, "kinhin-1")
        XCTAssertFalse(argv.contains("--volume"))
        let drop = try XCTUnwrap(argv.firstIndex(of: "--cap-drop"))
        XCTAssertEqual(argv[drop + 1], "ALL")
        XCTAssertTrue(argv.contains("no-new-privileges"))
        XCTAssertFalse(argv.contains("--read-only"), "no baked image takes a read-only root yet")
        XCTAssertLessThan(try XCTUnwrap(argv.firstIndex(of: "--cap-drop")), try XCTUnwrap(argv.firstIndex(of: "img")))
    }

    func testAContainerOutsideStrictIsNotHardened() async throws {
        let shell = FakeShell()
        try await dockerRuntime(shell).provision(id: "kinhin-1", route: route(cache: false))
        let argv = try runArgv(shell, "kinhin-1")
        XCTAssertFalse(argv.contains("--cap-drop"))
        XCTAssertFalse(argv.contains("no-new-privileges"))
    }

    func testAppleContainerHardensWithoutDockerOnlyFlags() async throws {
        let shell = FakeShell()
        var runtime = AppleContainerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4, binPath: "/usr/local/bin/container")
        runtime.cacheLayers = layers(shell)
        try await runtime.provision(id: "kinhin-1", route: route(strict))
        let argv = try runArgv(shell, "kinhin-1")
        XCTAssertTrue(argv.contains("--cap-drop"))
        XCTAssertFalse(argv.contains("--security-opt"))
    }

    func testDockerInsideTheContainerKeepsItsCapabilities() async throws {
        let shell = FakeShell()
        var runtime = AppleContainerRuntime(
            shell: shell, image: "img", cpus: 2, memoryGB: 4, docker: true, binPath: "/usr/local/bin/container")
        runtime.cacheLayers = layers(shell)
        try await runtime.provision(id: "kinhin-1", route: route(strict))
        XCTAssertFalse(try runArgv(shell, "kinhin-1").contains("--cap-drop"))
    }

    func testTeardownDiscardsAContainersLayer() async throws {
        let shell = FakeShell()
        let runtime = dockerRuntime(shell)
        let store = layers(shell)
        try FileManager.default.createDirectory(at: store.layerURL(id: "kinhin-1"), withIntermediateDirectories: true)
        try await runtime.teardown(id: "kinhin-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.layerURL(id: "kinhin-1").path))
    }

    // MARK: - ContainerHardening

    func testHardeningFlagsInOrder() {
        let hardening = ContainerHardening(readOnlyRoot: true, user: "runner", extraFlags: ["--x"])
        let args = hardening.arguments
        XCTAssertEqual(Array(args.prefix(2)), ["--cap-drop", "ALL"])
        XCTAssertEqual(args.filter { $0 == "--cap-add" }.count, ContainerHardening.keptCapabilities.count)
        XCTAssertTrue(args.contains("--read-only"))
        for path in ContainerHardening.scratchMounts {
            XCTAssertTrue(zip(args, args.dropFirst()).contains { $0 == "--tmpfs" && $1 == path })
        }
        XCTAssertEqual(Array(args.suffix(3)), ["--user", "runner", "--x"])
        XCTAssertEqual(ContainerHardening().arguments.contains("--read-only"), false)
        XCTAssertFalse(ContainerHardening(dropsCapabilities: false).arguments.contains("--cap-drop"))
    }

    func testHardeningResolution() {
        XCTAssertNil(
            ContainerHardening.resolve(policy: .standard, startsDocker: false, readOnlyRootSupported: true))
        XCTAssertNil(ContainerHardening.resolve(policy: strict, startsDocker: true, readOnlyRootSupported: true))
        let hardened = ContainerHardening.resolve(policy: strict, startsDocker: false, readOnlyRootSupported: true)
        XCTAssertEqual(hardened?.readOnlyRoot, true)
        XCTAssertEqual(
            ContainerHardening.resolve(policy: strict, startsDocker: false, readOnlyRootSupported: false)?.readOnlyRoot,
            false)
    }
}
