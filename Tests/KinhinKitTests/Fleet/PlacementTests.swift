import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `placement:`: general `runs-on:` names that any target with room may serve, and nothing changing while it is off.
final class PlacementTests: XCTestCase {
    private static let head = """
        accounts:
          - name: github
            forge: github
            scope: "acme"
        labels: [self-hosted, arm64]
        max_runners: 4
        vm: { cpu: 4, memory_gb: 8 }
        runtimes:
          default: tart
        container:
          image: kinhin-ci-linux
          pools:
            small: { cpus: 2, memory_gb: 4, labels: [small] }
            big: { cpus: 8, memory_gb: 16, labels: [big] }

        """

    private static let enabled = """
        placement:
          enabled: true
          sizes:
            large: { cpus: 8, memory_gb: 16 }

        """

    private let host = HostResources(logicalCores: 32, memoryGB: 128, freeDiskGB: 500, arm64: true)

    private func snapshot(_ extra: String = enabled) throws -> Router.Snapshot {
        Router.Snapshot.make(config: try ConfigLoader.parse(Self.head + extra, host: .macOS()), host: host)
    }

    private func job(_ labels: [String]) -> ForgeJob {
        ForgeJob(name: "build", runnerName: nil, repository: "acme/widgets", labels: labels)
    }

    /// Places `jobs` with every target full except those `room` allows.
    private func place(
        _ jobs: [[String]], in snapshot: Router.Snapshot, room: (Placement.Target) -> Bool = { _ in true }
    ) -> (pools: [String], unplaceable: Int) {
        let result = Placement.resolve(
            jobs.map(job), targets: snapshot.placementTargets, sizes: snapshot.placement.sizes
        ) { target, _ in room(target) }
        let pools = result.jobs.map { placed -> String in
            guard placed.runtimeHint == .appleContainer else { return placed.runtimeHint?.rawValue ?? "-" }
            return snapshot.model.containerPools.pool(for: placed.labels)?.name ?? "?"
        }
        return (pools, result.unplaceable.count)
    }

    // MARK: - Config

    func testPlacementIsOffByDefault() throws {
        let snapshot = try snapshot("")
        XCTAssertFalse(snapshot.placement.enabled)
        XCTAssertTrue(snapshot.placementTargets.isEmpty)
        XCTAssertFalse(snapshot.servedLabels.contains("kinhin"))
        XCTAssertEqual(
            snapshot.registeredLabels(runtime: .appleContainer, image: nil, pool: "small"),
            snapshot.targetLabels(runtime: .appleContainer, image: nil, pool: "small"))
    }

    func testReservedAndEmptySizesAreRejected() {
        for sizes in ["linux-big: { cpus: 2 }", "docker: { cpus: 2 }", "large: {}", "large: { cpus: 0 }"] {
            XCTAssertThrowsError(
                try ConfigLoader.parse(Self.head + "placement:\n  sizes:\n    \(sizes)\n", host: .macOS()), sizes)
        }
    }

    // MARK: - Names

    func testARunnerRegistersOnlyTheSizesItsShapeMeets() throws {
        let snapshot = try snapshot()
        let small = try XCTUnwrap(snapshot.registeredLabels(runtime: .appleContainer, image: nil, pool: "small"))
        let big = try XCTUnwrap(snapshot.registeredLabels(runtime: .appleContainer, image: nil, pool: "big"))
        XCTAssertTrue(small.contains("kinhin"))
        XCTAssertTrue(small.contains("kinhin-linux"))
        XCTAssertFalse(small.contains("kinhin-large"))
        XCTAssertTrue(big.contains("kinhin-large"))
        XCTAssertTrue(big.contains("kinhin-linux-large"))
        let mac = try XCTUnwrap(snapshot.registeredLabels(runtime: .tart, image: nil, pool: nil))
        XCTAssertTrue(mac.contains("kinhin-macos"))
        XCTAssertFalse(mac.contains("kinhin-linux"))
        XCTAssertTrue(snapshot.servedLabels.contains("kinhin-large"))
    }

