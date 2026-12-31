import XCTest

@testable import KinhinKit

/// kinhin's machine-socket shapes (`RelayWire`) against kinhin-relay's
/// vendored contract (Tests/RelayContract/machine-contract.json).
final class RelayContractTests: XCTestCase {
    private let facts = RelayFleetFacts(
        pools: [
            .tart: RelayPoolFacts(slots: 2, cpus: 4, memoryMB: 8192),
            .appleContainer: RelayPoolFacts(slots: 0, cpus: 2, memoryMB: 4096),
        ],
        runnerVersion: "2.330.0", disk: RelayStatus.Disk(freeMb: 240_000, totalMb: 1_000_000))

    func testTheContractIsVendored() {
        XCTAssertFalse(RelayContract.schemas.isEmpty, "Tests/RelayContract/machine-contract.json is missing")
        let protocolEnum =
            ((RelayContract.schemas["ConnectPayload"] as? [String: Any])?["properties"] as? [String: Any])
            .flatMap { ($0["protocol"] as? [String: Any])?["enum"] as? [Int] }
        XCTAssertEqual(protocolEnum, [RelayProtocol.version])
    }

    func testEveryRequestKinhinSendsConforms() throws {
        let connect = try XCTUnwrap(RelayPoolMap.connect(machineID: "m-1", facts: facts, kinhinVersion: "0.2.0"))
        let usage = RelayJobUsage(
            cpuP95: 0.4, cpuPeak: 0.9, memoryP95Mb: 3000, memoryPeakMb: 3500, cpus: 4, memoryMb: 8192, samples: 12)
        let cases: [(RelayClientFrame, String, String?)] = [
            (try .request(id: "0", tag: "Connect", connect), "SocketRequest", "ConnectPayload"),
            (
                try .request(
                    id: "1", tag: "Status",
                    RelayStatus(pools: [.init(id: "tart", running: 1)], runnerVersion: "2.331.0", disk: facts.disk)),
                "SocketRequest", "StatusPayload"
            ),
            (
                try .request(
                    id: "2", tag: "JobUpdate", RelayJobUpdate(routeId: "r", state: .finished, usage: usage)),
                "SocketRequest", "JobUpdatePayload"
            ),
            (.request(id: "3", tag: "TokenSaved"), "SocketRequest", nil),
            (.ack(requestId: "0"), "SocketAck", nil),
            (.interrupt(requestId: "0"), "SocketInterrupt", nil),
            (.ping, "SocketPing", nil),
        ]
        for (frame, schema, payloadSchema) in cases {
            let text = try frame.encoded()
            XCTAssertEqual(RelayContract.problems(text: text, against: schema), [], text)
            XCTAssertEqual(RelayContract.problems(text: text, against: "SocketClientFrame"), [], text)
            if let payloadSchema {
                let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
                XCTAssertEqual(RelayContract.problems(object["payload"] as Any, against: payloadSchema), [], text)
            }
        }
    }

    func testKinhinKnowsEveryStreamItemType() {
        let types = RelayContract.itemTypes
        XCTAssertEqual(Set(types), ["run", "paused", "token", "waiting", "job_finished", "upgrade_required"])
        for type in types {
            let decoded = RelayAssignment.decode(["type": type])
            if case .unknown = decoded { XCTFail("\(type) decodes as unknown") }
        }
    }

    func testTheTranscriptFixturesConformToo() throws {
        for transcript in try RelayTranscript.all() {
            for (index, step) in transcript.steps.enumerated() {
                if let frame = step["server"], step["offContract"] as? Bool != true {
                    XCTAssertEqual(
                        RelayContract.problems(frame, against: "SocketServerFrame"), [],
                        "\(transcript.name) step \(index)")
                }
            }
        }
    }
}
