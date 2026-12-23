import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Counts `processSamples` calls (and can park them) behind an otherwise inert tart.
private final class CountingTart: TartControlling, Sendable {
    private let state = Mutex((calls: 0, release: true, cpuStep: 0.0, guestMB: Int?.none))
    /// CPU seconds added per `processSamples` call (0 = flat).
    func setCPUStep(_ step: Double) { state.withLock { $0.cpuStep = step } }
    func setGuestMB(_ mb: Int?) { state.withLock { $0.guestMB = mb } }
    private let memoryReads = Mutex<[String]>([])
    /// The VMs whose memory was read through the guest agent.
    var agentReads: [String] { memoryReads.withLock { $0 } }
    func guestMemoryUsedMB(of name: String) async -> Int? {
        memoryReads.withLock { $0.append(name) }
        return state.withLock { $0.guestMB }
    }
    var calls: Int { state.withLock { $0.calls } }
    func hold() { state.withLock { $0.release = false } }
    func release() { state.withLock { $0.release = true } }

    func processSamples(of names: [String]) async throws -> [String: ProcessSample] {
        state.withLock { $0.calls += 1 }
        while !state.withLock({ $0.release }) { try await Task.sleep(for: .milliseconds(5)) }
        let (calls, step) = state.withLock { ($0.calls, $0.cpuStep) }
        return Dictionary(
            uniqueKeysWithValues: names.map { ($0, ProcessSample(rssMB: 512, cpuSeconds: 1 + step * Double(calls))) })
    }

    func list() async throws -> [TartVM] { [] }
    func clone(source: String, to name: String) async throws {}
    func run(name: String, mounts: [String]) async throws {}
    func ip(of name: String, timeout: TimeInterval) async throws -> String { "" }
    func stop(name: String) async throws {}
    func delete(name: String) async throws {}
    func pull(image: String) async throws {}
    func createLinux(name: String) async throws {}
    func runWithDisk(name: String, isoPath: String) async throws {}
}

final class UsageSamplerTests: XCTestCase {
    private func makeSampler(_ tart: CountingTart, minInterval: Duration = .milliseconds(0)) -> UsageSampler {
        UsageSampler(
            tart: tart, ssh: FakeSSH(), shell: FakeShell(), tartMemoryMB: { 4096 }, minInterval: minInterval,
            maxStale: .seconds(30))
    }

    private let records = [VMRecord(id: "kinhin-1", phase: .ready, createdAt: Date())]

    func testConcurrentCallersShareOneSample() async {
        let tart = CountingTart()
        tart.hold()
        let sampler = makeSampler(tart)
        let records = records
        async let first = sampler.snapshot(for: records)
        async let second = sampler.snapshot(for: records)
        async let third = sampler.snapshot(for: records)
        try? await Task.sleep(for: .milliseconds(100))
        tart.release()
        let snapshots = await [first, second, third]
        XCTAssertEqual(tart.calls, 1, "one sample for all concurrent callers")
        XCTAssertTrue(snapshots.allSatisfy { $0.byInstance["kinhin-1"]?.memoryUsedMB == 512 })
    }

