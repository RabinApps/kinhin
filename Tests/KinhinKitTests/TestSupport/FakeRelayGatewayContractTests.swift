import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Contract for `FakeRelayGateway` as a `RelaySocketConnecting`: for the cases
/// the listener tests rely on it must behave like `URLSessionRelaySocketConnector`
/// over a real gateway — frames it sends decode as real gateway frames, its
/// Chunks go to the latest Connect request, a refused upgrade throws an unauthorized `RelaySocketClose` (the real
/// connector maps HTTP 401 to that), a gateway close ends `receive` with the
/// close code, and a closed socket refuses to send.
final class FakeRelayGatewayContractTests: XCTestCase {
    private let url = URL(string: "wss://relay.example.com/api/machines/connect")!

    func testItsFramesAreRealGatewayFrames() async throws {
        let gateway = FakeRelayGateway()
        let socket = try await gateway.connect(url: url, token: "t")
        try await socket.send(RelayClientFrame.request(id: "7", tag: "Connect", ["protocol": 2]).encoded())
        gateway.stream([["type": "token", "token": "next"]])
        gateway.exit("7", failure: ("invalid_message", "bad"))
        let chunk = try await socket.receive()
        XCTAssertEqual(
            RelayServerFrame.decode(chunk), .success(.chunk(requestId: "7", items: [.token("next")], dropped: 0)))
        XCTAssertEqual(RelayContract.problems(text: chunk, against: "SocketServerFrame"), [])
        let exit = try await socket.receive()
        XCTAssertEqual(
            RelayServerFrame.decode(exit),
            .success(.exit(requestId: "7", failure: RelayProtocolError(code: "invalid_message", message: "bad"))))
        XCTAssertEqual(RelayContract.problems(text: exit, against: "SocketExit"), [])
        XCTAssertEqual(gateway.requests(tag: "Connect").map(\.id), ["7"])
    }

    func testFramesTheMachineSendsAreRecordedVerbatim() async throws {
        let gateway = FakeRelayGateway()
        let socket = try await gateway.connect(url: url, token: "t")
        let text = try RelayClientFrame.request(id: "1", tag: "TokenSaved").encoded()
        try await socket.send(text)
        XCTAssertEqual(gateway.sentText, [text])
        XCTAssertEqual(gateway.frames("Request").count, 1)
        XCTAssertEqual(gateway.connections.map(\.token), ["t"])
    }

    func testARefusedTokenIsAnUnauthorizedUpgrade() async {
        let gateway = FakeRelayGateway()
        gateway.refuse(token: "old")
        do {
            _ = try await gateway.connect(url: url, token: "old")
            XCTFail("expected a refusal")
        } catch let close as RelaySocketClose {
            XCTAssertTrue(close.unauthorized)
        } catch {
            XCTFail("unexpected \(error)")
        }
        XCTAssertFalse(gateway.isOpen)
    }

    func testAGatewayCloseEndsReceiveWithItsCodeAndStopsSends() async throws {
        let gateway = FakeRelayGateway()
        let socket = try await gateway.connect(url: url, token: "t")
        let receiving = Task { try await socket.receive() }
        try await Task.sleep(for: .milliseconds(20))
        gateway.close(code: RelaySocketClose.revoked, reason: "revoked")
        do {
            _ = try await receiving.value
            XCTFail("expected a close")
        } catch let close as RelaySocketClose {
            XCTAssertEqual(close.code, 4001)
            XCTAssertFalse(close.unauthorized)
        }
        XCTAssertFalse(gateway.isOpen)
        do {
            try await socket.send("{}")
            XCTFail("a closed socket must refuse to send")
        } catch is RelaySocketClose {}
    }

    func testRefuseNextConnectFailsOnceThenOpens() async throws {
        let gateway = FakeRelayGateway()
        gateway.refuseNextConnect(with: .dropped("down"))
        do {
            _ = try await gateway.connect(url: url, token: "t")
            XCTFail("expected a drop")
        } catch let close as RelaySocketClose {
            XCTAssertEqual(close.code, 1006)
        }
        _ = try await gateway.connect(url: url, token: "t")
        XCTAssertTrue(gateway.isOpen)
    }
}
