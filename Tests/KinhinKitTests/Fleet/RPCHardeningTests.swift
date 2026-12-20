import XCTest

@testable import KinhinKit

/// Small RPC and attribution details: the ping reply's compatibility, the
/// accept loop's back-off, and the runner-name lookup.
final class RPCHardeningTests: XCTestCase {
    // MARK: - Ping

    func testPingReplyCarriesProtocolAndVersion() throws {
        let data = try JSONEncoder().encode(PingReply())
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["pong"] as? Bool, true)
        XCTAssertEqual(object["protocol"] as? Int, PingReply.currentProtocol)
        XCTAssertEqual(object["version"] as? String, kinhinVersion.current)
        XCTAssertEqual(object["capabilities"] as? [String], RPCMethod.allCases.map(\.rawValue))
    }

    func testAPreFieldDaemonsPongDecodesWithNilVersions() throws {
        let old = Data(#"{"pong":true}"#.utf8)
        let reply = try JSONDecoder().decode(PingReply.self, from: old)
        XCTAssertTrue(reply.pong)
        XCTAssertNil(reply.protocolVersion)
        XCTAssertNil(reply.version)
        XCTAssertNil(reply.capabilities)
    }

    func testAnOldClientsBooleanDictionaryDecodeStillSeesPong() throws {
        // Old clients only check `ok`; one that decoded `[String: Any]` keeps working too.
        let data = try JSONEncoder().encode(PingReply())
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["pong"] as? Bool, true)
    }

    // MARK: - Accept loop

    func testAcceptRetriesAtOnceOnlyForSignalsAndAbortedClients() {
        XCTAssertEqual(RPCServer.acceptRetryDelay(errno: EINTR, consecutiveFailures: 5), 0)
        XCTAssertEqual(RPCServer.acceptRetryDelay(errno: ECONNABORTED, consecutiveFailures: 5), 0)
    }

    func testAcceptBacksOffExponentiallyUpToASecondOnDescriptorExhaustion() {
        let delays = (1...10).map { RPCServer.acceptRetryDelay(errno: EMFILE, consecutiveFailures: $0) }
        XCTAssertEqual(delays.first, 0.05)
        XCTAssertEqual(delays[1], 0.1)
        XCTAssertEqual(delays.last, 1.0)
        XCTAssertEqual(delays, delays.sorted(), "the delay never shrinks within a streak")
    }

    // MARK: - Runner names

    func testRunnerNamesMapToTheirVM() {
        let ids: Set<String> = ["kinhin-1-aaaa", "kinhin-2-bbbb"]
        func vm(_ name: String) -> String? {
            FleetEngine.vmID(forRunnerName: name, among: ids)
        }
        XCTAssertEqual(vm("kinhin-1-aaaa"), "kinhin-1-aaaa")
        XCTAssertEqual(vm("kinhin-2-bbbb-r2"), "kinhin-2-bbbb")
        XCTAssertEqual(vm("kinhin-2-bbbb-r3"), "kinhin-2-bbbb", "runners outlive a lowered runners_per_vm")
        XCTAssertNil(vm("kinhin-2-bbbb-r0"))
        XCTAssertNil(vm("kinhin-9-zzzz-r1"), "unknown VM")
        XCTAssertNil(vm("someone-elses-runner"))
    }

    /// Container pool instances use the same `kinhin-<ts>-<hex>` ids and the same runner naming as Tart VMs, so their
    /// runners (including the `-rN` form of a multi-runner container) attribute to the record that owns them.
    func testContainerPoolRunnerNamesMapToTheirInstance() {
        let ids: Set<String> = ["kinhin-1796571261-b7a56709", "kinhin-1796571113-152e4218"]
        XCTAssertEqual(
            FleetEngine.vmID(forRunnerName: "kinhin-1796571261-b7a56709", among: ids), "kinhin-1796571261-b7a56709")
        XCTAssertEqual(
            FleetEngine.vmID(forRunnerName: "kinhin-1796571261-b7a56709-r1", among: ids), "kinhin-1796571261-b7a56709")
        XCTAssertEqual(FleetEngine.runnerIndex("kinhin-1796571261-b7a56709-r10"), 10)
        XCTAssertEqual(FleetEngine.runnerIndex("kinhin-1796571261-b7a56709"), 0)
    }
}
