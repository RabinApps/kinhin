import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// The engine's image update loop: what it records when the registry serves a newer image, how each mode reacts,
/// and that `auto` waits for a quiet queue.
final class FleetEngineImageUpdateTests: XCTestCase {
    private final class StubResolver: DigestResolving {
        let digest = Mutex("sha256:bb")
        let asked = Mutex(0)
        let notPublic = Mutex(false)
        func resolveDigest(_ reference: String) async throws -> String {
            asked.withLock { $0 += 1 }
            if notPublic.withLock({ $0 }) {
                throw ImageError.notOnRegistry(reference: reference, host: "registry-1.docker.io")
            }
            return digest.withLock { $0 }
        }
    }

    private final class Rebuilt: Sendable {
        private let names = Mutex<[String]>([])
        var all: [String] { names.withLock { $0 } }
        func add(_ name: String) { names.withLock { $0.append(name) } }
    }

    private struct Harness {
        let engine: FleetEngine
        let runtime: ImageUpdateRuntime
        let store: BakedImageStore
        let resolver: StubResolver
        let rebuilt: Rebuilt
    }

    private let image = makeTestConfig().image

    private func makeHarness(
        mode: ImageUpdateMode, quietMinutes: Int = 10, failUpdate: Bool = false, baked: String? = "sha256:aa"
    ) throws -> Harness {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("eiu-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let store = BakedImageStore(directory: dir)
        if let baked { store.recordBake(image: image, source: ImagePreparer.defaultSource, digest: baked) }
        let resolver = StubResolver()
        let rebuilt = Rebuilt()

        var config = makeTestConfig()
        config.imageUpdates = .init(mode: mode, checkIntervalHours: 24, quietMinutes: quietMinutes)
        var host = HealingHostActions.inert
        host.updateImage = { _, name in
            if failUpdate { throw EngineError.healingFailed("the bake failed") }
            rebuilt.add(name)
            return "rebuilt \(name)"
        }
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, _ in "test-token" }, watchdog: Watchdog(unwatchedGrace: .zero))
        dependencies.healingHost = host
        dependencies.healingTimings = HealingAgent.Timings(cooldown: 0, ageScale: 0, probeTTL: 0)
        dependencies.imageUpdates = ImageUpdateDependencies(
            store: store, resolver: resolver, markerURL: dir.appendingPathComponent("marker"))
        let engine = FleetEngine(
            config: config, github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: dependencies)
        return Harness(
            engine: engine, runtime: try XCTUnwrap(engine.imageUpdates), store: store, resolver: resolver,
            rebuilt: rebuilt)
    }

    private func imageUpdateAlert(_ engine: FleetEngine) async -> FleetStatusAlert? {
        await engine.status(includeUsage: false).alerts?.first { $0.source == "image-update" }
    }

    // MARK: - Check

    func testANewerDigestInNotifyModeRaisesAWarningAndChangesNothing() async throws {
        let h = try makeHarness(mode: .notify)

        await h.engine.checkImageUpdates(h.runtime)

        let alert = await imageUpdateAlert(h.engine)
        XCTAssertTrue(try XCTUnwrap(alert).message.contains(ImagePreparer.defaultSource), alert?.message ?? "")
        XCTAssertEqual(AlertSeverity.of(source: "image-update"), .warning)
        XCTAssertTrue(h.rebuilt.all.isEmpty)
    }

    func testTheAlertClearsOnceTheRegistryServesTheBakedDigestAgain() async throws {
        let h = try makeHarness(mode: .notify)
        await h.engine.checkImageUpdates(h.runtime)
        h.resolver.digest.withLock { $0 = "sha256:aa" }

        await h.engine.checkImageUpdates(h.runtime)

        let alert = await imageUpdateAlert(h.engine)
        XCTAssertNil(alert)
    }

    func testAnImageBakedBeforeDigestsWereRecordedIsNotCalledOutOfDate() async throws {
        let h = try makeHarness(mode: .notify, baked: nil)

        await h.engine.checkImageUpdates(h.runtime)

        let alert = await imageUpdateAlert(h.engine)
        XCTAssertNil(alert)
        XCTAssertEqual(h.store.record(for: image)?.current, "sha256:bb", "the first check only takes a baseline")
    }

    func testAnImageWithNoPublicRegistryEntryRaisesNoAlertAndQueuesNothing() async throws {
        let h = try makeHarness(mode: .approve)
        h.resolver.notPublic.withLock { $0 = true }

        await h.engine.checkImageUpdates(h.runtime)

        let alert = await imageUpdateAlert(h.engine)
        XCTAssertNil(alert, "not tracked is not a problem to warn about")
        XCTAssertEqual(h.store.record(for: image)?.current, "sha256:aa", "the record is left alone")
        XCTAssertTrue(h.rebuilt.all.isEmpty)
    }

    func testModeOffNeverAsksTheRegistry() async throws {
        let h = try makeHarness(mode: .off)

        await h.engine.checkImageUpdates(h.runtime)

        XCTAssertEqual(h.resolver.asked.withLock { $0 }, 0)
    }

    func testAnEngineWithoutRegistryAccessHasNoUpdateState() {
        let engine = FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(), ssh: FakeSSH(),
            host: testHost, dependencies: FleetEngine.Dependencies(tokenLoader: { _, _ in "t" }))
        XCTAssertNil(engine.imageUpdates)
        XCTAssertTrue(engine.imageUpdateSignals().isEmpty)
    }

    // MARK: - Approve

    func testApproveModeOffersTheRebuildAsAFixAndRunsItOnApproval() async throws {
        let h = try makeHarness(mode: .approve)
        await h.engine.checkImageUpdates(h.runtime)

        let signals = await h.engine.healingSignals(now: Date())
        XCTAssertEqual(signals.filter { $0.kind == .imageStale }.map(\.subject), [image])
        let notified = await imageUpdateAlert(h.engine)
        XCTAssertNil(notified, "approve mode does not also send the notify alert")

        await h.engine.healing.pass(actions: h.engine)
        let pending = await h.engine.healingStatus().pending
        XCTAssertEqual(pending.first?.remediation?.kind, .updateImage, "a rebuild waits for approval")

        try await h.engine.approveHealing(id: try XCTUnwrap(pending.first?.id))
        try await waitUntil(timeout: 5) { await h.engine.healingStatus().events.first?.outcome == .succeeded }

        XCTAssertEqual(h.rebuilt.all, [image])
        XCTAssertTrue(h.engine.imageUpdateSignals().isEmpty, "the image is no longer stale")
    }

    // MARK: - Auto

    func testAutoWaitsForAQuietQueueThenRebuilds() async throws {
        let h = try makeHarness(mode: .auto, quietMinutes: 10)
        await h.engine.checkImageUpdates(h.runtime)
        let start = Date()
        h.runtime.lastActivity.withLock { $0 = start }

        await h.engine.applyAutomaticUpdates(h.runtime, now: start.addingTimeInterval(5 * 60))
        XCTAssertTrue(h.rebuilt.all.isEmpty, "five quiet minutes is not ten")

        await h.engine.applyAutomaticUpdates(h.runtime, now: start.addingTimeInterval(11 * 60))
        XCTAssertEqual(h.rebuilt.all, [image])
    }

    func testABusyVMRestartsTheQuietClock() async throws {
        let h = try makeHarness(mode: .auto, quietMinutes: 10)
        let old = Date().addingTimeInterval(-3600)
        h.runtime.lastActivity.withLock { $0 = old }
        var busy = VMRecord(id: "kinhin-1700000000-aaaa0001", phase: .busy)
        busy.runtime = RuntimeID.tart.rawValue
        h.engine.store.upsert(busy)

        let now = Date()
        await h.engine.sampleActivity(h.runtime, now: now)

        XCTAssertEqual(h.runtime.lastActivity.withLock { $0 }, now)
    }

    func testAFailedAutomaticUpdateRaisesAnAlertAndTheImageStaysStale() async throws {
        let h = try makeHarness(mode: .auto, quietMinutes: 1, failUpdate: true)
        await h.engine.checkImageUpdates(h.runtime)
        h.runtime.lastActivity.withLock { $0 = Date().addingTimeInterval(-3600) }

        await h.engine.applyAutomaticUpdates(h.runtime, now: Date())

        let alert = await imageUpdateAlert(h.engine)
        XCTAssertTrue(try XCTUnwrap(alert).message.contains("automatic update failed"), alert?.message ?? "")
        XCTAssertEqual(h.runtime.stale.withLock { $0.count }, 1)
    }

    func testAnImageIsNeverRebuiltTwiceAtOnce() async throws {
        let h = try makeHarness(mode: .auto)
        h.runtime.updating.withLock { _ = $0.insert(image) }

        let detail = try await h.engine.updateImage(image)

        XCTAssertTrue(detail.contains("already being rebuilt"), detail)
        XCTAssertTrue(h.rebuilt.all.isEmpty)
    }
}
