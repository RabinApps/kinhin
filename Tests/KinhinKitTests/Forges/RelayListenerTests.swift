import XCTest

@testable import KinhinKit

/// The listener's pure rules; its socket behavior is covered by `RelayTranscriptReplayTests`.
final class RelayListenerTests: XCTestCase {
    func testBackoffGrowsAndIsCapped() {
        XCTAssertEqual(RelayListener.backoff(attempt: 1, jitter: 0.5), .seconds(1))
        XCTAssertEqual(RelayListener.backoff(attempt: 3, jitter: 0.5), .seconds(4))
        XCTAssertEqual(RelayListener.backoff(attempt: 20, jitter: 0.5), .seconds(30))
        XCTAssertEqual(RelayListener.backoff(attempt: 1, jitter: 0), .milliseconds(750))
        XCTAssertEqual(RelayListener.backoff(attempt: 20, jitter: 1), .milliseconds(37_500))
    }

    func testWhichClosesEndTheConnectionForGood() {
        func close(_ code: Int, _ reason: String = "", unauthorized: Bool = false) -> RelaySocketClose {
            RelaySocketClose(code: code, reason: reason, unauthorized: unauthorized)
        }
        let refused = RelayProtocolError(code: "version_mismatch", message: "protocol 2 only")
        XCTAssertEqual(RelayListener.terminalError(for: close(4001), protocolError: nil, minimum: nil), .revoked)
        XCTAssertEqual(RelayListener.terminalError(for: close(4002), protocolError: nil, minimum: nil), .replaced)
        XCTAssertEqual(
            RelayListener.terminalError(for: close(4003), protocolError: nil, minimum: "0.3.0"),
            .updateRequired(minimum: "0.3.0"))
        XCTAssertEqual(
            RelayListener.terminalError(for: close(1008), protocolError: refused, minimum: nil),
            .rejected("protocol 2 only"))
        XCTAssertEqual(
            RelayListener.terminalError(for: close(1006, unauthorized: true), protocolError: nil, minimum: nil),
            .revoked)
        XCTAssertNil(RelayListener.terminalError(for: close(4000), protocolError: nil, minimum: nil))
        XCTAssertNil(RelayListener.terminalError(for: close(1006), protocolError: nil, minimum: nil))
    }

    func testTheHeartbeatIsNeverSlowerThanTheGatewayAllows() async {
        let listener = RelayListener(
            account: "relay",
            credentials: RelayCredentials(
                server: URL(string: "https://relay.example.com")!, machineID: "m", token: "t"),
            connector: URLSessionRelaySocketConnector(), facts: { RelayFleetFacts(pools: [:], runnerVersion: "x") },
            saveToken: { _ in }, heartbeat: .seconds(120))
        let heartbeat = await listener.heartbeat
        XCTAssertEqual(heartbeat, .seconds(30))
    }
}
