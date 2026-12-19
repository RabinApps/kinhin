import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The shared toolchain cache belongs to one repository. Two that declare the same toolchains used to get one image key,
/// and so one directory: a job of the first could plant a Gradle init script that the second's jobs and bakes ran.
final class ProjectCacheScopeTests: XCTestCase {
    private var dir: URL!
    private let toolchains = KinhinConfig.ToolchainsConfig(specs: ["java@temurin-21"])

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-scope-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)  // test temp dir
    }

    /// Bakes an image for each repository and gives each a running VM; returns the engine and the scope each bake got.
    private func fleet(
        _ repositories: [String], servers: [String]? = nil, isolation: IsolationMode
    ) async throws -> (engine: FleetEngine, baked: [String?]) {
        let tart = FakeTart()
        let scopes = Locked<[String?]>([])
        var dependencies = FleetEngine.Dependencies()
        let images = ProjectImageStore(directory: dir)
        dependencies.projectImageStore = images
        dependencies.projectBake = { options in
            XCTAssertTrue(options.shareCache)
            scopes.withLock { $0.append(options.cacheScope) }
            tart.vms[options.target] = TartVM(name: options.target, source: "local", status: "stopped")
        }
        let store = makeTestStore()
        let engine = FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: tart, store: store, ssh: FakeSSH(), host: testHost,
            dependencies: dependencies)
        let projects = [KinhinConfig.ProjectConfig(pattern: "acme/*", toolchains: toolchains, shareCache: true)]
        for (index, repository) in repositories.enumerated() {
            let resolution = ProjectToolchainResolver.resolve(
                repository: repository, server: servers?[index] ?? "github", projects: projects, repoFile: nil)
            _ = try await engine.projectImages.request(
                toolchains: XCTUnwrap(resolution.toolchains), cacheRepository: resolution.cacheRepository)
            await engine.projectImages.waitForBakes()
            let ready = try await engine.projectImages.request(
                toolchains: toolchains, cacheRepository: resolution.cacheRepository)
            guard case .ready(let image) = ready else {
                XCTFail("\(ready)")
                continue
            }
            var record = VMRecord(id: "kinhin-\(index)", phase: .ready)
            record.image = image
            record.isolation = isolation.rawValue
            store.upsert(record)
        }
        return (engine, scopes.withLock { $0 })
    }

    func testRepositoriesWithEqualToolchainsGetTheirOwnCache() async throws {
        let (engine, baked) = try await fleet(["acme/api", "acme/web", "Acme/API"], isolation: .shared)
        let routes = (0..<3).map { engine.route(forRecord: "kinhin-\($0)") }
        XCTAssertEqual(routes.map(\.cacheAccess), [.seeded, .seeded, .seeded])
        XCTAssertNotNil(routes[0].cacheScope)
        XCTAssertNotEqual(routes[0].cacheScope, routes[1].cacheScope)
        XCTAssertNotEqual(routes[0].image, routes[1].image, "the bake reads the cache")
        XCTAssertEqual(routes[0].cacheScope, routes[2].cacheScope, "case does not make another repository")
        XCTAssertEqual(baked, [routes[0].cacheScope, routes[1].cacheScope], "the bake fills the directory jobs read")
    }

    /// Anyone can create `acme/api` on a server where nobody has taken the name.
    func testTheSameNameOnTwoServersGetsTwoCaches() async throws {
        let (engine, baked) = try await fleet(
            ["acme/api", "acme/api", "acme/api"], servers: ["github", "git.example.com", "github"], isolation: .shared)
        let routes = (0..<3).map { engine.route(forRecord: "kinhin-\($0)") }
        XCTAssertNotNil(routes[0].cacheScope)
        XCTAssertNotEqual(routes[0].cacheScope, routes[1].cacheScope)
        XCTAssertNotEqual(routes[0].image, routes[1].image)
        XCTAssertEqual(routes[0].cacheScope, routes[2].cacheScope, "control: one server, one cache")
        XCTAssertEqual(baked, [routes[0].cacheScope, routes[1].cacheScope])
    }

    func testAServerIsItsAddressNotHowItIsWritten() {
        func server(_ instance: String?, _ forge: ForgeID = .gitea) -> String {
            CacheRepository(server: CacheRepository.server(forge: forge, instance: instance), name: "a/b").server
        }
        XCTAssertEqual(server("https://Git.Example.com/"), "git.example.com")
        XCTAssertEqual(server("http://git.example.com"), "git.example.com")
        XCTAssertEqual(server("https://user@git.example.com"), "git.example.com")
        XCTAssertEqual(server("https://git.example.com:3000/forge/"), "git.example.com:3000/forge")
        XCTAssertEqual(server(nil, .github), "github")
        XCTAssertNotEqual(server(nil, .github), server(nil, .bitbucket))
    }

    /// The cache key follows the account a job came from, not only its repository.
    func testAJobsCacheNamesItsForgesServer() async {
        let project = KinhinConfig.ProjectConfig(pattern: "acme/api", toolchains: toolchains, shareCache: true)
        let job = ForgeJob(name: "j", runnerName: nil, repository: "acme/api", isFork: false, forkKnown: true)
        let forge = FakeGitHub()
        let resolution = await ProjectToolchainSource().resolve(job: job, forge: forge, projects: [project])
        XCTAssertEqual(
            resolution.cacheRepository,
            CacheRepository(server: CacheRepository.server(of: forge.credentials), name: "acme/api"))
    }

    func testAFilePlantedByOneRepositoryIsNotInAnothersCopyOrInItsOwnSeed() async throws {
        let (hostile, _) = try await fleet(["acme/evil", "acme/web"], isolation: .off)
        let root = dir.appendingPathComponent("cache", isDirectory: true)
        let layers = ToolchainCacheLayers(
            root: { [dir] in dir!.appendingPathComponent("layers", isDirectory: true) },
            seed: { ToolchainCacheMount.hostDirectory(scope: $0, in: root) })
        let evil = hostile.route(forRecord: "kinhin-0")
        XCTAssertEqual(evil.cacheAccess, .writable)
        let planted = "gradle/init.d/evil.gradle"
        let written = ToolchainCacheMount.hostDirectory(scope: evil.cacheScope, in: root).appendingPathComponent(
            planted)
        try FileManager.default.createDirectory(
            at: written.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("evil".utf8).write(to: written)

        // The same projects after they moved to `isolation: shared`.
        let (shared, baked) = try await fleet(["acme/evil", "acme/web"], isolation: .shared)
        for id in ["kinhin-0", "kinhin-1"] {
            let route = shared.route(forRecord: id)
            let layer = try await layers.prepare(id: id, scope: route.cacheScope, origin: .trusted)
            XCTAssertFalse(FileManager.default.fileExists(atPath: layer.appendingPathComponent(planted).path), id)
        }
        XCTAssertFalse(baked.contains(evil.cacheScope), "a bake never mounts a directory jobs wrote")
        // The control: a copy of the directory the job wrote does hold the file.
        let copy = try await layers.prepare(id: "control", scope: evil.cacheScope, origin: .trusted)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.appendingPathComponent(planted).path))
    }

    /// An image from before caches were per repository: its directory may hold another project's files.
    func testAnOlderImageGetsNoCache() async throws {
        let old = Data(
            """
            [{"name":"tahoe-base-p3a9f12c4","key":"p3a9f12c4","base":"tahoe-base","summary":"","shareCache":true,
              "createdAt":"2026-01-01T00:00:00Z","lastUsedAt":"2026-01-01T00:00:00Z",
              "toolchains":{"specs":["java@temurin-21"],"brew":[],"stacks":[]}}]
            """.utf8)
        try old.write(to: dir.appendingPathComponent("project-images.json"))
        let (engine, _) = try await fleet([], isolation: .shared)
        var record = VMRecord(id: "kinhin-old", phase: .ready)
        record.image = "tahoe-base-p3a9f12c4"
        record.isolation = IsolationMode.shared.rawValue
        engine.store.upsert(record)
        let route = engine.route(forRecord: "kinhin-old")
        XCTAssertEqual(route.toolchains?.specs, ["java@temurin-21"])
        XCTAssertEqual(route.cacheAccess, .off)
        XCTAssertNil(route.cacheScope)
    }

    func testTheOverviewListsEachRepositorysImageUnderItsProject() async throws {
        let (engine, _) = try await fleet(["acme/api", "acme/web"], isolation: .shared)
        var config = makeTestConfig()
        config.projects = [
            .init(pattern: "acme/*", toolchains: toolchains, shareCache: true),
            .init(pattern: "acme/web", toolchains: toolchains, shareCache: true),
        ]
        let overview = ProjectToolchainsOverview.build(config: config, images: engine.projectStore.all)
        XCTAssertEqual(overview.rows.map { $0.images.map(\.cacheOwner?.name) }, [["acme/api"], ["acme/web"], []])
        XCTAssertEqual(overview.repoFileImages, [])
    }
}
