import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The client against the contract's recorded answers and errors.
final class RecipeClientTests: XCTestCase {
    private let workspace = FakeRecipeService.workspace

    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func client(_ handler: @escaping StubHandler) throws -> RecipeClient {
        StubProtocol.handler = handler
        return try RecipeClient(
            server: ProServer(), token: "test-token-123456",
            session: RecipeClient.makeSession(protocolClasses: [StubProtocol.self]), retryDelay: 0)
    }

    private func client(answering key: String, status: Int = 200) throws -> RecipeClient {
        let data = try ProContract.response(key)
        return try client { _ in (status, data, [:]) }
    }

    private func error(_ body: () async throws -> Void) async -> RecipeError? {
        do {
            try await body()
            return nil
        } catch {
            return error as? RecipeError
        }
    }

    // MARK: - Fixtures

    func testReadsEveryRecordedAnswer() async throws {
        let account = try await client(answering: "me").account()
        XCTAssertEqual(account.caller.name, "Sam")
        XCTAssertEqual(account.workspaces.map(\.role), ["owner", "member"])
        XCTAssertEqual(account.workspaces.map(\.name), ["Acme", nil])

        let recipes = try await client(answering: "recipes").recipes(in: workspace)
        XCTAssertEqual(recipes.map(\.name), ["xcode"])
        XCTAssertEqual(recipes.first?.latestVersion, 3)

        let versions = try await client(answering: "versions").versions(of: "xcode", in: workspace)
        XCTAssertEqual(versions.map(\.version), [3, 2])

        let download = try await client(answering: "document").download("Xcode", in: workspace)
        XCTAssertEqual(download.recipe, try ProContract.recipe("tart-macos"))

        let events = try await client(answering: "activity").activity(in: workspace)
        XCTAssertEqual(events.map(\.action), ["deleted", "read", "saved"])
        XCTAssertNil(events.first?.version)
    }

    func testSendsWhatTheContractAsksFor() async throws {
        let seen = Mutex<[URLRequest]>([])
        let recipe = try ProContract.recipe("docker-minimal")
        let document = try RecipeDocument(recipe)
        let answer = Data(
            """
            {"version":{"name":"ci","version":8,"sha256":"\(document.sha256)","createdAt":"x","createdBy":"y"},"new":1}
            """.utf8)
        let client = try client { request in
            seen.withLock { $0.append(request) }
            return (201, answer, [:])
        }
        let saved = try await client.save(recipe, name: "ci", parent: 7, in: workspace)
        XCTAssertTrue(saved.isNew)
        let request = try XCTUnwrap(seen.withLock { $0.first })
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://pro.kinhin.dev/api/images/v1/workspaces/\(workspace)/recipes/ci/versions")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token-123456")
        let body = try JSONSerialization.jsonObject(with: FakeRecipeService.body(of: request)) as? NSDictionary
        XCTAssertEqual(body, ["document": document.text, "sha256": document.sha256, "parent": 7])
    }

    // MARK: - Refused answers

