import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class DecisionRecorderTests: XCTestCase {
    private var directory = FileManager.default.temporaryDirectory

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("recorder-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }

    private func lines(_ recorder: DecisionRecorder) throws -> [[String: Any]] {
        try String(contentsOf: recorder.url, encoding: .utf8).split(separator: "\n").map { line in
            let line = try JSONSerialization.jsonObject(with: Data(line.utf8))
            return try XCTUnwrap(line as? [String: Any])
        }
    }

    func testRecordsNothingUnlessAsked() {
        XCTAssertNil(DecisionRecorder.from(environment: [:]))
        XCTAssertNil(DecisionRecorder.from(environment: [DecisionRecorder.environmentKey: ""]))
        XCTAssertNil(FleetEngine.Dependencies().decisions)
    }

    func testAPlaceThatCannotBeWrittenIsNoRecorder() throws {
        try Data().write(to: directory)
        XCTAssertNil(DecisionRecorder.from(environment: [DecisionRecorder.environmentKey: directory.path]))
    }

    func testOnlyItsOwnerReadsATrace() throws {
        let recorder = try XCTUnwrap(
            DecisionRecorder.from(environment: [DecisionRecorder.environmentKey: directory.path]))
        XCTAssertEqual(try permissions(directory), 0o700)
        XCTAssertEqual(try permissions(recorder.url), 0o600)
        // Each engine has a file of its own.
        XCTAssertNotEqual(try DecisionRecorder(directory: directory).url, recorder.url)
    }

    func testAFolderOfTheUserKeepsItsPermissions() throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        _ = try DecisionRecorder(directory: directory)
        XCTAssertEqual(try permissions(directory), 0o755)
    }

    func testAFullTraceStopsBetweenTwoLines() throws {
        let recorder = try DecisionRecorder(directory: directory, maxBytes: 200)
        for failures in 1...20 { recorder.backoff(.docker, failures: failures, holdSeconds: 30) }
        let lines = try lines(recorder)
        XCTAssertFalse(lines.isEmpty)
        XCTAssertLessThan(lines.count, 20)
        XCTAssertLessThanOrEqual(try Data(contentsOf: recorder.url).count, 200)
        XCTAssertEqual(lines.first?["v"] as? Int, DecisionRecorder.version)
        XCTAssertEqual(lines.first?["kind"] as? String, "backoff")
    }

    func testWhatNoDecisionNeedsStaysOut() throws {
        var record = VMRecord(id: "kinhin-1717000000-a1b2c3d4", phase: .ready)
        record.ip = "192.168.64.5"
        record.job = "a secret job"
        record.error = "a secret error"
        record.repos = ["acme/secret"]
        let recorder = try DecisionRecorder(directory: directory)
        recorder.retire(record)
        let text = try String(contentsOf: recorder.url, encoding: .utf8)
        XCTAssertTrue(text.contains(record.id))
        XCTAssertFalse(text.contains("secret") || text.contains("192.168"), text)
    }

    /// Two of the same slot are planned and one is kept: one is skipped.
    func testSkipsEachSlotThatWasNotKept() throws {
        let slot = ScalePlan.Slot(account: "main", runtime: .docker)
        let recorder = try DecisionRecorder(directory: directory)
        recorder.skip([slot, slot], keeping: [slot], because: .disk)
        let lines = try lines(recorder)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual((lines.first?["body"] as? [String: Any])?["reason"] as? String, "disk")
    }

    /// The same config and queue with and without a recorder start the same.
    func testRecordingChangesNoDecision() async throws {
        let config = try ConfigLoader.parse(
            "accounts: [{name: main, forge: gitea, scope: acme/api, instance: 'https://main.example.com'}]\n"
                + "max_runners: 3\ndocker: {image: ci, max_slots: 3}\n", host: .linux)
        let entry = try XCTUnwrap(config.accounts.first)
        let jobs = (0..<5).map { ForgeJob(name: "job \($0)", runnerName: nil, repository: "acme/api") }
        var started: [[String]] = []
        for decisions in [nil, try DecisionRecorder(directory: directory)] {
            let shell = ContainerFakingShell()
            shell.setImages(["ci"])
            var dependencies = FleetEngine.Dependencies(
                tokenLoader: { _, _ in "t" }, lifecycleDrainTimeout: .milliseconds(100), spawnStagger: .zero)
            dependencies.isMacOSHost = false
            dependencies.dockerCLIExists = { _ in true }
            dependencies.decisions = decisions
            let state = directory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
            let store = FleetStore(directory: state)
            let engine = FleetEngine(
                config: config, github: FakeGitHub(), tart: FakeTart(), store: store, ssh: FakeSSH(),
                host: DecisionCorpus.host, containerShell: shell, dependencies: dependencies)
            engine.forgeState.withLock {
                $0.byPlatform = ["main": ScenarioForge(entry: entry, jobs: jobs, limitsRunners: true)]
            }
            try await engine.reconcileOnce()
            started.append(store.all.map { "\($0.platform ?? "") \($0.runtime ?? "") \($0.isolation ?? "")" })
            await engine.detachKeepingInstances()
        }
        XCTAssertEqual(started.first?.count, 3)
        XCTAssertEqual(started.first, started.last)
    }
}
