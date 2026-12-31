import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Kinhin Relay runs' network and caches: the plan made when a run is claimed (softnet unless the local network is
/// allowed; the repo's tool cache in a directory of the run's own; the repo's Docker volume only for a run that saves),
/// the save and restore scripts, the per-repo, total and expiry limits, and Clear Caches.
final class RelayRunCacheTests: XCTestCase {
    private var root: URL!
    private var cache: RelayRepoCache!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("relay-cache-\(UUID().uuidString)")
        cache = RelayRepoCache(root: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)  // the test may not have made it
    }

    private func settings(
        cacheGb: Int = 10, cacheTotalGb: Int = 50, cacheDays: Int = 7, dockerCacheGb: Int = 20,
        localNetwork: Bool = false
    ) -> RelayMachineSettings {
        RelayMachineSettings(
            sharing: .onlyMe, workspaces: [], cacheGb: cacheGb, cacheTotalGb: cacheTotalGb, cacheDays: cacheDays,
            dockerCacheGb: dockerCacheGb, localNetwork: localNetwork)
    }

    /// Saves `bytes` as `key`'s tool cache through a saving run, as the engine does.
    private func save(_ key: String, bytes: Int, run: String = UUID().uuidString, perRepoGB: Int = 10) throws
        -> RelayRepoCache.SaveOutcome
    {
        let directory = try cache.prepareRun(id: run, repoKey: key)
        try Data(count: bytes).write(to: directory.appendingPathComponent(RelayRepoCache.saveName))
        defer { cache.finishRun(id: run) }
        return cache.collect(id: run, repoKey: key, savesCache: true, perRepoGB: perRepoGB)
    }

    private func archive(_ key: String) -> URL {
        cache.repoDirectory(key).appendingPathComponent(RelayRepoCache.archiveName)
    }

    // MARK: - Plan

    func testTheLocalNetworkSettingDecidesSoftnet() {
        let off = RelayRunPlan.make(
            id: "vm-1", repository: "o/r", savesCache: false, settings: settings(cacheGb: 0), cache: cache)
        XCTAssertTrue(off.softnet, "the local network is off by default: the VM boots with softnet")
        let on = RelayRunPlan.make(
            id: "vm-2", repository: "o/r", savesCache: false, settings: settings(cacheGb: 0, localNetwork: true),
            cache: cache)
        XCTAssertFalse(on.softnet)
        XCTAssertTrue(
            RelayRunPlan.make(id: "vm-3", repository: nil, savesCache: false, settings: .fallback, cache: cache).softnet
        )
    }

    func testOnlyARunThatSavesGetsTheRepoDockerCache() {
        let saving = RelayRunPlan.make(id: "a", repository: "o/r", savesCache: true, settings: settings(), cache: cache)
        XCTAssertEqual(saving.dockerCacheGB, 20)
        XCTAssertNotNil(saving.cacheRun)
        let other = RelayRunPlan.make(id: "b", repository: "o/r", savesCache: false, settings: settings(), cache: cache)
        XCTAssertNil(other.dockerCacheGB, "dockerd writes its data root, so a run that may not save gets none")
        XCTAssertNotNil(other.cacheRun, "it still restores the tool cache")
        let off = RelayRunPlan.make(
            id: "c", repository: "o/r", savesCache: true, settings: settings(cacheGb: 0, dockerCacheGb: 0), cache: cache
        )
        XCTAssertNil(off.cacheRun)
        XCTAssertNil(off.dockerCacheGB)
    }

    // MARK: - Save and restore

    func testARunGetsItsOwnCloneOfTheSavedCache() throws {
        let key = RelayRepoCache.key(repo: "Acme/Widgets")
        XCTAssertEqual(try save(key, bytes: 1000), .saved(bytes: 1000))
        let run = try cache.prepareRun(id: "vm-1", repoKey: key)
        let copy = run.appendingPathComponent(RelayRepoCache.archiveName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        // Whatever the run does to its copy, the repo's archive is untouched.
        try Data("tampered".utf8).write(to: copy)
        XCTAssertEqual(try Data(contentsOf: archive(key)).count, 1000)
    }

    func testOnlyASavingRunChangesTheRepoCache() throws {
        let key = RelayRepoCache.key(repo: "o/r")
        let run = try cache.prepareRun(id: "vm-1", repoKey: key)
        try Data(count: 10).write(to: run.appendingPathComponent(RelayRepoCache.saveName))
        XCTAssertEqual(cache.collect(id: "vm-1", repoKey: key, savesCache: false, perRepoGB: 10), .skipped)
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive(key).path))
        cache.finishRun(id: "vm-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: run.path), "the run's directory goes with its instance")
    }

    func testAnArchiveAboveThePerRepoLimitIsNotKept() throws {
        let key = RelayRepoCache.key(repo: "o/r")
        let run = try cache.prepareRun(id: "vm-1", repoKey: key)
        let saved = run.appendingPathComponent(RelayRepoCache.saveName)
        FileManager.default.createFile(atPath: saved.path, contents: nil)
        let handle = try FileHandle(forWritingTo: saved)
        try handle.truncate(atOffset: 1_073_741_824 + 1)  // sparse: one byte over 1 GB
        try handle.close()
        XCTAssertEqual(
            cache.collect(id: "vm-1", repoKey: key, savesCache: true, perRepoGB: 1), .tooLarge(bytes: 1_073_741_825))
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive(key).path))
    }

    func testRepoKeysAreSafeAndDistinct() {
        let key = RelayRepoCache.key(repo: "Acme/My.Repo")
        XCTAssertTrue(key.hasPrefix("acme-my-repo-"))
        XCTAssertTrue(key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" })
        XCTAssertNotEqual(RelayRepoCache.key(repo: "a/b-c"), RelayRepoCache.key(repo: "a-b/c"))
    }

    // MARK: - Limits

    func testUnusedCachesExpire() throws {
        let key = RelayRepoCache.key(repo: "o/r")
        _ = try save(key, bytes: 100)
        let limits = RelayRepoCache.Limits(perRepoGB: 10, totalGB: 0, days: 7)
        cache.prune(limits: limits, activeRuns: [], now: Date().addingTimeInterval(6 * 86_400))
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive(key).path), "used within the last 7 days")
        cache.prune(limits: limits, activeRuns: [], now: Date().addingTimeInterval(8 * 86_400))
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive(key).path))
    }

    func testTheTotalLimitDropsTheLeastRecentlyUsedRepoFirst() throws {
        let old = RelayRepoCache.key(repo: "o/old")
        let new = RelayRepoCache.key(repo: "o/new")
        _ = try save(old, bytes: 600_000_000)
        Thread.sleep(forTimeInterval: 1.1)  // ISO 8601 last-used stamps have one-second resolution
        _ = try save(new, bytes: 600_000_000)
        cache.prune(limits: RelayRepoCache.Limits(perRepoGB: 10, totalGB: 1, days: 7), activeRuns: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive(old).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive(new).path))
    }

    func testExpiredDockerCachesAreReportedForTheirVolumes() throws {
        let key = RelayRepoCache.key(repo: "o/r")
        cache.touchDocker(key)
        let limits = RelayRepoCache.Limits(perRepoGB: 10, totalGB: 0, days: 3)
        XCTAssertEqual(cache.prune(limits: limits, activeRuns: []), [])
        XCTAssertEqual(cache.prune(limits: limits, activeRuns: [], now: Date().addingTimeInterval(4 * 86_400)), [key])
    }

    func testClearRemovesSavedCachesAndKeepsLiveRuns() throws {
        let key = RelayRepoCache.key(repo: "o/r")
        _ = try save(key, bytes: 500)
        let live = try cache.prepareRun(id: "vm-live", repoKey: key)
        XCTAssertEqual(cache.usage(), .init(repos: 1, bytes: 500))
        XCTAssertEqual(cache.clear(), 500)
        XCTAssertEqual(cache.usage(), .init(repos: 0, bytes: 0))
        XCTAssertTrue(FileManager.default.fileExists(atPath: live.path), "a running job keeps its directory")
    }

    // MARK: - Docker volumes

    func testRelayVolumeNamesCarryTheRepoAndSize() {
        let key = RelayRepoCache.key(repo: "o/r")
        let volume = DockerBuildCacheVolumes.volumeName(
            pool: RelayDockerCacheVolumes.pool(repoKey: key, sizeGB: 20), slot: 3)
        XCTAssertEqual(RelayDockerCacheVolumes.parse(volume)?.repoKey, key)
        XCTAssertEqual(RelayDockerCacheVolumes.parse(volume)?.sizeGB, 20)
        XCTAssertNil(RelayDockerCacheVolumes.parse("docker-cache-kinhin-arm64-0"), "a pool's own volume")
    }

    func testClearingDeletesOnlyUnheldRelayVolumes() async throws {
        let bin = try XCTUnwrap(["/bin/sh"].first)  // any executable: the sweep checks the binary exists
        let shell = FakeShell()
        let held = "docker-cache-kinhin-relay-o-r-1-20g-0"
        shell.responses = [
            ShellResult(
                exitCode: 0,
                stdout: #"[{"configuration":{"id":"c","labels":{"kinhin.docker-build-cache":"\#(held)"}}}]"#, stderr: ""
            ),
            ShellResult(
                exitCode: 0, stdout: "\(held)\ndocker-cache-kinhin-relay-o-r-1-20g-1\ndocker-cache-kinhin-arm64-0\n",
                stderr: ""),
            ShellResult(exitCode: 0, stdout: "", stderr: ""),
        ]
        let deleted = await RelayDockerCacheVolumes.delete(
            where: { _, _ in true }, volumes: DockerBuildCacheVolumes(shell: shell, binPath: bin), shell: shell,
            bin: bin)
        XCTAssertEqual(deleted, 1)
        XCTAssertEqual(shell.calls.last, [bin, "volume", "delete", "docker-cache-kinhin-relay-o-r-1-20g-1"])
    }

    // MARK: - Instances

    func testATartRelayRunBootsWithItsNetworkAndItsCacheShare() async throws {
        let tart = FakeTart()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 })
        var route = RepoRoute(repo: "o/r", image: "base", ephemeral: true, bootTimeout: 300)
        route.relay = RelayRunPlan(softnet: true, savesCache: false, repoKey: "k", cacheRun: root)
        try await runtime.provision(id: "vm-1", route: route)
        XCTAssertEqual(tart.runSoftnet["vm-1"], true)
        XCTAssertEqual(tart.runMounts.last, ["kinhin-relay-run:" + root.path])

        try await runtime.provision(
            id: "vm-2", route: RepoRoute(repo: "o/r", image: "base", ephemeral: true, bootTimeout: 300))
        XCTAssertNil(tart.runSoftnet["vm-2"], "every other VM keeps the fleet's tart_softnet")
    }

    func testStrictIsolationKeepsSoftnetWhenTheLocalNetworkIsAllowed() async throws {
        let tart = FakeTart()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 300 })
        var route = RepoRoute(
            repo: "o/r", image: "base", ephemeral: true, bootTimeout: 300,
            isolation: .make(.strict, explicit: false, origin: .unknown))
        route.relay = RelayRunPlan(softnet: false, savesCache: false)
        try await runtime.provision(id: "vm-1", route: route)
        XCTAssertEqual(tart.runSoftnetRequired, [true])
        XCTAssertNil(tart.runSoftnet["vm-1"], "the Relay setting never loosens what isolation requires")
    }

    func testAContainerRelayRunMountsItsCacheDirectoryAndNoPoolBuildCache() async throws {
        let shell = FakeShell()
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "", stderr: "")
        var runtime = AppleContainerRuntime(
            shell: shell, docker: true, binPath: "/usr/local/bin/container", exists: { _ in true })
        runtime.buildCacheVolumes = DockerBuildCacheVolumes(shell: shell, binPath: "/usr/local/bin/container")
        var route = RepoRoute(repo: "o/r", image: "base", ephemeral: true, bootTimeout: 300)
        route.relay = RelayRunPlan(softnet: true, savesCache: false, repoKey: "k", cacheRun: root)
        try await runtime.provision(id: "kinhin-a", route: route)
        let run = try XCTUnwrap(shell.calls.first { $0.contains("run") && $0.contains("kinhin-a") })
        XCTAssertTrue(run.contains(root.path + ":/var/kinhin-relay-run"))
        XCTAssertFalse(run.contains { $0.hasSuffix(":/var/lib/docker") }, "another repo's build cache never mounts")
    }

    func testTheRunnerRestoresAndSavesTheToolCache() {
        let start = RunnerBootstrap.relayRunnerScript(
            encodedJitConfig: "jit", name: "vm-1", agentDirectory: "~/actions-runner", template: nil, allowRoot: false,
            cacheDirectory: RelayCacheMount.macOSGuestPath)
        XCTAssertTrue(start.contains(#"export RUNNER_TOOL_CACHE="$tool_cache""#))
        XCTAssertTrue(start.contains(#"tar -xf "$cache_dir/tools.tar" -C "$tool_cache""#))
        XCTAssertLessThan(
            start.range(of: "RUNNER_TOOL_CACHE")!.lowerBound, start.range(of: "./run.sh")!.lowerBound,
            "the runner starts with the restored cache")
        let save = RunnerBootstrap.relayToolCacheSaveScript(
            name: "vm-1", cacheDirectory: RelayCacheMount.linuxGuestPath)
        XCTAssertTrue(save.contains(#"tar -cf "$cache_dir/save.tar.partial" -C "$tool_cache" ."#))
        XCTAssertTrue(save.contains(#"mv "$cache_dir/save.tar.partial" "$cache_dir/save.tar""#))

        let plain = RunnerBootstrap.relayRunnerScript(
            encodedJitConfig: "jit", name: "vm-1", agentDirectory: "~/actions-runner", template: nil, allowRoot: false)
        XCTAssertFalse(plain.contains("RUNNER_TOOL_CACHE"), "no cache directory, no tool cache")
    }
}
