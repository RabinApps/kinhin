import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// The daemon owns the exporters: the app only reads their status over RPC, and with no daemon nothing exports.
@MainActor
final class TelemetryOwnershipTests: XCTestCase {
    private var dir: URL!
    private var fleet: FleetController!
    private let daemonReads = Locked(0)

    private nonisolated static let daemon = TelemetryStatus(
        enabled: true, signals: ["traces"], otlpProtocol: "grpc", endpoints: ["traces": "http://daemon:4317"],
        prometheus: "127.0.0.1:9464", jobAttributes: [], startedAt: nil, exportFailures: 0, lastFailureAt: nil,
        lastFailure: nil)

    override func setUp() async throws {
        try await super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-telemetry-own-\(UUID().uuidString)", isDirectory: true)
        fleet = FleetController()
        fleet.environment.daemonProbe = { false }
        let reads = daemonReads
        fleet.environment.daemonTelemetryStatus = {
            reads.withLock { $0 += 1 }
            return Self.daemon
        }
    }

    override func tearDown() async throws {
        fleet = nil
        try await super.tearDown()
    }

    private func attachDaemon() {
        fleet.backend = .daemon(RPCClient(socketURL: dir.appendingPathComponent("none.sock")))
    }

    func testDaemonBackendAsksTheDaemon() async {
        attachDaemon()
        let reading = await fleet.readTelemetry()
        XCTAssertEqual(reading, .daemon(Self.daemon))
    }

    func testDaemonThatCannotAnswerIsReportedNotHidden() async {
        attachDaemon()
        fleet.environment.daemonTelemetryStatus = { throw RPCError.rejected("this daemon predates telemetry status") }
        guard case .daemonUnreachable(let why) = await fleet.readTelemetry() else {
            return XCTFail("expected a failure")
        }
        XCTAssertTrue(why.contains("predates"), why)
    }

    func testNoFleetAsksNobody() async {
        var reading = await fleet.readTelemetry()
        XCTAssertEqual(reading, .noFleet)
        fleet.service = FakeFleetServing()
        reading = await fleet.readTelemetry()
        XCTAssertEqual(reading, .noFleet)
        XCTAssertEqual(daemonReads.withLock { $0 }, 0)
    }
}
