import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// A config reload never ends a job or an instance: a config that would is refused, and the old engine goes on.
final class ReloadGuardTests: XCTestCase {
    private var dir: URL!
    private var url: URL!
    private var store: FleetStore!
    private let tart = FakeTart()
    private let github = FakeGitHub()
    private let work = FakeGitHub()

    private static let config = """
        accounts:
          - {name: github, forge: github, scope: acme/widgets}
          - {name: work, forge: github, scope: bigco/api}
        labels: [kinhin]
        poll_interval: 60
        isolation: shared
        vm: {cpu: 4, memory_gb: 8, ephemeral: true}
        image: tahoe-base

        """
    private static let workAccount = "  - {name: work, forge: github, scope: bigco/api}\n"
    private static let withoutWork = config.replacingOccurrences(of: workAccount, with: "")

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-reload-guard-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("config.yaml")
        store = makeTestStore()
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: dir)
    }

    // MARK: - Fixtures

    /// An engine whose `work` account has a client of its own, so one account can fail alone.
    private func makeEngine(_ config: KinhinConfig, work: FakeGitHub? = nil) -> FleetEngine {
        let work = work ?? self.work
        let github = github
        var dependencies = FleetEngine.Dependencies(
            tokenLoader: { _, name in name }, lifecycleDrainTimeout: .milliseconds(200))
        dependencies.githubFactory = GitHubClientFactory { $0.token == "work" ? work : github }
        return FleetEngine(
            config: config, github: github, tart: tart, store: store, ssh: FakeSSH(), host: testHost,
            containerShell: FakeShell(), dependencies: dependencies)
    }

    private func parse(_ yaml: String) throws -> KinhinConfig { try ConfigLoader.parse(yaml, host: .macOS()) }

    /// A VM in the middle of a job of `account`; its runner is on both forges, whichever is asked.
    private func addBusyVM(_ id: String = "kinhin-live", account: String?) {
        tart.vms[id] = TartVM(name: id, source: "tahoe-base", status: "running")
        for forge in [github, work] {
            let next = forge.runnersByID.count + 1
            forge.runnersByID[next] = GHRunner(id: next, name: id, status: "online", busy: true, labels: nil)
        }
        store.upsert(record(id, .busy, account: account))
    }

    private func record(
        _ id: String, _ phase: VMPhase, account: String?, runtime: RuntimeID = .tart
    ) -> VMRecord {
        var record = VMRecord(id: id, phase: phase)
        record.platform = account
        record.runtimeID = runtime
        return record
    }

    private func reload(
        _ ref: Daemon.EngineRef, to yaml: String, work: FakeGitHub? = nil
    ) async throws -> RPCResponse {
        try yaml.write(to: url, atomically: true, encoding: .utf8)
        let replacement = makeEngine(try parse(yaml), work: work)
        return await Daemon.handle(
            .init(id: 1, method: .reloadConfig), engineRef: ref, configURL: url,
            engineFactory: { _ in replacement }, host: .macOS())
    }

    /// The old engine still serves, and one more pass of whichever engine is in charge leaves the VM alone.
    private func assertUntouched(
        _ ref: Daemon.EngineRef, _ engine: FleetEngine, _ note: String = "", file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        XCTAssertTrue(ref.engine === engine, "the old engine stays \(note)", file: file, line: line)
        XCTAssertEqual(ref.engine?.running, true, note, file: file, line: line)
        try await ref.engine?.reconcileOnce()
        await ref.engine?.settleDeletes()
        XCTAssertEqual(store.all.map(\.id), ["kinhin-live"], note, file: file, line: line)
        XCTAssertEqual(store.all.first?.phase, .busy, note, file: file, line: line)
        XCTAssertNotNil(tart.vms["kinhin-live"], "the VM is still there \(note)", file: file, line: line)
        XCTAssertEqual(tart.deleteCalls, [], note, file: file, line: line)
    }

    // MARK: - Accounts

    func testAConfigThatRemovesOrMovesAnAccountWithAJobIsRefused() async throws {
        addBusyVM(account: "work")
        let engine = makeEngine(try parse(Self.config))
        let ref = Daemon.EngineRef(engine)
        await engine.start()
        let moves = [
            ("removed", Self.workAccount, ""),
            ("renamed", "name: work", "name: office"),
            ("scope", "scope: bigco/api", "scope: bigco/web"),
            ("server", "scope: bigco/api", "scope: bigco/api, instance: \"https://ghe.example.com\""),
            ("forge", "name: work, forge: github", "name: work, forge: gitlab"),
        ]
        for (note, old, new) in moves {
            let yaml = Self.config.replacingOccurrences(of: old, with: new)
            XCTAssertNotEqual(yaml, Self.config, note)
            let response = try await reload(ref, to: yaml)
            XCTAssertFalse(response.ok, note)
            let why = response.error ?? ""
            XCTAssertTrue(why.contains("work (1 instance)") && why.contains("stop the fleet first"), "\(note): \(why)")
            try await assertUntouched(ref, engine, note)
        }
        await ref.engine?.detachKeepingInstances()
    }

    func testAnotherChangeStillKeepsTheJob() async throws {
        addBusyVM(account: "work")
        let engine = makeEngine(try parse(Self.config))
        let ref = Daemon.EngineRef(engine)
        await engine.start()
        let edits = [
            ("a changed size", "cpu: 4", "cpu: 6"),
            ("a lower capacity", "poll_interval: 60", "poll_interval: 60\nmax_runners: 1\nmin_runners: 0"),
            ("stricter isolation", "isolation: shared", "isolation: strict"),
            ("classic runners", "ephemeral: true", "ephemeral: false"),
            (
                "Tart switched off", "image: tahoe-base",
                "image: tahoe-base\nruntimes: {tart: {enabled: false}, default: docker}\ndocker: {image: ci}"
            ),
        ]
        for (note, old, new) in edits {
            let before = ref.engine
            let response = try await reload(ref, to: Self.config.replacingOccurrences(of: old, with: new))
            XCTAssertTrue(response.ok, "\(note): \(response.error ?? "")")
            let current = try XCTUnwrap(ref.engine)
            XCTAssertFalse(current === before, "\(note) needs a new engine")
            // A classic runner reads `ready` after a hand-over until a pass sees its job.
            try await current.reconcileOnce()
            await current.settleDeletes()
            XCTAssertEqual(store.all.first { $0.id == "kinhin-live" }?.phase.isActive, true, note)
            XCTAssertNotNil(tart.vms["kinhin-live"], note)
            XCTAssertEqual(tart.deleteCalls, [], note)
        }
        await ref.engine?.detachKeepingInstances()
    }

    func testAnAccountWithoutInstancesCanGo() async throws {
        addBusyVM(account: "github")
        for (id, phase) in [("kinhin-a", VMPhase.deleting), ("kinhin-b", .failed)] {
            store.upsert(record(id, phase, account: "work"))
        }
        let engine = makeEngine(try parse(Self.config))
        XCTAssertNil(engine.reloadRefusal(for: try parse(Self.withoutWork)))
        // Nor does a warm instance hold it: it belongs to no account yet.
        var warm = record("kinhin-warm", .warm, account: nil)
        warm.pooled = true
        store.upsert(warm)
        XCTAssertNil(engine.reloadRefusal(for: try parse(Self.withoutWork)))
    }

    func testAnInstanceOfNoKnownAccountHoldsEveryAccount() async throws {
        store.upsert(record("kinhin-live", .busy, account: nil))
        let engine = makeEngine(try parse(Self.config))
        let why = engine.reloadRefusal(for: try parse(Self.withoutWork))
        XCTAssertEqual(why?.contains("account not known (1 instance)"), true, why ?? "nil")
        XCTAssertNil(
            engine.reloadRefusal(for: try parse(Self.config.replacingOccurrences(of: "cpu: 4", with: "cpu: 6"))))
    }

    /// An account that the new engine cannot connect would have its busy instances failed and deleted.
    func testAnAccountThatDoesNotConnectKeepsTheOldEngine() async throws {
        addBusyVM(account: "work")
        let engine = makeEngine(try parse(Self.config))
        let ref = Daemon.EngineRef(engine)
        await engine.start()
        let down = FakeGitHub()
        down.permissionDenied = true
        let response = try await reload(
            ref, to: Self.config.replacingOccurrences(of: "cpu: 4", with: "cpu: 6"), work: down)
        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.error?.contains("did not connect: work (1 instance)"), true, response.error ?? "nil")
        try await assertUntouched(ref, engine)
        await ref.engine?.detachKeepingInstances()
    }

    /// One that appears while the old engine detaches is found too, and the old engine takes its fleet back.
    func testAnInstanceStartedDuringTheHandOverIsNotLost() async throws {
        let engine = makeEngine(try parse(Self.config))
        let replacement = makeEngine(try parse(Self.withoutWork))
        await engine.start()
        let live = record("kinhin-live", .busy, account: "work")
        engine.lifecycleTasks.withLock { [store, tart, work] tasks in
            tasks["kinhin-late"] = Task {
                // Ends when the detach cancels it.
                try? await Task.sleep(for: .seconds(60))
                tart.vms[live.id] = TartVM(name: live.id, source: "tahoe-base", status: "running")
                work.runnersByID[1] = GHRunner(id: 1, name: live.id, status: "online", busy: true, labels: nil)
                store?.upsert(live)
            }
        }
        let result = await engine.handOver(to: replacement)
        guard case .refused(let why) = result else { return XCTFail("\(result)") }
        XCTAssertTrue(why.contains("work (1 instance)"), why)
        XCTAssertFalse(replacement.running)
        XCTAssertNotNil(engine.reconcileTask, "the old engine scales again")
        try await assertUntouched(Daemon.EngineRef(engine), engine)
        await engine.detachKeepingInstances()
    }

    // MARK: - A fleet that is not running

    func testAFleetThatDidNotStartIsHeldAndAStoppedOneIsNot() async throws {
        addBusyVM(account: "work")
        github.permissionDenied = true
        work.permissionDenied = true
        let engine = makeEngine(try parse(Self.config))
        let ref = Daemon.EngineRef(engine)
        await engine.start()
        XCTAssertFalse(engine.running, "fixture: no forge answers")

        let refused = try await reload(ref, to: Self.withoutWork)
        XCTAssertFalse(refused.ok)
        XCTAssertTrue(ref.engine === engine)

        await engine.stop()
        // As one whose removal takes longer than the stop waits.
        store.upsert(record("kinhin-slow", .busy, account: "work"))
        let accepted = try await reload(ref, to: Self.withoutWork)
        XCTAssertTrue(accepted.ok, accepted.error ?? "")
        let second = try XCTUnwrap(ref.engine)
        XCTAssertFalse(second === engine)

        // The next engine knows that the fleet was stopped, too.
        store.upsert(record("kinhin-slow", .busy, account: "github"))
        let again = try await reload(ref, to: Self.config.replacingOccurrences(of: "acme/widgets", with: "acme/other"))
        XCTAssertTrue(again.ok, again.error ?? "")
        XCTAssertFalse(ref.engine === second)
    }

    // MARK: - Runtimes

    /// An engine without the runtime drops its records, so nobody watches or removes the instances any more.
    func testAConfigWithoutTheRuntimeOfAnInstanceIsRefused() throws {
        let sections: [(RuntimeID, String)] = [
            (.docker, "docker: {image: ci}\n"),
            (.appleContainer, "container: {image: ci}\n"),
            (.host, "runtimes:\n  routes:\n    - {pattern: acme/widgets, runtime: host, consent: true}\n"),
        ]
        for (runtime, section) in sections {
            store.replaceAll([record("kinhin-live", .busy, account: "github", runtime: runtime)])
            let engine = makeEngine(try parse(Self.config + section))
            let why = engine.reloadRefusal(for: try parse(Self.config))
            XCTAssertEqual(why?.contains("\(runtime.rawValue) (1 instance)"), true, why ?? "nil")
            XCTAssertNil(engine.reloadRefusal(for: try parse(Self.config + section)), "\(runtime)")
        }
        // Switched off, it keeps its runtime and its instances finish.
        store.replaceAll([record("kinhin-live", .busy, account: "github", runtime: .docker)])
        let engine = makeEngine(try parse(Self.config + "docker: {image: ci}\n"))
        XCTAssertNil(engine.reloadRefusal(for: try parse(Self.config + "docker: {image: ci, enabled: false}\n")))
    }
}
