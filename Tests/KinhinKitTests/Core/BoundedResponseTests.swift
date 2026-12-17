import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A hostile or broken server cannot make kinhin buffer an unbounded body: a declared length over the cap is refused
/// before the body arrives, and an endless (or understated) body is cut off and its transfer cancelled.
final class BoundedResponseTests: XCTestCase {
    private let megabyte = 1_048_576
    private let kilobyte = Data(repeating: 0x41, count: 1024)

    /// The tests that prove a transfer is cancelled while it streams. `FoundationNetworking` has no streaming read, so on
    /// Linux `boundedData` caps the body only after reading it (see `testLinuxRefusesAnOverCapBodyAfterTheRead`).
    private static let needsStreaming = [
        "testAnEndlessBodyIsCutOffAtTheCap", "testADeclaredLengthOverTheCapIsRefusedBeforeTheBody",
        "testForgeTransportCutsOffAnEndlessBodyWithoutRetrying", "testAPerCallCapCannotRaiseTheTransportCap",
        "testGitHubCutsOffAnEndlessBody", "testAJobLogIsCutOffAtItsCap",
        "testTheSignedLogDownloadOnAnotherHostIsCutOffToo", "testAnEndlessRepoFileIsAbortedPastTheLimit_",
        "testOllamaCutsOffAnEndlessReply", "testTheScaleSetClientCutsOffEveryEndlessAnswer",
        "testVersionFeedsAndRegistriesCutOffAnEndlessAnswer",
    ]

    override func setUpWithError() throws {
        try super.setUpWithError()
        #if canImport(FoundationNetworking)
            if Self.needsStreaming.contains(where: { name.contains($0) }) {
                throw XCTSkip(
                    "FoundationNetworking cannot cancel a transfer mid-stream; the cap applies after the read")
            }
        #endif
    }

    override func tearDown() {
        HostileProtocol.reset()
        super.tearDown()
    }

    #if canImport(FoundationNetworking)
        /// What Linux does guarantee: a body over the cap is refused, though only once it has been read.
        func testLinuxRefusesAnOverCapBodyAfterTheRead() async {
            HostileProtocol.install { _ in
                .respond(status: 200, headers: [:], body: Data(repeating: 0x41, count: 2 * 1_048_576))
            }
            do {
                _ = try await HostileProtocol.session().boundedData(
                    for: URLRequest(url: URL(string: "https://x.test/")!), maxBytes: 1_048_576)
                XCTFail("expected a refusal")
            } catch let error as ResponseTooLarge {
                XCTAssertEqual(error.limit, 1_048_576)
            } catch {
                XCTFail("expected ResponseTooLarge, got \(error)")
            }
        }
    #endif

    private func endless(chunk: Data? = nil, burst: Int? = nil) {
        let chunk = chunk ?? Data(repeating: 0x41, count: 64 * 1024)
        let burst = burst ?? megabyte + megabyte / 4
        HostileProtocol.install { _ in .endless(chunk: chunk, hardStop: 64 * 1_048_576, burst: burst) }
    }

    private func assertTransferCancelled(file: StaticString = #filePath, line: UInt = #line) async {
        do {
            try await waitUntil(timeout: 30) { HostileProtocol.endlessWasCancelled }
        } catch {
            XCTFail("the transfer must be cancelled", file: file, line: line)
        }
    }

