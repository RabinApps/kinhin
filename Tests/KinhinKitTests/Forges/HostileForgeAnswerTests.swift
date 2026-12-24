import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// What a hostile forge puts into an answer: ids that go into the next request's path, and error bodies that quote the
/// request's own credentials.
final class HostileForgeAnswerTests: XCTestCase {
    private static let hostileIDs = ["%zz", "a b", "../../x", "x?y", "x#y", "..", ".", "", "a/b", "a%2Fb", "é", "x\ny"]

    private let sent = Locked<[URL]>([])

    override func tearDown() {
        StubProtocol.handler = nil
        LogRedactor.forgetAllSecretsForTesting()
        super.tearDown()
    }

    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    private func answer(_ body: String, status: Int = 200) {
        let sent = sent
        sent.withLock { $0 = [] }
        StubProtocol.handler = { request in
            if let url = request.url { sent.withLock { $0.append(url) } }
            return (status, Data(body.utf8), [:])
        }
    }

    private func assertRefused(
        _ id: String, _ call: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            try await call()
            XCTFail("'\(id)' was used", file: file, line: line)
        } catch ForgeAPIError.decoding {
        } catch { XCTFail("'\(id)': \(error)", file: file, line: line) }
        XCTAssertEqual(sent.withLock { $0 }, [], "'\(id)' reached the network", file: file, line: line)
    }

    // MARK: - Ids in a path

    private func azure() -> AzureDevOpsClient {
        AzureDevOpsClient(
            credentials: AzureDevOpsCredentials(
                token: "pat", scope: "Mac Fleet", instance: "https://dev.azure.com/acme/"), session: session())
    }

    func testAnAzureProjectIDIsCheckedBeforeItGoesIntoAPath() async throws {
        answer(#"{"records":[]}"#)
        let client = azure()
        for id in Self.hostileIDs {
            await assertRefused(id) { _ = try await client.timeline(project: id, buildID: 1) }
            await assertRefused(id) { _ = try await client.build(project: id, buildID: 1) }
            await assertRefused(id) { _ = try await client.buildLog(project: id, buildID: 1, logID: 2) }
        }
        let guid = "6ce954b1-ce1f-45d1-b94d-e6bf2464ba2c"
        _ = try await client.timeline(project: guid, buildID: 1)
        XCTAssertEqual(sent.withLock { $0.first?.path }, "/acme/\(guid)/_apis/build/builds/1/timeline")
    }

    func testBuildkiteIDsAreCheckedBeforeTheyGoIntoAPath() async throws {
        answer("[]")
        let client = BuildkiteClient(
            credentials: BuildkiteCredentials(token: "bkua", scope: "acme/Mac Fleet"), session: session())
        let good = BuildkiteCluster(id: "3f6c1f0e-1d7a-4d3a-9d8e-0b5a9f2c7e11", name: "Mac Fleet")
        for id in Self.hostileIDs {
            let cluster = BuildkiteCluster(id: id, name: "Mac Fleet")
            await assertRefused(id) { _ = try await client.queues(cluster: cluster) }
            await assertRefused(id) { _ = try await client.agentTokens(cluster: cluster) }
            await assertRefused(id) { _ = try await client.createAgentToken(cluster: cluster, description: "d") }
            await assertRefused(id) { try await client.deleteAgentToken(cluster: cluster, id: "1") }
            await assertRefused(id) { try await client.deleteAgentToken(cluster: good, id: id) }
            await assertRefused(id) { try await client.stopAgent(id: id) }
        }
        // Names are encoded; the two that encoding leaves as they are would still climb the path.
        for name in ["..", "."] {
            await assertRefused(name) { _ = try await client.build(pipeline: name, number: 1) }
            await assertRefused(name) { _ = try await client.jobLog(pipeline: "p", build: 1, job: name) }
        }
        _ = try await client.queues(cluster: good)
        XCTAssertEqual(sent.withLock { $0.first?.path }, "/v2/organizations/acme/clusters/\(good.id)/queues")
    }

    // MARK: - Error bodies that quote the credential

    /// The token at every offset across the cut, plain, percent-encoded and as a Basic header.
    private func assertNoPiece(
        of token: String, cutAt limit: Int, file: StaticString = #filePath, line: UInt = #line,
        _ message: (String) async throws -> String
    ) async throws {
        LogRedactor.registerSecret(token)
        let basic = Data(":\(token)".utf8).base64EncodedString()
        let encoded = token.replacingOccurrences(of: "/", with: "%2F")
        for echoed in [token, encoded, basic] {
            for lead in [0, limit - 30, limit - 20, limit - 10] {
                let shown = try await message(String(repeating: ".", count: lead) + echoed + " rejected")
                XCTAssertTrue(
                    shown.contains("...") || lead == 0, "the body is in the message: \(shown)", file: file, line: line)
                for start in stride(from: 4, to: echoed.count - 10, by: 1) {
                    let piece = String(echoed.dropFirst(start).prefix(6))
                    XCTAssertFalse(shown.contains(piece), "\(lead): \(piece) in \(shown)", file: file, line: line)
                }
            }
        }
    }

    private static func failure(_ call: () async throws -> Void) async throws -> String {
        do { try await call() } catch { return "\(error)" }
        throw XCTSkip("the call did not fail")
    }

    private let token = "q7w1e/r9t2y4u6i8o0p3a5s7d9f1g"

    func testTheSharedTransportMasksAnEchoedTokenAcrossTheCut() async throws {
        let transport = ForgeTransport(session: session(), forge: .gitlab, authorization: .privateToken(token))
        for status in [400, 403] {
            try await assertNoPiece(of: token, cutAt: 300) { body in
                answer(body, status: status)
                return try await Self.failure {
                    _ = try await transport.send("GET", URL(string: "https://gitlab.example.com/x")!)
                }
            }
        }
    }

    func testTheGitHubClientsMaskAnEchoedTokenAcrossTheCut() async throws {
        let credentials = GitHubCredentials(token: token, scope: "acme/api")
        let client = GitHubClient(credentials: credentials, session: session())
        let service = try XCTUnwrap(URL(string: "https://pipelines.actions.githubusercontent.com/p"))
        let scaleSet = GitHubScaleSetClient(
            credentials: credentials, session: session(), adminJwtProvider: { "jwt" }, actionsServiceURL: { service })
        try await assertNoPiece(of: token, cutAt: 500) { body in
            answer(body, status: 422)
            return try await Self.failure { _ = try await client.fetchRegistrationToken() }
        }
        try await assertNoPiece(of: token, cutAt: 300) { body in
            answer(body, status: 422)
            return try await Self.failure { _ = try await client.jobLog(repository: "acme/api", jobID: 1) }
        }
        try await assertNoPiece(of: token, cutAt: 500) { body in
            answer(body, status: 409)
            return try await Self.failure { _ = try await scaleSet.scaleSetStatistics(scaleSetId: 1) }
        }
    }
}