    func testAnExcludedPoolTakesNoGeneralName() throws {
        let snapshot = try snapshot(Self.enabled + "  exclude: [big]\n")
        let big = try XCTUnwrap(snapshot.registeredLabels(runtime: .appleContainer, image: nil, pool: "big"))
        XCTAssertFalse(big.contains("kinhin"))
    }

    // MARK: - Placement

    func testTheGeneralNamePrefersTheSmallestContainer() throws {
        XCTAssertEqual(place([["kinhin"]], in: try snapshot()).pools, ["small"])
    }

    func testAFullTargetSpillsToTheNextOne() throws {
        let snapshot = try snapshot()
        XCTAssertEqual(place([["kinhin"]], in: snapshot) { $0.pool != "small" }.pools, ["big"])
        XCTAssertEqual(place([["kinhin"]], in: snapshot) { $0.runtime == .tart }.pools, ["tart"])
        XCTAssertEqual(place([["kinhin-linux"]], in: snapshot) { $0.runtime == .tart }.pools, ["small"])
    }

    func testALargeJobNeverTakesASmallerTarget() throws {
        let snapshot = try snapshot()
        XCTAssertEqual(place([["kinhin-large"]], in: snapshot) { $0.pool != "big" }.pools, ["big"])
    }

    func testAJobsOtherLabelsMustBeOnTheTarget() throws {
        let snapshot = try snapshot()
        XCTAssertEqual(place([["self-hosted", "kinhin-macos"]], in: snapshot).pools, ["tart"])
        // A job asking for the architecture no native-platform pool serves has no target.
        XCTAssertEqual(place([["kinhin", NativeArchLabels.foreignArch]], in: snapshot).unplaceable, 1)
    }

    func testAJobNamingNoGeneralNameIsUntouched() throws {
        let snapshot = try snapshot()
        let original = job(["self-hosted", "kinhin-container-big"])
        let result = Placement.resolve(
            [original], targets: snapshot.placementTargets, sizes: snapshot.placement.sizes
        ) { _, _ in true }
        XCTAssertEqual(result.jobs, [original])
    }

    // MARK: - Room

    func testRoomIsTakenInTurnUpToTheFleetCap() {
        var input = ScalePlan.Input(
            records: [], demand: [:], attached: [], maxRunners: 2, capacityCap: 2,
            existingPools: [.appleContainer, .tart], defaultRuntime: .tart)
        input.poolCaps = [.appleContainer: 1]
        var room = PlacementRoom(input: input)
        let container = PlacementRoom.Key(runtime: .appleContainer, image: nil, pool: nil)
        let tart = PlacementRoom.Key(runtime: .tart, image: nil, pool: nil)
        XCTAssertTrue(room.claim(container))
        XCTAssertFalse(room.claim(container), "the runtime's cap")
        XCTAssertTrue(room.claim(tart))
        XCTAssertFalse(room.claim(tart), "the fleet cap")
    }

    func testAnIdleRunnerIsClaimedBeforeANewInstance() {
        var record = VMRecord(id: "idle", phase: .ready)
        record.runtimeID = .tart
        let input = ScalePlan.Input(
            records: [record], demand: [:], attached: [], maxRunners: 1, capacityCap: 1, existingPools: [.tart],
            defaultRuntime: .tart)
        var room = PlacementRoom(input: input)
        let tart = PlacementRoom.Key(runtime: .tart, image: nil, pool: nil)
        XCTAssertTrue(room.claim(tart))
        XCTAssertFalse(room.claim(tart))
    }

    // MARK: - Review fixes

    private static let images = """
        base_image: "ghcr.io/cirruslabs/ubuntu:latest"
        images:
          - name: xcode
            labels: [xcode]
        placement:
          enabled: true
          sizes:
            roomy: { disk_gb: 80 }
        """

    func testASizeThatStartsLikeAMarkerIsStillAGeneralName() {
        let names = Placement.generalNames(in: ["kinhin", "kinhin-linux", "kinhin-hostile", "kinhin-host"])
        XCTAssertTrue(names.contains("kinhin-hostile"))
        XCTAssertFalse(names.contains("kinhin-host"))
    }

    func testANamedImageWithoutABaseIsMacOS() throws {
        let target = try XCTUnwrap(try snapshot(Self.images).placementTargets.first { $0.image == "xcode" })
        XCTAssertEqual(target.os, .macOS)
    }

