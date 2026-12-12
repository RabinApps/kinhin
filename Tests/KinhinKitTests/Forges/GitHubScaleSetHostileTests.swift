import Foundation
import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The scale-set client takes URLs and ids from server replies and sends a bearer token to them: a hostile
/// reply must not be able to aim the token at an unrelated host or rewrite a request path.
final class GitHubScaleSetHostileTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeClient(
        instance: String? = nil, service: String = "https://pipelines.actions.githubusercontent.com/p"
    )
        -> GitHubScaleSetClient
    {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let serviceURL = URL(string: service)!
        return GitHubScaleSetClient(
            credentials: GitHubCredentials(token: "pat", scope: "acme/widgets", instance: instance),
            session: URLSession(configuration: configuration),
            adminJwtProvider: { "jwt" },
            actionsServiceURL: { serviceURL })
    }

    private func session(queue: String, id: String = "11111111-2222-3333-4444-555555555555") -> GitHubScaleSetSession {
        GitHubScaleSetSession(
            sessionId: id, messageQueueUrl: URL(string: queue)!, messageQueueAccessToken: "queue-secret")
    }

    private static let hostileQueues = [
        "http://pipelines.actions.githubusercontent.com/q",
        "file:///etc/passwd",
        "javascript:alert(1)",
        "ftp://pipelines.actions.githubusercontent.com/q",
        "https://user:pw@pipelines.actions.githubusercontent.com/q",
        "https://pipelines.actions.githubusercontent.com:8443/q",
        "https://127.0.0.1/q",
        "https://169.254.169.254/latest/meta-data",
        "https://[::1]/q",
        "https://2130706433/q",
        "https://localhost/q",
        "https://evil.example/q",
        "https://actions.githubusercontent.com.evil.example/q",
        "https://evilgithub.com/q",
        "https://pipelines.actions.githubusercontent.com@evil.example/q",
        "https://pipelines.actions.githubusercontent.com/../../q",
    ]

    func testQueueTokenNeverReachesAnUntrustedQueueURL() async throws {
        let sent = Locked(0)
        StubProtocol.handler = { _ in
            sent.withLock { $0 += 1 }
            return (202, Data(), [:])
        }
        let client = makeClient()
        for queue in Self.hostileQueues {
            let hostile = session(queue: queue)
            do {
                _ = try await client.pollMessages(session: hostile, lastMessageId: nil, maxCapacity: 1)
                XCTFail("poll must refuse \(queue)")
            } catch GitHubError.scaleSetMessageServiceFailure {
            } catch {
                XCTFail("\(queue): unexpected \(error)")
            }
            do {
                try await client.ackMessage(session: hostile, messageId: "1")
                XCTFail("ack must refuse \(queue)")
            } catch GitHubError.scaleSetMessageServiceFailure {
            } catch {
                XCTFail("\(queue): unexpected \(error)")
            }
        }
        XCTAssertEqual(sent.withLock { $0 }, 0, "no request, so no token, left the process")
    }

    func testLegitimateQueueHostsStillWork() async throws {
        StubProtocol.handler = { _ in (202, Data(), [:]) }
        for (instance, queue) in [
            (nil, "https://pipelinesghubeus6.actions.githubusercontent.com/abc/_apis/runtime/x"),
            (nil, "https://pipelinesghubeus6.actions.githubusercontent.com:443/abc"),
            ("https://ghes.corp.example", "https://ghes.corp.example/_services/pipelines/abc"),
            ("https://acme.ghe.com", "https://actions.acme.ghe.com/abc"),
        ] as [(String?, String)] {
            let messages = try await makeClient(instance: instance).pollMessages(
                session: session(queue: queue), lastMessageId: nil, maxCapacity: 1)
            XCTAssertTrue(messages.isEmpty, queue)
        }
    }

    func testEnterpriseQueueMayNotLeaveItsInstance() async throws {
        StubProtocol.handler = { _ in (202, Data(), [:]) }
        let client = makeClient(instance: "https://acme.ghe.com")
        do {
            _ = try await client.pollMessages(
                session: session(queue: "https://actions.other.ghe.com/q"), lastMessageId: nil, maxCapacity: 1)
            XCTFail("another tenant's host must not get this tenant's queue token")
        } catch GitHubError.scaleSetMessageServiceFailure {}
    }

    func testAdminTokenNeverReachesAnUntrustedActionsServiceURL() async throws {
        let sent = Locked<[URL]>([])
        StubProtocol.handler = { request in
            sent.withLock { $0.append(request.url!) }
            return (200, Data(), [:])
        }
        for service in [
            "http://pipelines.actions.githubusercontent.com/p",
            "https://evil.example/p",
            "https://user:pw@pipelines.actions.githubusercontent.com/p",
            "https://pipelines.actions.githubusercontent.com:9/p",
            "https://169.254.169.254/p",
            "https://pipelines.actions.githubusercontent.com/../p",
        ] {
            do {
                _ = try await makeClient(service: service).scaleSetStatistics(scaleSetId: 1)
                XCTFail("admin call must refuse \(service)")
            } catch GitHubError.http(0, _) {
            } catch {
                XCTFail("\(service): unexpected \(error)")
            }
        }
        XCTAssertTrue(sent.withLock { $0 }.isEmpty)
    }

    func testHostileSessionIdsCannotRewriteThePath() async throws {
        let sent = Locked<[URL]>([])
        StubProtocol.handler = { request in
            sent.withLock { $0.append(request.url!) }
            return (200, Data(), [:])
        }
        let client = makeClient()
        for id in ["../x", "..", ".", "a/b", "a?b=1", "a#b", "%2e%2e", "a%2fb", "a\nb", "a b", "", "x\r\nHost: evil"] {
            do {
                _ = try await client.refreshSession(scaleSetId: 3, sessionId: id)
                XCTFail("refresh must refuse \(id.debugDescription)")
            } catch GitHubError.scaleSetMessageServiceFailure {
            } catch {
                XCTFail("\(id.debugDescription): unexpected \(error)")
            }
            do {
                try await client.deleteSession(scaleSetId: 3, sessionId: id)
                XCTFail("delete must refuse \(id.debugDescription)")
            } catch GitHubError.scaleSetMessageServiceFailure {
            } catch {
                XCTFail("\(id.debugDescription): unexpected \(error)")
            }
        }
        XCTAssertTrue(sent.withLock { $0 }.isEmpty)
    }

    func testHostileAckMessageIdsAreRefused() async throws {
        StubProtocol.handler = { _ in (204, Data(), [:]) }
        let client = makeClient()
        for id in ["../x", "1/2", "1?x=y", "1#", "%2e%2e", "1\n2", ""] {
            do {
                try await client.ackMessage(
                    session: session(queue: "https://pipelines.actions.githubusercontent.com/m"), messageId: id)
                XCTFail("ack must refuse \(id.debugDescription)")
            } catch GitHubError.scaleSetMessageServiceFailure {}
        }
    }

    func testAGuidSessionIdIsAccepted() async throws {
        let sent = Locked<[String]>([])
        StubProtocol.handler = { request in
            sent.withLock { $0.append(request.url!.path) }
            return (204, Data(), [:])
        }
        try await makeClient().deleteSession(scaleSetId: 3, sessionId: "11111111-2222-3333-4444-555555555555")
        XCTAssertEqual(
            sent.withLock { $0 }, ["/p/_apis/runtime/runnerscalesets/3/sessions/11111111-2222-3333-4444-555555555555"])
    }
}
