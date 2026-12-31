import XCTest

@testable import KinhinKit

final class RelayWireTests: XCTestCase {
    private func object(_ text: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    // MARK: - Machine → gateway

    func testConnectIsTheFirstRequestWithEveryPool() throws {
        let facts = RelayFleetFacts(
            pools: [.tart: RelayPoolFacts(slots: 2, cpus: 4, memoryMB: 8192)], runnerVersion: "2.330.0")
        let connect = try XCTUnwrap(
            RelayPoolMap.connect(machineID: "m-1", facts: facts, kinhinVersion: "0.2.0", device: nil))
        let frame = try object(try RelayClientFrame.request(id: "0", tag: RelayProtocol.Tag.connect, connect).encoded())
        XCTAssertEqual(frame["_tag"] as? String, "Request")
        XCTAssertEqual(frame["id"] as? String, "0")
        XCTAssertEqual(frame["tag"] as? String, "Connect")
        XCTAssertEqual((frame["headers"] as? [Any])?.count, 0)
        let payload = try XCTUnwrap(frame["payload"] as? [String: Any])
        XCTAssertEqual(payload["protocol"] as? Int, 2)
        XCTAssertEqual(payload["machineId"] as? String, "m-1")
        XCTAssertEqual((payload["client"] as? [String: String])?["name"], "kinhin")
        XCTAssertEqual((payload["client"] as? [String: String])?["version"], "0.2.0")
        XCTAssertEqual(payload["capabilities"] as? [String], ["rotatesToken", "hearsWaiting", "jobFinished"])
        XCTAssertNil(payload["device"])
        let pool = try XCTUnwrap((payload["pools"] as? [[String: Any]])?.first)
        XCTAssertEqual(pool["id"] as? String, "tart")
        XCTAssertEqual(pool["os"] as? String, "macos")
        XCTAssertEqual(pool["slots"] as? Int, 2)
        XCTAssertEqual((pool["vm"] as? [String: Int])?["memoryGb"], 8)
    }

    func testOtherClientFrames() throws {
        let update = RelayJobUpdate(routeId: "r1", state: .declined, message: "full")
        let job = try object(try RelayClientFrame.request(id: "3", tag: "JobUpdate", update).encoded())
        XCTAssertEqual((job["payload"] as? [String: String])?["state"], "declined")
        XCTAssertNil((job["payload"] as? [String: Any])?["usage"])
        let saved = try object(RelayClientFrame.request(id: "4", tag: "TokenSaved").encoded())
        XCTAssertEqual((saved["payload"] as? [String: Any])?.isEmpty, true)
        XCTAssertEqual(try object(RelayClientFrame.ack(requestId: "0").encoded())["requestId"] as? String, "0")
        XCTAssertEqual(try object(RelayClientFrame.ping.encoded()).keys.sorted(), ["_tag"])
        XCTAssertEqual(
            (try object(RelayClientFrame.interrupt(requestId: "0").encoded())["interruptors"] as? [Any])?.count, 0)
    }

    // MARK: - Gateway → machine

    func testChunkItemsDecodeAndUnknownOnesAreSkipped() {
        let text = """
            {"_tag":"Chunk","requestId":"0","values":[
              {"type":"run","routeId":"r1","poolId":"tart","jitConfig":"abc","future":1,
               "job":{"name":"build","workflow":null,"repo":"o/r","url":"https://github.com/o/r","runAttempt":1,
                      "typicalMs":null,"savesCache":true}},
              {"type":"paused","paused":true,"by":"Sam","message":"Sam paused this machine."},
              {"type":"token","token":"t2"},
              {"type":"waiting","jobs":2,"queue":[{"repo":"o/r","since":5}],"spilled":[1],"message":"2 jobs wait."},
              {"type":"job_finished","routeId":"r1","jobId":9,"conclusion":"failure","message":"build failed"},
              {"type":"upgrade_required","minimum":"0.3.0","message":"Update kinhin."},
              {"type":"pool_changed"},
              {"type":"run","routeId":"r2"}
            ]}
            """
        guard case .success(.chunk(let id, let items, let dropped)) = RelayServerFrame.decode(text) else {
            return XCTFail("expected a chunk")
        }
        XCTAssertEqual(id, "0")
        XCTAssertEqual(dropped, 1, "the run without a config")
        XCTAssertEqual(items.count, 7)
        guard case .run(let run) = items[0] else { return XCTFail("expected a run") }
        XCTAssertEqual(run.poolId, "tart")
        XCTAssertTrue(run.savesCache)
        XCTAssertNil(run.job?.workflow)
        XCTAssertEqual(items[1], .paused(true, by: "Sam", message: "Sam paused this machine."))
        XCTAssertEqual(items[2], .token("t2"))
        XCTAssertEqual(
            items[3],
            .waiting(
                RelayWaiting(
                    jobs: 2, queue: [RelayQueueEntry(repo: "o/r", since: 5, name: nil, workflow: nil)], spilled: [1],
                    message: "2 jobs wait.")))
        XCTAssertEqual(
            items[4],
            .jobFinished(RelayFinishedJob(routeId: "r1", jobId: 9, conclusion: "failure", message: "build failed")))
        XCTAssertEqual(items[5], .upgradeRequired(minimum: "0.3.0", message: "Update kinhin."))
        XCTAssertEqual(items[6], .unknown(type: "pool_changed"))
    }

    func testExitsPongsAndOtherFrames() {
        XCTAssertEqual(
            RelayServerFrame.decode(#"{"_tag":"Exit","requestId":"1","exit":{"_tag":"Success"}}"#),
            .success(.exit(requestId: "1", failure: nil)))
        XCTAssertEqual(
            RelayServerFrame.decode(
                #"{"_tag":"Exit","requestId":2,"exit":{"_tag":"Failure","cause":[{"_tag":"Fail","error":{"_tag":"ProtocolError","code":"invalid_message","message":"bad"}}]}}"#
            ),
            .success(.exit(requestId: "2", failure: RelayProtocolError(code: "invalid_message", message: "bad"))))
        XCTAssertEqual(RelayServerFrame.decode(#"{"_tag":"Pong"}"#), .success(.pong))
        XCTAssertEqual(RelayServerFrame.decode(#"{"_tag":"Defect","defect":"x"}"#), .success(.unknown(tag: "Defect")))
        XCTAssertEqual(RelayServerFrame.decode("not json"), .failure(.invalidJSON))
        guard case .failure(.invalidFrame) = RelayServerFrame.decode(#"{"_tag":"Chunk"}"#) else {
            return XCTFail("a chunk without values is invalid")
        }
    }
}
