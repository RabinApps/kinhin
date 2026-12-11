import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A recording promotion hook.
private final class RecordingHook: CachePromotionHook, @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [CachePromotionRequest] = []
    let answer: Bool
    init(answer: Bool) { self.answer = answer }
    var requests: [CachePromotionRequest] { lock.withLock { seen } }
    func shouldPromote(_ request: CachePromotionRequest) async -> Bool {
        lock.withLock { seen.append(request) }
        return answer
    }
}

final class ToolchainCacheLayersTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-layers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)  // test scratch dir
    }

    private func layers(shell: ShellRunning, hook: CachePromotionHook = NeverPromote()) -> ToolchainCacheLayers {
        let base = root!
        return ToolchainCacheLayers(
            shell: shell, promotion: hook,
            root: { base.appendingPathComponent("layers", isDirectory: true) },
            seed: { scope in
                scope.map { base.appendingPathComponent("seed/\($0)", isDirectory: true) }
                    ?? base.appendingPathComponent("seed", isDirectory: true)
            })
    }

    /// Makes the directory a successful `cp` would have created.
    private func materialize(_ store: ToolchainCacheLayers, id: String) throws {
        try FileManager.default.createDirectory(at: store.layerURL(id: id), withIntermediateDirectories: true)
    }

    func testPrepareClonesTheSeedWithClonefile() async throws {
        let shell = FakeShell()
        let store = layers(shell: shell)
        let url = try await store.prepare(id: "kinhin-1", scope: nil, origin: .trusted)
        XCTAssertEqual(url, store.layerURL(id: "kinhin-1"))
        XCTAssertEqual(shell.calls, [["/bin/cp", "-c", "-R", root.appendingPathComponent("seed").path, url.path]])
    }

    func testPrepareClonesTheScopedSeedOnly() async throws {
        let shell = FakeShell()
        let store = layers(shell: shell)
        _ = try await store.prepare(id: "kinhin-1", scope: "proj-key", origin: .trusted)
        XCTAssertEqual(shell.calls.first?[3], root.appendingPathComponent("seed/proj-key").path)
    }

    func testPrepareFallsBackToAPlainCopyWhenCloningFails() async throws {
        let shell = FakeShell()
        shell.responses = [ShellResult(exitCode: 1, stdout: "", stderr: "clonefile failed")]
        let store = layers(shell: shell)
        _ = try await store.prepare(id: "kinhin-1", scope: nil, origin: .fork)
        XCTAssertEqual(
            shell.calls.map { Array($0.prefix(3)) },
            [["/bin/cp", "-c", "-R"], ["/bin/cp", "-R", root.appendingPathComponent("seed").path]])
    }

    func testPrepareThrowsWhenBothCopiesFail() async {
        let shell = FakeShell()
        shell.failAll = "no space"
        do {
            _ = try await layers(shell: shell).prepare(id: "kinhin-1", scope: nil, origin: .trusted)
            XCTFail("a runner must not boot without its cache layer")
        } catch let error as ContainerManagerError {
            XCTAssertTrue(error.localizedDescription.contains("no space"), error.localizedDescription)
        } catch {
            XCTFail("\(error)")
        }
    }

    func testAnExistingLayerIsReusedForRecovery() async throws {
        let shell = FakeShell()
        let store = layers(shell: shell)
        try materialize(store, id: "kinhin-1")
        let url = try await store.prepare(id: "kinhin-1", scope: nil, origin: .trusted)
        XCTAssertEqual(url, store.layerURL(id: "kinhin-1"))
        XCTAssertTrue(shell.calls.isEmpty, "nothing is cloned over a layer a booted guest may be using")
    }

    /// `cp -R` copies a symlink as a link, which would hand the guest the shared cache itself.
    func testASymlinkedSeedIsStillCopied() async throws {
        let manager = FileManager.default
        let real = root.appendingPathComponent("elsewhere", isDirectory: true)
        try manager.createDirectory(at: real, withIntermediateDirectories: true)
        try "seeded".write(to: real.appendingPathComponent("tool"), atomically: true, encoding: .utf8)
        try manager.createSymbolicLink(at: root.appendingPathComponent("seed"), withDestinationURL: real)
        let store = layers(shell: Shell())

        let layer = try await store.prepare(id: "kinhin-1", scope: nil, origin: .fork)
        XCTAssertEqual(try manager.attributesOfItem(atPath: layer.path)[.type] as? FileAttributeType, .typeDirectory)
        try "poisoned".write(to: layer.appendingPathComponent("tool"), atomically: true, encoding: .utf8)
        XCTAssertEqual(try String(contentsOf: real.appendingPathComponent("tool"), encoding: .utf8), "seeded")
    }

    func testIdsCannotEscapeTheLayerDirectory() {
        let store = layers(shell: FakeShell())
        XCTAssertEqual(store.layerURL(id: "../../etc").deletingLastPathComponent().lastPathComponent, "layers")
        XCTAssertEqual(ToolchainCacheLayers.safeName("kinhin-1_a.b"), "kinhin-1_a.b")
        XCTAssertEqual(ToolchainCacheLayers.safeName("a/b c"), "a_b_c")
    }

    // MARK: - Promotion

    func testTheDefaultNeverPromotesAndDeletesTheLayer() async throws {
        let shell = FakeShell()
        let store = layers(shell: shell)
        try materialize(store, id: "kinhin-1")
        await store.discard(id: "kinhin-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.layerURL(id: "kinhin-1").path))
        XCTAssertTrue(shell.calls.isEmpty, "no merge into the seed")
        let neverPromote = await NeverPromote().shouldPromote(
            CachePromotionRequest(instanceID: "x", scope: nil, origin: .trusted, layer: root, seed: root))
        XCTAssertFalse(neverPromote)
    }

    func testAHookThatSaysYesMergesWithoutOverwriting() async throws {
        let shell = FakeShell()
        let hook = RecordingHook(answer: true)
        let store = layers(shell: shell, hook: hook)
        _ = try await store.prepare(id: "kinhin-1", scope: "proj", origin: .trusted)
        try materialize(store, id: "kinhin-1")
        shell.responses = []
        await store.discard(id: "kinhin-1")
        let request = try XCTUnwrap(hook.requests.first)
        XCTAssertEqual(request.instanceID, "kinhin-1")
        XCTAssertEqual(request.scope, "proj")
        XCTAssertEqual(request.origin, .trusted)
        XCTAssertEqual(request.seed.path, root.appendingPathComponent("seed/proj").path)
        let merge = try XCTUnwrap(shell.calls.last)
        XCTAssertEqual(
            merge, ["/bin/cp", "-R", "-n", store.layerURL(id: "kinhin-1").path + "/.", request.seed.path])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.layerURL(id: "kinhin-1").path))
    }

    func testAHookThatSaysNoLeavesTheSeedAlone() async throws {
        let shell = FakeShell()
        let hook = RecordingHook(answer: false)
        let store = layers(shell: shell, hook: hook)
        try materialize(store, id: "kinhin-1")
        await store.discard(id: "kinhin-1")
        XCTAssertEqual(hook.requests.count, 1)
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testALayerWithNoRecordedOriginReadsAsUnknown() async throws {
        let hook = RecordingHook(answer: false)
        let store = layers(shell: FakeShell(), hook: hook)
        try materialize(store, id: "kinhin-1")  // never prepared here, so no metadata
        await store.discard(id: "kinhin-1")
        XCTAssertEqual(hook.requests.first?.origin, .unknown)
    }

    func testAFailedMergeStillRemovesTheLayer() async throws {
        let shell = FakeShell()
        let store = layers(shell: shell, hook: RecordingHook(answer: true))
        try materialize(store, id: "kinhin-1")
        shell.failAll = "disk full"
        await store.discard(id: "kinhin-1")
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.layerURL(id: "kinhin-1").path))
    }

    func testDiscardingAMissingLayerDoesNothing() async {
        let shell = FakeShell()
        await layers(shell: shell, hook: RecordingHook(answer: true)).discard(id: "gone")
        XCTAssertTrue(shell.calls.isEmpty)
    }
}