    private func assertCutOff(
        under limit: Int, file: StaticString = #filePath, line: UInt = #line, _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("an endless body must fail", file: file, line: line)
        } catch is ResponseTooLarge {
        } catch {
            XCTFail("expected ResponseTooLarge, got \(error)", file: file, line: line)
        }
        await assertTransferCancelled(file: file, line: line)
        // Some slack: chunks already in flight when the cut-off happens still arrive.
        XCTAssertLessThan(HostileProtocol.bytesSent, limit + 32 * megabyte, file: file, line: line)
    }

    // MARK: - The helper

    func testAnEndlessBodyIsCutOffAtTheCap() async {
        endless()
        await assertCutOff(under: megabyte) {
            _ = try await HostileProtocol.session().boundedData(
                for: URLRequest(url: URL(string: "https://x.test/")!), maxBytes: megabyte)
        }
    }

    func testADeclaredLengthOverTheCapIsRefusedBeforeTheBody() async {
        HostileProtocol.install { _ in
            .respond(status: 200, headers: ["Content-Length": "\(100 * 1_048_576)"], body: Data("tiny".utf8))
        }
        do {
            _ = try await HostileProtocol.session().boundedData(
                for: URLRequest(url: URL(string: "https://x.test/")!), maxBytes: megabyte)
            XCTFail("expected a refusal")
        } catch let error as ResponseTooLarge {
            XCTAssertEqual(error.limit, megabyte)
        } catch {
            XCTFail("\(error)")
        }
    }

    func testABodyWithinTheCapIsReturnedWhole() async throws {
        let body = Data(repeating: 0x42, count: 5000)
        HostileProtocol.install { _ in .respond(status: 200, body: body) }
        let (data, response) = try await HostileProtocol.session().boundedData(
            for: URLRequest(url: URL(string: "https://x.test/")!), maxBytes: 5000)
        XCTAssertEqual(data, body)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
    }

    // MARK: - Forge transport (GitLab, Gitea, Bitbucket, ...)

    func testForgeTransportCutsOffAnEndlessBodyWithoutRetrying() async {
        endless()
        var transport = ForgeTransport(
            session: HostileProtocol.session(), forge: .gitlab, authorization: .privateToken("t"))
        transport.maxResponseBytes = megabyte
        transport.sleep = { _ in }
        await assertCutOff(under: megabyte) {
            _ = try await transport.send("GET", URL(string: "https://gitlab.example.com/api/v4/projects")!)
        }
        XCTAssertEqual(HostileProtocol.requests.count, 1, "a body that is too large is not a transient failure")
    }

    func testAPerCallCapCannotRaiseTheTransportCap() async {
        endless()
        var transport = ForgeTransport(
            session: HostileProtocol.session(), forge: .gitea, authorization: .giteaToken("t"))
        transport.maxResponseBytes = megabyte
        await assertCutOff(under: megabyte) {
            _ = try await transport.send(
                "GET", URL(string: "https://gitea.example.com/api/v1/x")!, maxBytes: 1_000 * megabyte)
        }
    }

    // MARK: - GitHub

    private func gitHub(scope: String = "acme/api") -> GitHubClient {
        // The production session settings, so redirects meet the real guard.
        var client = GitHubClient(
            credentials: GitHubCredentials(token: "t", scope: scope),
            session: ForgeHTTP.makeSession(
                requestTimeout: 20, resourceTimeout: 40, protocolClasses: [HostileProtocol.self]))
        client.retryPolicy = ForgeRetryPolicy(retries: 0, baseDelay: 0, sleep: { _ in })
        return client
    }

    func testGitHubCutsOffAnEndlessBody() async throws {
        endless()
        let client = gitHub()
        let request = try client.request(method: "GET", path: "/repos/acme/api/actions/runs")
        await assertCutOff(under: megabyte) {
            _ = try await client.send(request, maxBytes: megabyte)
        }
    }

    func testAJobLogIsCutOffAtItsCap() async {
        endless()
        var client = gitHub()
        client.maxLogBytes = megabyte
        await assertCutOff(under: megabyte) {
            _ = try await client.jobLog(repository: "acme/api", jobID: 1)
        }
    }

    func testTheSignedLogDownloadOnAnotherHostIsCutOffToo() async {
        HostileProtocol.install { request in
            request.url?.host == "blob.example.net"
                ? .endless(chunk: Data(repeating: 0x41, count: 64 * 1024), hardStop: 64 * 1_048_576)
                : .respond(status: 302, headers: ["Location": "https://blob.example.net/log?sig=x"])
        }
        var client = gitHub()
        client.maxLogBytes = megabyte
        await assertCutOff(under: megabyte) {
            _ = try await client.jobLog(repository: "acme/api", jobID: 1)
        }
        // The by-hand fetch carries no credential.
        XCTAssertNil(HostileProtocol.requests.last?.value(forHTTPHeaderField: "Authorization"))
    }

    /// The admin calls, the message poll and the acknowledgement each send their own request.
    func testTheScaleSetClientCutsOffEveryEndlessAnswer() async throws {
        let service = try XCTUnwrap(URL(string: "https://pipelines.actions.githubusercontent.com/p"))
        var client = GitHubScaleSetClient(
            credentials: GitHubCredentials(token: "t", scope: "acme/api"), session: HostileProtocol.session(),
            adminJwtProvider: { "jwt" }, actionsServiceURL: { service })
        client.maxResponseBytes = megabyte
        let session = GitHubScaleSetSession(
            sessionId: "s-1", messageQueueUrl: service.appendingPathComponent("queue"), messageQueueAccessToken: "q")
        let calls: [(String, (GitHubScaleSetClient) async throws -> Void)] = [
            ("statistics", { _ = try await $0.scaleSetStatistics(scaleSetId: 1) }),
            ("poll", { _ = try await $0.pollMessages(session: session, lastMessageId: nil, maxCapacity: 1) }),
            ("ack", { try await $0.ackMessage(session: session, messageId: "7") }),
        ]
        for (name, call) in calls {
            endless()
            await assertCutOff(under: megabyte) { try await call(client) }
            XCTAssertEqual(HostileProtocol.requests.count, 1, "\(name): too large is not transient")
        }
        // The bound did not shorten the long poll: the server holds one open for about 50 s.
        let production = GitHubScaleSetClient(credentials: GitHubCredentials(token: "t", scope: "acme/api"))
        XCTAssertEqual(production.pollSession.configuration.timeoutIntervalForRequest, 90)
    }

    func testVersionFeedsAndRegistriesCutOffAnEndlessAnswer() async throws {
        var feeds = RunnerVersionResolver(session: HostileProtocol.session())
        feeds.maxResponseBytes = megabyte
        endless()
        let feed = try XCTUnwrap(URL(string: "https://api.github.com/repos/o/r/releases/latest"))
        await assertCutOff(under: megabyte) { _ = try await feeds.fetch(url: feed) }

        var registry = RegistryDigestResolver(session: HostileProtocol.session())
        registry.maxResponseBytes = megabyte
        endless()
        do {
            _ = try await registry.resolveDigest("ghcr.io/owner/image:latest")
            XCTFail("an endless token answer must fail")
        } catch let error as ImageError {
            XCTAssertTrue(error.localizedDescription.contains("larger than"), error.localizedDescription)
        }
        await assertTransferCancelled()

        HostileProtocol.install { request in
            request.url?.path == "/token"
                ? .respond(status: 200, body: Data(#"{"token":"t"}"#.utf8))
                : .endless(chunk: Data(repeating: 0x41, count: 64 * 1024), hardStop: 64 * 1_048_576)
        }
        await assertCutOff(under: megabyte) { _ = try await registry.resolveDigest("ghcr.io/owner/image:latest") }
    }

    // MARK: - The repo's .kinhin file

    private func assertProjectFileCutOff(_ read: () async throws -> Data?) async {
        do {
            _ = try await read()
            XCTFail("an oversize file must fail")
        } catch let error as ConfigError {
            XCTAssertTrue("\(error)".contains("16 KB") || error.localizedDescription.contains("16 KB"), "\(error)")
        } catch {
            XCTFail("\(error)")
        }
        await assertTransferCancelled()
        XCTAssertLessThan(
            HostileProtocol.bytesSent, 2 * megabyte, "the read stops just past \(ProjectFileLoader.maxBytes) bytes")
        XCTAssertEqual(HostileProtocol.requests.count, 1)
    }

    func testAnEndlessRepoFileIsAbortedPastTheLimit_github() async {
        endless(chunk: kilobyte)
        let client = gitHub()
        await assertProjectFileCutOff { try await client.projectFile(repository: "acme/api", ref: "abc") }
    }

    func testAnEndlessRepoFileIsAbortedPastTheLimit_gitea() async {
        endless(chunk: kilobyte)
        let client = GiteaClient(
            credentials: GiteaCredentials(token: "t", scope: "acme/api", instance: "https://gitea.example.com"),
            session: HostileProtocol.session())
        await assertProjectFileCutOff { try await client.projectFile(repository: "acme/api", ref: "abc") }
    }

    func testAnEndlessRepoFileIsAbortedPastTheLimit_gitlab() async {
        endless(chunk: kilobyte)
        let client = GitLabClient(
            credentials: GitLabCredentials(token: "t", scope: "acme/api", instance: "https://gitlab.example.com"),
            session: HostileProtocol.session())
        await assertProjectFileCutOff { try await client.projectFile(repository: "acme/api", ref: "abc") }
    }

    func testAFileJustOverTheCapStillGetsTheLoadersMessage() async {
        HostileProtocol.install { _ in
            .respond(status: 200, body: Data(repeating: 0x23, count: ProjectFileLoader.maxBytes + 10))
        }
        let client = gitHub()
        do {
            let data = try await client.projectFile(repository: "acme/api", ref: "abc")
            XCTAssertThrowsError(try ProjectFileLoader.parse(try XCTUnwrap(data)))
        } catch {
            XCTFail("\(error)")
        }
    }

    func testAnOversizeFileFromAnyForgeIsNotCached() async throws {
        let github = FakeGitHub()
        github.projectFiles["acme/api@abc"] = Data(repeating: 0x23, count: ProjectFileLoader.fetchLimit + 1)
        let source = ProjectToolchainSource()
        let project = KinhinConfig.ProjectConfig(pattern: "acme/api", repoFile: true)
        let job = ForgeJob(
            name: "j", runnerName: nil, repository: "acme/api", sha: "abc", isFork: false, forkKnown: true)
        for _ in 0..<2 {
            let resolution = await source.resolve(job: job, forge: github, projects: [project])
            XCTAssertNotNil(resolution.warning, "the file is refused, with a warning")
        }
        XCTAssertEqual(github.projectFileCalls.count, 2, "a refused read is not remembered as an answer")
    }

    // MARK: - Ollama

    func testOllamaCutsOffAnEndlessReply() async {
        endless(burst: OllamaClient.maxResponseBytes + megabyte / 4)
        let client = OllamaClient(host: URL(string: "http://127.0.0.1:11434")!, session: HostileProtocol.session())
        do {
            _ = try await client.post("api/chat", body: Data("{}".utf8), timeout: 20)
            XCTFail("an endless reply must fail")
        } catch is ResponseTooLarge {
        } catch {
            XCTFail("\(error)")
        }
        await assertTransferCancelled()
    }
}