    func testAnExcludedImagesRunnersTakeNoGeneralName() throws {
        let snapshot = try snapshot(Self.images + "\n  exclude: [xcode]\n")
        let labels = try XCTUnwrap(snapshot.registeredLabels(runtime: .tart, image: "xcode", pool: nil))
        XCTAssertFalse(labels.contains("kinhin"))
        let derived = try XCTUnwrap(snapshot.registeredLabels(runtime: .tart, image: "derived", pool: nil))
        XCTAssertTrue(derived.contains("kinhin"))
    }

    func testANamedImagesListedDiskDecidesItsSizes() throws {
        let snapshot = try snapshot("disk_gb: 100\n" + Self.images)
        func labels(_ listed: [String: Int]) -> [String] {
            snapshot.registeredLabels(runtime: .tart, image: "xcode", pool: nil, listedDiskGB: listed) ?? []
        }
        XCTAssertTrue(labels([:]).contains("kinhin-roomy"))
        XCTAssertFalse(labels(["xcode": 20]).contains("kinhin-roomy"))
    }

    func testAnUnbuiltImageIsNoTarget() throws {
        let targets = try snapshot().placementTargets
        let built = Placement.built(targets, unbuiltPools: ["small"], listedImages: [])
        XCTAssertFalse(built.contains { $0.pool == "small" })
        XCTAssertTrue(built.contains { $0.pool == "big" })
    }

    func testAStaleWarmVMIsNoFreeSlot() {
        let warm = VMRecord(id: "warm", phase: .warm)
        let input = ScalePlan.Input(
            records: [warm], demand: [:], attached: [], maxRunners: 0, capacityCap: 0, existingPools: [.tart],
            defaultRuntime: .tart)
        var room = PlacementRoom(input: input)
        XCTAssertFalse(room.claim(.init(runtime: .tart, image: nil, pool: nil)), "no warm_pool target: evicted")
    }

    func testAnUnlistedNamedImageIsNoTarget() throws {
        let targets = try snapshot(Self.images).placementTargets
        let built = Placement.built(targets, unbuiltPools: [], listedImages: [])
        XCTAssertFalse(built.contains { $0.image == "xcode" })
        XCTAssertTrue(built.contains { $0.runtime == .tart && $0.image == nil })
    }

    func testAnImageItsLabelsDoNotLeadToTakesNoGeneralName() throws {
        let snapshot = try snapshot("images:\n  - name: plain\n" + Self.enabled)
        XCTAssertFalse(snapshot.placementTargets.contains { $0.image == "plain" })
        let labels = try XCTUnwrap(snapshot.registeredLabels(runtime: .tart, image: "plain", pool: nil))
        XCTAssertFalse(labels.contains("kinhin"))
    }

    func testGeneralNamesAreCountedWithEveryTargetExcluded() throws {
        let snapshot = try snapshot(Self.enabled + "  exclude: [tart, container]\n")
        XCTAssertTrue(snapshot.placementTargets.isEmpty)
        XCTAssertTrue(snapshot.servedLabels.contains("kinhin"))
    }

    // MARK: - GitHub demand

    func testGitHubCountsAGeneralJobWithoutTheFleetLabels() throws {
        let sets = GitHubForge.demandLabelSets(
            fleetLabels: ["self-hosted", "macos"], servedLabels: try snapshot().servedLabels)
        XCTAssertTrue(sets.contains(["kinhin"]))
        XCTAssertTrue(sets.contains(["kinhin-linux-large"]))
        XCTAssertTrue(sets.contains(["kinhin-container-big"]), "a pool's marker alone is a job of this fleet's")
        XCTAssertFalse(
            Placement.generalNames(in: ["kinhin", "kinhin-linux", "kinhin-container-big"])
                .contains("kinhin-container-big"), "but it is not a general name")
        let off = GitHubForge.demandLabelSets(
            fleetLabels: ["self-hosted", "macos"], servedLabels: try snapshot("").servedLabels)
        XCTAssertEqual(
            off,
            [
                ["self-hosted", "macos"], ["kinhin-container"], ["kinhin-container-big"], ["kinhin-container-small"],
            ], "no general name while placement is off")
    }
}
