import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `ImagePrunePlan` — selecting the sweep (stale derived records + unused
/// local images) without ever taking a configured image, the configured
/// `base_image:`, or anything in use — and executing through the shared
/// delete path with the fake tart and a temp-directory store.
final class ImagePrunePlanTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-ipp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)  // test temp dir
    }

    private func config(image: String = "tahoe-base") -> KinhinConfig {
        var cfg = KinhinConfig.default
        cfg.image = image
        return cfg
    }

    private func record(_ name: String) -> ProjectImageRecord {
        ProjectImageRecord(
            name: name, key: name, base: "tahoe-base", summary: "go@1.22.5",
            createdAt: Date(timeIntervalSince1970: 0), lastUsedAt: Date(timeIntervalSince1970: 1000),
            toolchains: .init(KinhinConfig.ToolchainsConfig()), shareCache: false)
    }

    private func store(with names: [String]) -> ProjectImageStore {
        let store = ProjectImageStore(directory: dir)
        for name in names { store.upsert(record(name)) }
        return store
    }

    // MARK: - Selection

    func testSelectsStaleRecordsAndUnusedLocalImages() {
        let inventory = ImageInventory.build(
            config: config(),
            tart: .init(names: ["tahoe-base", "old-vm"], sizesGB: ["old-vm": 5]),
            projectRecords: [record("proj-gone")])

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())

        XCTAssertEqual(plan.targets.map(\.name), ["proj-gone", "old-vm"])
        XCTAssertEqual(plan.targets[0].present, false, "a stale record goes with no image on disk")
        XCTAssertEqual(plan.targets[0].stale, true)
        XCTAssertEqual(plan.targets[0].role, .derived)
        XCTAssertEqual(plan.targets[1].present, true)
        XCTAssertEqual(plan.targets[1].role, .local)
        XCTAssertEqual(plan.targets[1].sizeGB, 5)
        XCTAssertEqual(plan.reclaimGB, 5, "the report estimates the space the sweep frees")
        XCTAssertEqual(plan.inUse, [])
        XCTAssertEqual(plan.unavailable, [:])
    }

    func testReclaimIsUnknownWhenTheRuntimeReportedNoSizes() {
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["old-vm"]), projectRecords: [record("proj-gone")])

        XCTAssertNil(
            ImagePrunePlan.plan(inventory: inventory, config: config()).reclaimGB,
            "no sizes means no estimate, never a guess of zero")
    }

    func testConfiguredAndDerivedImagesAreNeverCandidates() {
        var cfg = config()
        cfg.images = [.init(name: "xcode")]
        let inventory = ImageInventory.build(
            config: cfg,
            tart: .init(names: ["tahoe-base", "xcode", "proj-abc"]),
            projectRecords: [record("proj-abc")])

        let plan = ImagePrunePlan.plan(inventory: inventory, config: cfg)

        XCTAssertEqual(plan.targets, [], "base, named and present derived images are configured, not clutter")
    }

    func testTheConfiguredBaseImageIsProtectedEvenWhenItsRoleIsLocal() {
        var cfg = config()
        cfg.baseImage = "my-ubuntu"
        let tartOnly = ImageInventory.build(config: cfg, tart: .init(names: ["my-ubuntu"]))
        XCTAssertEqual(
            ImagePrunePlan.plan(inventory: tartOnly, config: cfg).targets, [],
            "base_image: may name any local VM — sweeping it would break the next bake")

        // A local OCI image may be the base the next bake pulls from too.
        var docker = config()
        docker.docker = .init(image: "kinhin-ci-linux", baseImage: "debian:12")
        let inventory = ImageInventory.build(
            config: docker,
            tart: .init(names: ["tahoe-base"]),
            docker: .init(names: ["debian:12", "kinhin-ci-linux:latest"]))
        XCTAssertEqual(
            ImagePrunePlan.plan(inventory: inventory, config: docker).targets, [],
            "docker.base_image and docker.image are both off limits")
    }

    func testAnInUseLocalImageIsKeptAndListed() {
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["source-vm"]),
            fleet: [vmRecord("kinhin-1", image: "source-vm")])

        let plan = ImagePrunePlan.plan(
            inventory: inventory, config: config(), fleet: [vmRecord("kinhin-1", image: "source-vm")])

        XCTAssertEqual(plan.targets, [], "runners are running from it")
        XCTAssertEqual(plan.inUse.count, 1)
        XCTAssertEqual(plan.inUse[0].name, "source-vm")
        XCTAssertEqual(plan.inUse[0].runtime, .tart)
        XCTAssertEqual(plan.inUse[0].runners, ["kinhin-1"])
    }

    func testAStaleRecordAStillRunningVMAnswersToIsKept() {
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["tahoe-base"]),
            projectRecords: [record("proj-gone")])

        let plan = ImagePrunePlan.plan(
            inventory: inventory, config: config(), fleet: [vmRecord("kinhin-1", image: "proj-gone")])

        XCTAssertEqual(plan.targets, [], "the record still describes a live VM's image")
    }

    func testARuntimeThatCouldNotBeListedIsReportedAndNeverSweptBlind() {
        let inventory = ImageInventory.build(
            config: config(),
            tart: .init(unavailable: "tart is not installed — brew install cirruslabs/tart/tart"),
            projectRecords: [record("proj-gone")])

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())

        XCTAssertEqual(plan.unavailable, ["tart": "tart is not installed — brew install cirruslabs/tart/tart"])
        XCTAssertEqual(plan.targets, [], "without a listing nothing is known to be unused")
    }

    // MARK: - Execution

    func testExecutePrunesThroughTheSharedDeletePath() async throws {
        let store = store(with: ["proj-abc", "proj-gone"])
        let tart = FakeTart()
        tart.vms["old-vm"] = TartVM(name: "old-vm", source: "local", status: "stopped")
        let inventory = ImageInventory.build(
            config: config(),
            tart: .init(names: ["tahoe-base", "proj-abc", "old-vm"]),
            projectRecords: [record("proj-abc"), record("proj-gone")])

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())
        try await plan.execute(tart: tart, container: nil, docker: nil, store: store)

        XCTAssertEqual(tart.deleteCalls, ["old-vm"], "only the unused image is deleted")
        XCTAssertEqual(
            store.all.map(\.name), ["proj-abc"],
            "the stale record is cleared; the live derived record stays")
    }

    private func vmRecord(_ id: String, image: String? = nil) -> VMRecord {
        var record = VMRecord(id: id)
        record.image = image
        return record
    }

    /// A runtime whose instances could not be listed is skipped, never swept:
    /// an empty `usedBy` there does not mean the image is unused.
    func testSkipsRuntimeWhoseInstancesCouldNotBeListed() {
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["tahoe-base"]),
            docker: .init(names: ["old:1"], usageUnknown: "could not list docker instances: boom"))

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())

        XCTAssertEqual(plan.targets, [])
        XCTAssertEqual(plan.unavailable, ["docker": "could not list docker instances: boom"])
    }

    // MARK: - Issue 270

    func testAnImageAnyContainerRunsFromIsKeptEvenWhenKinhinDidNotStartIt() {
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["tahoe-base"]),
            container: .init(
                names: ["swift:6.2-noble", "old:1"], imageUsers: ["swift:6.2-noble": ["vapor-dev"]]))

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())

        XCTAssertEqual(plan.targets.map(\.name), ["old:1"])
        XCTAssertEqual(plan.inUse.map(\.name), ["swift:6.2-noble"])
        XCTAssertEqual(plan.inUse.first?.runners, ["vapor-dev"])
    }

    func testTheImagesTheCurrentBuildNeedsAreKeptButOlderFirewallTagsAreNot() {
        let current = GuestFirewallImages.tag(GuestFirewallImages.initImage, inputs: ["vminit:1"])
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["tahoe-base"]),
            container: .init(
                names: [current, "kinhin-firewall-init:00000000", "vminit:1"], keep: ["vminit:1", current]))

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())

        XCTAssertEqual(plan.targets.map(\.name), ["kinhin-firewall-init:00000000"])
    }

    func testEveryFirewallInitTagIsKeptWhenTheCurrentOneCannotBeWorkedOut() {
        let inventory = ImageInventory.build(
            config: config(), tart: .init(names: ["tahoe-base"]),
            container: .init(
                names: ["kinhin-firewall-init:aaaaaaaa", "old:1"],
                keepTagPrefixes: [GuestFirewallImages.initImage + ":"]))

        XCTAssertEqual(ImagePrunePlan.plan(inventory: inventory, config: config()).targets.map(\.name), ["old:1"])
    }

    func testTagsSharingOneStoredCopyAreCountedOnce() {
        let shared = "/cache/ghcr.io/x/img/sha256:abc"
        let inventory = ImageInventory.build(
            config: config(),
            tart: .init(
                names: ["tahoe-base", "ghcr.io/x/img:latest", "ghcr.io/x/img:v1", "ghcr.io/y/other:latest"],
                sizesGB: ["ghcr.io/x/img:latest": 40, "ghcr.io/x/img:v1": 40, "ghcr.io/y/other:latest": 7],
                storageKeys: ["ghcr.io/x/img:latest": shared, "ghcr.io/x/img:v1": shared]))

        let plan = ImagePrunePlan.plan(inventory: inventory, config: config())

        XCTAssertEqual(plan.reclaimGB, 47)
    }

    func testATagOfAPinnedBaseImageFreesNothing() {
        let shared = "/cache/ghcr.io/x/img/sha256:abc"
        var cfg = config()
        cfg.baseImage = "ghcr.io/x/img@sha256:abc"
        let inventory = ImageInventory.build(
            config: cfg,
            tart: .init(
                names: ["tahoe-base", "ghcr.io/x/img@sha256:abc", "ghcr.io/x/img:latest"],
                sizesGB: ["ghcr.io/x/img@sha256:abc": 40, "ghcr.io/x/img:latest": 40],
                storageKeys: ["ghcr.io/x/img@sha256:abc": shared, "ghcr.io/x/img:latest": shared]))

        let plan = ImagePrunePlan.plan(inventory: inventory, config: cfg)

        XCTAssertEqual(plan.reclaimGB, 0)
    }

    func testOCICachePathAndStorageKeysFollowTheLinkedDirectory() throws {
        XCTAssertEqual(ImageInventory.ociCachePath(of: "ghcr.io/x/img:latest"), "ghcr.io/x/img/latest")
        XCTAssertEqual(ImageInventory.ociCachePath(of: "localhost:5000/img@sha256:ab"), "localhost:5000/img/sha256:ab")
        XCTAssertEqual(ImageInventory.ociCachePath(of: "tahoe-base"), "")
        let repo = dir.appendingPathComponent("cache/OCIs/ghcr.io/x/img")
        try FileManager.default.createDirectory(
            at: repo.appendingPathComponent("sha256:abc"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            atPath: repo.appendingPathComponent("latest").path, withDestinationPath: "sha256:abc")

        let keys = ImageInventory.tartStorageKeys(
            for: ["ghcr.io/x/img:latest", "ghcr.io/x/img@sha256:abc", "tahoe-base"], home: dir)

        XCTAssertEqual(keys.count, 2)
        XCTAssertEqual(keys["ghcr.io/x/img:latest"], keys["ghcr.io/x/img@sha256:abc"])
    }

    func testContainerListingsParseIntoImageUsers() throws {
        let json = """
            [{"configuration":{"id":"vapor-dev","image":{"reference":"docker.io/library/swift:6.2-noble"}}}]
            """
        let pairs = try AppleContainerRuntime.parseContainerImages(json)
        XCTAssertEqual(pairs.map(\.container), ["vapor-dev"])
        XCTAssertEqual(pairs.map(\.image), ["docker.io/library/swift:6.2-noble"])
        XCTAssertThrowsError(try AppleContainerRuntime.parseContainerImages("nope"))
        let docker = DockerRuntime.parseContainerImages("bao\topenbao/openbao\n")
        XCTAssertEqual(docker.map(\.image), ["openbao/openbao"])
        XCTAssertTrue(LinuxContainerCLI.referenceForms("openbao/openbao").contains("openbao/openbao:latest"))
        XCTAssertTrue(LinuxContainerCLI.referenceForms("docker.io/library/swift:6.2-noble").contains("swift:6.2-noble"))
    }
}