    func testAStaleSnapshotIsServedImmediatelyWhileItRefreshes() async throws {
        let tart = CountingTart()
        let sampler = makeSampler(tart)
        _ = await sampler.snapshot(for: records)  // warm
        XCTAssertEqual(tart.calls, 1)

        tart.hold()  // the refresh will park
        let started = ContinuousClock.now
        let stale = await sampler.snapshot(for: records)
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(500), "did not wait for the refresh")
        XCTAssertNotNil(stale.byInstance["kinhin-1"])
        try await waitUntil { tart.calls == 2 }
        tart.release()
    }

    func testTartCPUIsPercentOfTheVMsCoresAndMemoryComesFromTheGuest() async throws {
        let tart = CountingTart()
        tart.setGuestMB(1800)
        let sampler = UsageSampler(
            tart: tart, ssh: FakeSSH(), shell: FakeShell(), tartMemoryMB: { 8192 }, tartCPUCount: { 4 },
            minInterval: .milliseconds(0), maxStale: .milliseconds(0))
        _ = await sampler.snapshot(for: records)
        tart.setCPUStep(1000)  // far more than the wall time: must clamp
        let second = await sampler.snapshot(for: records)
        XCTAssertEqual(second.byInstance["kinhin-1"]?.cpuPercent, 100, "clamped to the VM's cores")
        XCTAssertEqual(second.byInstance["kinhin-1"]?.memoryUsedMB, 1800, "guest figure beats host RSS")
    }

    func testTartMemoryFallsBackToHostRSSWithoutAGuestReading() async {
        let sampler = makeSampler(CountingTart())
        let snapshot = await sampler.snapshot(for: records)
        XCTAssertEqual(snapshot.byInstance["kinhin-1"]?.memoryUsedMB, 512)
    }

    private func tartRecord(_ id: String, runners: Int?, ip: String? = "192.168.64.5") -> VMRecord {
        var record = VMRecord(id: id, phase: .ready)
        record.runtimeID = .tart
        record.runners = runners
        record.ip = ip
        return record
    }

    /// 65536 pages of 16 KiB.
    private let oneGigabyte = ShellResult(exitCode: 0, stdout: "16384\nPages active: 65536.\n", stderr: "")

    func testASharedGuestIsReadOverPinnedSSHAndTheOthersThroughTheAgent() async throws {
        let tart = CountingTart()
        tart.setGuestMB(1800)
        let ssh = FakeSSH()
        ssh.pinnedResult = oneGigabyte
        try await ssh.pinHostKey(vm: "kinhin-shared", publicKey: "ssh-ed25519 AAAA")
        let sampler = UsageSampler(tart: tart, ssh: ssh, shell: FakeShell(), tartMemoryMB: { 4096 })
        let snapshot = await sampler.snapshot(for: [
            tartRecord("kinhin-shared", runners: 2), tartRecord("kinhin-one", runners: 1),
            tartRecord("kinhin-old", runners: nil),
        ])
        XCTAssertEqual(snapshot.byInstance["kinhin-shared"]?.memoryUsedMB, 1024)
        XCTAssertEqual(snapshot.byInstance["kinhin-one"]?.memoryUsedMB, 1800)
        XCTAssertEqual(tart.agentReads.sorted(), ["kinhin-old", "kinhin-one"], "the stopped agent is never asked")
        XCTAssertEqual(
            ssh.pinnedExecs,
            [
                .init(
                    vm: "kinhin-shared", user: "admin", ip: "192.168.64.5", script: TartController.guestMemoryScript,
                    shell: .plain, timeout: 5)
            ])
        XCTAssertTrue(ssh.scripts.isEmpty, "never over a connection that may be unverified")
    }

    func testASharedGuestWithoutAPinAnAddressOrAnAnswerFallsBackToHostRSS() async throws {
        let tart = CountingTart()
        tart.setGuestMB(1800)
        let ssh = FakeSSH()
        ssh.pinnedResult = ShellResult(exitCode: 255, stdout: "", stderr: "Host key verification failed.")
        for vm in ["kinhin-noip", "kinhin-wrong"] { try await ssh.pinHostKey(vm: vm, publicKey: "ssh-ed25519 AAAA") }
        let sampler = UsageSampler(tart: tart, ssh: ssh, shell: FakeShell(), tartMemoryMB: { 4096 })
        let snapshot = await sampler.snapshot(for: [
            tartRecord("kinhin-nopin", runners: 2), tartRecord("kinhin-noip", runners: 2, ip: nil),
            tartRecord("kinhin-wrong", runners: 2),
        ])
        for id in ["kinhin-nopin", "kinhin-noip", "kinhin-wrong"] {
            XCTAssertEqual(snapshot.byInstance[id]?.memoryUsedMB, 512, id)
        }
        XCTAssertEqual(ssh.pinnedExecs.map(\.vm), ["kinhin-wrong"])
        XCTAssertTrue(ssh.scripts.isEmpty)
        XCTAssertTrue(tart.agentReads.isEmpty)
    }

    func testAFreshSnapshotCostsNoSample() async {
        let tart = CountingTart()
        let sampler = makeSampler(tart, minInterval: .seconds(60))
        _ = await sampler.snapshot(for: records)
        _ = await sampler.snapshot(for: records)
        XCTAssertEqual(tart.calls, 1)
    }

    /// Apple reports a cumulative `cpuUsageUsec`, never a rate: the sampler
    /// must turn the delta between polls into a live percentage.
    func testAppleContainerCPURisesFromItsCumulativeCounter() async throws {
        let shell = FakeShell()
        func stats(_ usec: Int) -> ShellResult {
            ShellResult(
                exitCode: 0,
                stdout:
                    #"[{"id":"kinhin-c","memoryUsageBytes":1073741824,"memoryLimitBytes":4294967296,"cpuUsageUsec":\#(usec)}]"#,
                stderr: "")
        }
        shell.responses = [stats(1_000_000), stats(4_000_000)]
        // maxStale 0: every snapshot waits for its own sample, so the
        // second one carries the counter delta (a non-zero maxStale would
        // serve the previous snapshot while refreshing in the background).
        let sampler = UsageSampler(
            tart: CountingTart(), ssh: FakeSSH(), shell: shell, tartMemoryMB: { 4096 },
            minInterval: .milliseconds(0), maxStale: .milliseconds(0),
            makeContainer: { ContainerManager(tool: $0, shell: $1, binary: "/usr/bin/container") })
        var record = VMRecord(id: "kinhin-c", phase: .ready, createdAt: Date())
        record.runtimeID = .appleContainer

        let first = await sampler.snapshot(for: [record])
        XCTAssertEqual(first.byInstance["kinhin-c"]?.memoryUsedMB, 1024)
        XCTAssertNil(first.byInstance["kinhin-c"]?.cpuPercent, "the first sample only starts the baseline")

        let second = await sampler.snapshot(for: [record])
        let cpu = try XCTUnwrap(second.byInstance["kinhin-c"]?.cpuPercent)
        XCTAssertGreaterThan(cpu, 0, "the counter delta reads as a live percentage")
    }

    func testStatusWithoutUsageSkipsSampling() async throws {
        let tart = FakeTart()
        let engine = FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: tart, store: makeTestStore(), ssh: FakeSSH(),
            host: testHost)
        let status = await engine.status(includeUsage: false)
        XCTAssertNil(status.host, "no host sample when usage is not wanted")
        let full = await engine.status()
        XCTAssertNotNil(full.host)
    }

    func testStatusRequestPayloadIsBackwardCompatible() async throws {
        let engine = FleetEngine(
            config: makeTestConfig(), github: FakeGitHub(), tart: FakeTart(), store: makeTestStore(),
            ssh: FakeSSH(), host: testHost)
        // No payload: the full status, as older clients ask.
        let plain = await Daemon.handle(RPCRequest(id: 1, method: .status), engine: engine, host: .macOS())
        XCTAssertTrue(plain.ok)
        let lean = await Daemon.handle(
            RPCRequest(
                id: 2, method: .status, payload: try JSONEncoder().encode(Daemon.StatusRequest(includeUsage: false))),
            engine: engine, host: .macOS())
        XCTAssertTrue(lean.ok)
        let leanStatus = try JSONDecoder().decode(FleetStatus.self, from: try XCTUnwrap(lean.payload))
        XCTAssertNil(leanStatus.host)
    }
}
