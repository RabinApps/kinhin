import Foundation
import XCTest

@testable import KinhinKit

/// The sample state files in `Tests/Fixtures/state` (docs/state-format.md) load with the Swift stores and are written
/// back unchanged. A Rust implementation reads and writes the same samples. Regenerate them after a deliberate format
/// change with `KINHIN_RECORD_STATE_FIXTURES=1`.
final class StateFixtureTests: XCTestCase {
    private static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures/state")
    private static let recording = ProcessInfo.processInfo.environment["KINHIN_RECORD_STATE_FIXTURES"] != nil
    /// A fixed instant, so a recorded sample does not change from run to run.
    private let then = Date(timeIntervalSince1970: 1_797_000_000)
    private var directory = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-state-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)  // temp fixture; leftover is harmless
    }

    /// Puts the sample `name` at `path` in the temporary directory, runs `rewrite` (load with the store, save with the
    /// store) and compares the JSON. In recording mode `record` writes the file first and it replaces the sample.
    private func roundTrip(
        _ name: String, at path: String? = nil, record: () async throws -> Void, rewrite: () async throws -> Void
    ) async throws {
        let file = directory.appendingPathComponent(path ?? name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let sample = Self.fixtures.appendingPathComponent(name)
        if Self.recording {
            try await record()
            try FileManager.default.createDirectory(at: Self.fixtures, withIntermediateDirectories: true)
            try Data(contentsOf: file).write(to: sample)
        } else {
            try Data(contentsOf: sample).write(to: file)
        }
        try await rewrite()
        XCTAssertEqual(try json(file), try json(sample), name)
    }

    private func json(_ file: URL) throws -> NSObject {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSObject)
    }

    func testFleetRecords() async throws {
        var record = VMRecord(id: "kinhin-1797000000-a1b2", phase: .busy, createdAt: then)
        record.runnerName = record.id
        record.ip = "192.168.64.5"
        record.platform = "github"
        record.runtime = "tart"
        record.job = "build"
        record.cpus = 4
        record.memoryGB = 8
        record.repos = ["acme/web"]
        record.runningJobs = [RunningJobStamp(runner: record.id, job: "build", repo: "acme/web")]
        try await roundTrip("fleet.json") {
            FleetStore(directory: directory).upsert(record)
        } rewrite: {
            let store = FleetStore(directory: directory)
            store.upsert(try XCTUnwrap(store.all.first))
        }
    }

    func testBakedImages() async throws {
        try await roundTrip("baked-images.json") {
            let store = BakedImageStore(directory: directory)
            store.recordBake(image: "xcode", source: "ghcr.io/acme/xcode:latest", digest: "sha256:aa", now: then)
            store.recordToolchains(image: "xcode", source: "ghcr.io/acme/xcode:latest", toolchains: ["node@22"])
        } rewrite: {
            let store = BakedImageStore(directory: directory)
            let first = try XCTUnwrap(store.all.first)
            // Writes only on a change: take the toolchains off and put them back.
            store.recordToolchains(image: first.image, source: first.source, toolchains: nil)
            store.recordToolchains(image: first.image, source: first.source, toolchains: first.toolchains)
        }
    }

    func testProjectImages() async throws {
        let record = ProjectImageRecord(
            name: "tahoe-base-p3a9f12c4", key: "3a9f12c4", base: "tahoe-base", summary: "node@22", createdAt: then,
            lastUsedAt: then,
            toolchains: .init(KinhinConfig.ToolchainsConfig(specs: ["node@22"])), shareCache: true)
        try await roundTrip("project-images.json") {
            ProjectImageStore(directory: directory).upsert(record)
        } rewrite: {
            let store = ProjectImageStore(directory: directory)
            store.upsert(try XCTUnwrap(store.all.first))
        }
    }

    func testHealingJournal() async throws {
        let event = HealingEvent(
            id: "h-0000002a",
            signal: HealingSignal(
                kind: .instanceGone, subject: "kinhin-1797000000-a1b2", detail: "the instance is gone",
                evidence: .instanceStopped),
            remediation: Remediation(.recycleInstance, subject: "kinhin-1797000000-a1b2"), source: .playbook,
            outcome: .succeeded, detail: "recycled", at: then)
        let file = directory.appendingPathComponent("healing.json")
        try await roundTrip("healing.json") {
            HealingJournal(events: [event]).save(to: file)
        } rewrite: {
            HealingJournal.load(from: file, readOnly: true).save(to: file)
        }
    }

    func testRestartHandoff() async throws {
        let file = directory.appendingPathComponent("restart-handoff.json")
        try await roundTrip("restart-handoff.json") {
            try RestartHandoff(paused: true, stopped: false, writtenAt: then).write(to: file)
        } rewrite: {
            let handoff = try XCTUnwrap(RestartHandoff.take(from: file, now: then.addingTimeInterval(1)))
            try handoff.write(to: file)
        }
    }

    func testTaskState() async throws {
        let store = TaskStore(root: directory)
        let state = TaskScheduleState(
            nextRun: then.addingTimeInterval(3600), fingerprint: "0 3 * * * (Europe/Berlin)", lastRunID: "7b8236dd",
            lastStatus: .failed, lastRunAt: then, lastReason: .exited(code: 2))
        try await roundTrip("schedule.json") {
            try await store.saveScheduleStates(["nightly": state])
        } rewrite: {
            try await store.saveScheduleStates(await store.scheduleStates())
        }
        try await roundTrip("queue.json") {
            try await store.saveQueuedRuns(["nightly": [.init(trigger: .schedule, scheduledFor: then)]])
        } rewrite: {
            try await store.saveQueuedRuns(await store.queuedRuns())
        }
        try await roundTrip("disabled.json") {
            try await store.setEnabled("nightly", false)
        } rewrite: {
            let first = await store.disabledTasks().sorted().first
            try await store.setEnabled(try XCTUnwrap(first), false)
        }
        let run = TaskRunRecord(
            id: "7b8236dd", task: "nightly", trigger: .manual, startedAt: then,
            endedAt: then.addingTimeInterval(4), status: .failed, exitCode: 2, reason: .exited(code: 2),
            artifacts: ["report.json"])
        try await roundTrip("task-history.json", at: "history/nightly.json") {
            try await store.upsert(run)
        } rewrite: {
            let first = await store.history(of: "nightly").first
            try await store.upsert(try XCTUnwrap(first))
        }
    }

    func testScaleSetSession() async throws {
        let store = ScaleSetSessionStore(directory: directory, account: "my-team_2", scaleSet: "kinhin linux/arm")
        XCTAssertEqual(store.url.lastPathComponent, "scaleset-session-my-team_2-kinhin_linux_arm.json")
        let session = ScaleSetSessionStore.Record(
            scaleSetId: 5, sessionId: "0f8fad5b-d9cb-469f-a165-70867728950e", ownerName: "acme", createdAt: then)
        try await roundTrip("scaleset-session.json", at: store.url.lastPathComponent) {
            store.save(session)
        } rewrite: {
            store.save(try XCTUnwrap(store.load()))
        }
    }

    /// Both forms of the token file. The encrypted one differs with each write, so its tokens are compared.
    func testTokenFiles() async throws {
        let tokens = [
            "gitea-pat:main": "made-up-gitea/\"é", "github-pat": "made-up-github", "task:report": "made-up task",
        ]
        let key = [TokenFile.keyEnvironmentName: "made-up-key-material"]
        for (name, environment) in [("tokens-plain.json", [:]), ("tokens-encrypted.json", key)] {
            let sample = Self.fixtures.appendingPathComponent(name)
            var file = TokenFile.forService(name, directory: directory)
            file.environment = environment
            if Self.recording {
                for (account, token) in tokens { try file.set(token, account: account) }
                try Data(contentsOf: file.url).write(to: sample)
            } else {
                try Data(contentsOf: sample).write(to: file.url)
            }
            XCTAssertEqual(file.hasEnvelope, !environment.isEmpty, name)
            XCTAssertEqual(try file.entries(), tokens, name)
            try file.set("made-up-github", account: "github-pat")
            XCTAssertEqual(try file.entries(), tokens, name)
            if environment.isEmpty {
                XCTAssertEqual(try Data(contentsOf: file.url), try Data(contentsOf: sample), name)
            }
        }
    }

    /// The marker is an empty file with the name of the account.
    func testOneJobMarker() throws {
        let account = "my-team_2"
        let samples = Self.fixtures.appendingPathComponent("one-job-unenforced")
        if Self.recording { OneJobEnforcement.record(account: account, enforced: false, in: samples) }
        XCTAssertTrue(OneJobEnforcement.isUnenforced(account: account, in: samples))
        XCTAssertFalse(OneJobEnforcement.isUnenforced(account: "main", in: samples))
        OneJobEnforcement.record(account: account, enforced: false, in: directory)
        for folder in [samples, directory] {
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [account])
            XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(account)), Data())
        }
    }

    /// What a helper is started with and says about itself. It outlives the daemon, so the other engine reads both.
    func testOutsideRunner() async throws {
        let id = "kinhin-1797000000-a1b2"
        let spec = OutsideRunner.Spec(
            id: id, image: "kinhin-ci-linux", cpu: 4, memoryMB: 8192, diskGB: 40, reserveDiskGB: 20, tartPath: nil,
            bootTimeout: 120, program: "/opt/kinhin/bitbucket-runner", environment: .docker,
            containerPath: "/usr/bin/docker", platform: "linux/amd64")
        try await roundTrip("outside-spec.json", at: "\(id)/spec.json") {
            try OutsideRunner.prepare(spec, in: directory)
        } rewrite: {
            let file = OutsideRunner.directory(for: id, in: directory).appendingPathComponent("spec.json")
            let read = try JSONDecoder().decode(OutsideRunner.Spec.self, from: Data(contentsOf: file))
            XCTAssertEqual(read, spec)
            try OutsideRunner.prepare(read, in: directory)
        }
        let layout = try OutsideRunnerLayout(directory: OutsideRunner.directory(for: id, in: directory))
        let state = OutsideRunnerState(
            helper: .init(pid: 4242, startSeconds: 1_797_000_000, startMicroseconds: 250_000), runnerSince: then,
            ended: true)
        try await roundTrip("outside-state.json", at: "\(id)/state.json") {
            try state.write(layout)
        } rewrite: {
            let read = try XCTUnwrap(OutsideRunnerState.read(layout))
            XCTAssertEqual(read, state)
            try read.write(layout)
        }
    }

    /// The ledger's records are written and locked together, so the samples are checked through its readers: a lease
    /// and a ticket nobody holds locked read as a dead instance and a gone waiter.
    func testInstanceLedgerRecords() throws {
        for (folder, name) in [("leases", "lease.json"), ("waiting", "ticket.json")] {
            let target = directory.appendingPathComponent(folder)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            try Data(contentsOf: Self.fixtures.appendingPathComponent(name))
                .write(to: target.appendingPathComponent("kinhin-1797000000-a1b2.json"))
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let ticket = try decoder.decode(
            InstanceLedger.Ticket.self, from: Data(contentsOf: Self.fixtures.appendingPathComponent("ticket.json")))
        XCTAssertEqual(ticket.since, then)
        let dead = try InstanceLedger(directory: directory).entries().dead
        XCTAssertEqual(dead.map(\.name), ["kinhin-1797000000-a1b2"])
        XCTAssertEqual(dead.first?.since, then)
    }
}