    func testAnAnswerThatIsNotTheRecipeAskedForIsRefused() async throws {
        let fixture = try ProContract.cases().valid[2]
        func answer(name: String = "ci", version: Int = 2, sha256: String = fixture.sha256) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "version": ["name": name, "version": version, "sha256": sha256, "createdAt": "", "createdBy": ""],
                "document": fixture.document,
            ])
        }
        let cases: [(Data, (RecipeError?) -> Bool)] = [
            (try answer(sha256: String(repeating: "0", count: 64)), { $0 == .hashMismatch }),
            (try answer(name: "other"), { if case .unexpectedAnswer = $0 { true } else { false } }),
            (try answer(version: 3), { if case .unexpectedAnswer = $0 { true } else { false } }),
            (Data("<html>".utf8), { if case .unexpectedAnswer = $0 { true } else { false } }),
        ]
        for (index, (data, matches)) in cases.enumerated() {
            let client = try client { _ in (200, data, [:]) }
            let failure = await error { _ = try await client.download("ci", version: 2, in: self.workspace) }
            XCTAssertTrue(matches(failure), "case \(index): \(String(describing: failure))")
        }
    }

    func testAnAnswerOverTheSizeLimitIsRefused() async throws {
        let client = try client { _ in (200, Data(count: RecipeClient.maxResponseBytes + 1), [:]) }
        do {
            _ = try await client.account()
            XCTFail("read an endless answer")
        } catch { XCTAssertTrue(error is ResponseTooLarge, "\(error)") }
    }

    // MARK: - Errors

    func testEveryErrorCodeIsKnownAndShowsTheServersMessage() async throws {
        let contract = [
            (400, "INVALID_REQUEST"), (400, "HASH_MISMATCH"), (401, "UNAUTHENTICATED"), (403, "FORBIDDEN"),
            (404, "NOT_FOUND"), (405, "METHOD_NOT_ALLOWED"), (409, "VERSION_CONFLICT"), (409, "RECIPE_LIMIT"),
            (409, "MISSING_CHUNKS"), (409, "STORAGE_FULL"), (422, "INVALID_IMAGE"),
            (413, "PAYLOAD_TOO_LARGE"), (422, "INVALID_RECIPE"), (500, "INTERNAL_ERROR"),
            (503, "STORAGE_UNAVAILABLE"), (503, "SIGN_IN_UNAVAILABLE"),
        ]
        XCTAssertEqual(Set(contract.map(\.1)), Set(RecipeServiceFailure.Code.allCases.map(\.rawValue)))
        for (status, code) in contract {
            let client = try client { _ in FakeRecipeService.failure(status, code, message: "Because of \(code).") }
            guard case .service(let failure) = await error({ _ = try await client.account() }) else {
                XCTFail(code)
                continue
            }
            XCTAssertEqual(failure.code.rawValue, code)
            XCTAssertTrue(failure.explanation.hasPrefix("Because of \(code)."), failure.explanation)
        }
    }

    func testTheRecordedConflictNamesTheLatestVersion() async throws {
        let client = try client(answering: "conflict", status: 409)
        let recipe = try ProContract.recipe("docker-minimal")
        let failure = await error { _ = try await client.save(recipe, name: "x", parent: 3, in: self.workspace) }
        guard case .service(let conflict) = failure else { return XCTFail("\(String(describing: failure))") }
        XCTAssertEqual(conflict.code, .versionConflict)
        XCTAssertEqual(conflict.latestVersion, 4)
    }

    func testAnUnknownCodeOrAForeignBodyIsReadByItsStatus() {
        func failure(_ status: Int, _ body: String) -> RecipeServiceFailure {
            RecipeServiceFailure(status: status, body: Data(body.utf8))
        }
        let unknown = failure(403, #"{"error":{"code":"SEAT_LIMIT","message":"No seats left.","details":[1]}}"#)
        XCTAssertEqual(unknown.code, .forbidden)
        XCTAssertEqual(unknown.message, "No seats left.")
        XCTAssertEqual(failure(502, "<html>Bad gateway</html>").code, .internalError)
        XCTAssertEqual(failure(502, "<html>").message, "The server answered with status 502.")
        XCTAssertEqual(failure(401, "").code, .unauthenticated)
        // Either of the two 409s would be a guess, and a client acts on each.
        XCTAssertEqual(failure(409, "").code, .invalidRequest)
    }

    func testAServersMessageCannotDriveTheTerminalOrFloodIt() {
        let long = String(repeating: "a", count: 5000)
        let body = #"{"error":{"code":"FORBIDDEN","message":"\u001b[2Jno\#(long)"}}"#
        let failure = RecipeServiceFailure(status: 403, body: Data(body.utf8))
        XCTAssertFalse(failure.message.contains("\u{1B}"))
        XCTAssertLessThan(failure.message.count, 500)
    }

    // MARK: - Requests that are not made

    func testHostileNamesAndTokensNeverReachTheNetwork() async throws {
        let count = Mutex(0)
        let client = try client { _ in
            count.withLock { $0 += 1 }
            return (200, Data(), [:])
        }
        for name in ["../me", "a/b", "a?x", "%2e%2e", ""] {
            let byName = await error { try await client.delete(name, in: self.workspace) }
            let byWorkspace = await error { _ = try await client.recipes(in: name) }
            for failure in [byName, byWorkspace] {
                guard case .invalidName = failure else {
                    XCTFail("\(name): \(String(describing: failure))")
                    continue
                }
            }
        }
        XCTAssertEqual(count.withLock { $0 }, 0)
        for token in ["", "a b", "a\r\nHost: evil", "tøken"] {
            XCTAssertThrowsError(try RecipeClient(server: ProServer(), token: token)) {
                XCTAssertFalse($0.localizedDescription.contains("evil"))
            }
        }
    }

    // MARK: - Redirects and retries

    /// Over real sockets, because swift-corelibs-foundation traps on a stubbed redirect.
    func testARedirectToAnotherServerIsReportedAndNeverFollowed() async throws {
        let reached = Mutex(0)
        let thief = try LoopbackForgeServer { _ in
            reached.withLock { $0 += 1 }
            return (200, Data("{}".utf8), [:])
        }
        defer { thief.stop() }
        for status in [301, 302, 303, 307, 308] {
            let target = "\(thief.instance)/api/images/v1/me"
            let server = try LoopbackForgeServer { _ in (status, Data(), ["Location": target]) }
            defer { server.stop() }
            let client = try RecipeClient(server: ProServer(server.instance), token: "test-token-123456")
            let failure = await error { _ = try await client.account() }
            XCTAssertEqual(failure, .redirected(server: server.instance), "\(status)")
        }
        XCTAssertEqual(reached.withLock { $0 }, 0, "the token must stay with its server")
    }

    func testAnUnreachableServerIsNamed() async throws {
        let server = try LoopbackForgeServer { _ in (200, Data(), [:]) }
        let address = server.instance
        server.stop()
        try await Task.sleep(for: .milliseconds(200))
        let client = try RecipeClient(
            server: ProServer(address), token: "test-token-123456", session: RecipeClient.makeSession(), retryDelay: 0)
        guard case .unreachable(let named, _) = await error({ _ = try await client.account() }) else {
            return XCTFail("expected it to be unreachable")
        }
        XCTAssertEqual(named, address)
    }
}
