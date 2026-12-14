import Foundation
import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Hostile values a forge server or a config can hand the clients: pagination headers and links, labels,
/// job URLs, instance URLs, tokens and JSON of the wrong shape. Each must end in a bounded request, a
/// thrown error or a clamped value, never in an injected request part, a loop or a crash.
final class HostileForgeInputTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private var session: URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    // MARK: - GitLab X-Next-Page

    private static func gitlab(_ session: URLSession) -> GitLabClient {
        GitLabClient(
            credentials: GitLabCredentials(token: "t", scope: "acme/api", instance: "https://gitlab.example.com"),
            session: session)
    }

    /// Serves a full page whose `X-Next-Page` is `header`, and records each request's `page` query value.
    private func serveRunners(nextPage: @escaping @Sendable (Int) -> String?) -> Locked<[String]> {
        let pages = Locked<[String]>([])
        StubProtocol.handler = { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let page = items.first { $0.name == "page" }?.value ?? ""
            pages.withLock { $0.append(page) }
            var headers: [String: String] = [:]
            if let next = nextPage(pages.withLock { $0.count }) { headers["X-Next-Page"] = next }
            return (200, Data(#"[{"id":1,"description":"r","status":"online"}]"#.utf8), headers)
        }
        return pages
    }

    func testGitLabNextPageGarbageIsNeverInjectedIntoTheQuery() async throws {
        let garbage = [
            "abc", "-1", "0", "99999999999999999999", "2&per_page=1", "2#x", "2\r\nX-Evil: 1", " 2", "2 ", "1e3",
            "０２", "0x10", "2,3", "../2", "%32",
        ]
        for header in garbage {
            let pages = serveRunners { _ in header }
            _ = try? await Self.gitlab(session).listRunners(in: .project(id: 1, path: "acme/api"))
            XCTAssertEqual(pages.withLock { $0 }, ["1"], "a header of \(header.debugDescription) must end the walk")
        }
    }

    func testGitLabNextPageThatRepeatsOrGoesBackwardsTerminates() async throws {
        for next in ["1", "2", "3"] {
            let pages = serveRunners { count in count == 1 ? "3" : next }
            _ = try? await Self.gitlab(session).listRunners(in: .project(id: 1, path: "acme/api"))
            XCTAssertLessThanOrEqual(pages.withLock { $0 }.count, 2, "next=\(next): \(pages.withLock { $0 })")
        }
    }

    func testGitLabWalksARealPageChain() async throws {
        let pages = serveRunners { count in count < 3 ? String(count + 1) : nil }
        _ = try await Self.gitlab(session).listRunners(in: .project(id: 1, path: "acme/api"))
        XCTAssertEqual(pages.withLock { $0 }, ["1", "2", "3"])
    }

    // MARK: - Buildkite and Bitbucket page links

    func testBuildkiteHostileNextLinksAreRefusedBeforeTheTokenIsSent() async throws {
        let hosts = Locked<[String]>([])
        for link in [
            "<https://evil.example/v2/x>", "<http://api.buildkite.com/v2/x>", "<file:///etc/passwd>",
            "<https://u:p@api.buildkite.com/v2/x>", "<https://api.buildkite.com:444/v2/x>",
            "<https://api.buildkite.com.evil.example/x>", "<//evil.example/x>",
        ] {
            hosts.withLock { $0.removeAll() }
            StubProtocol.handler = { request in
                hosts.withLock { $0.append(request.url?.host ?? "") }
                return (200, Data(#"[{"id":"a","name":"n"}]"#.utf8), ["Link": "\(link); rel=\"next\""])
            }
            let client = BuildkiteClient(
                credentials: BuildkiteCredentials(token: "t", scope: "acme/ci"), session: session)
            _ = try? await client.listAgents()
            XCTAssertEqual(hosts.withLock { $0 }, ["api.buildkite.com"], "\(link) must not be requested")
        }
    }

    func testBuildkiteALinkThatNeverEndsIsBounded() async throws {
        let count = Locked(0)
        StubProtocol.handler = { _ in
            count.withLock { $0 += 1 }
            return (
                200, Data(#"[{"id":"a","name":"n"}]"#.utf8),
                ["Link": #"<https://api.buildkite.com/v2/x?page=2>; rel="next""#]
            )
        }
        let client = BuildkiteClient(credentials: BuildkiteCredentials(token: "t", scope: "acme/ci"), session: session)
        _ = try? await client.listAgents()
        XCTAssertLessThanOrEqual(count.withLock { $0 }, client.maxPages)
    }

    func testBitbucketHostileNextLinksAreRefusedBeforeTheTokenIsSent() async throws {
        let hosts = Locked<[String]>([])
        for link in [
            "https://evil.example/2.0/x", "http://api.bitbucket.org/2.0/x", "file:///etc/passwd",
            "https://u:p@api.bitbucket.org/2.0/x", "https://api.bitbucket.org:444/2.0/x",
            "https://api.bitbucket.org.evil.example/x",
        ] {
            hosts.withLock { $0.removeAll() }
            StubProtocol.handler = { request in
                hosts.withLock { $0.append(request.url?.host ?? "") }
                return (200, Data(#"{"values":[{"uuid":"{a}","name":"n"}],"next":"\#(link)"}"#.utf8), [:])
            }
            let client = BitbucketClient(credentials: BitbucketCredentials(token: "t", scope: "acme"), session: session)
            _ = try? await client.listRunners(scope: .workspace("acme"))
            XCTAssertEqual(hosts.withLock { $0 }, ["api.bitbucket.org"], "\(link) must not be requested")
        }
    }

    func testBitbucketALinkThatNeverEndsIsBounded() async throws {
        let count = Locked(0)
        StubProtocol.handler = { _ in
            count.withLock { $0 += 1 }
            return (
                200,
                Data(#"{"values":[{"uuid":"{a}","name":"n"}],"next":"https://api.bitbucket.org/2.0/x?page=2"}"#.utf8),
                [:]
            )
        }
        let client = BitbucketClient(credentials: BitbucketCredentials(token: "t", scope: "acme"), session: session)
        _ = try? await client.listRunners(scope: .workspace("acme"))
        XCTAssertLessThanOrEqual(count.withLock { $0 }, client.maxPages)
    }

    // MARK: - Gitea / Forgejo

    private static func gitea(_ session: URLSession, forge: ForgeID = .gitea) -> GiteaClient {
        GiteaClient(
            credentials: GiteaCredentials(
                token: "gt", scope: "acme/api", instance: "https://gitea.example.com", forge: forge),
            session: session)
    }

    func testForgejoLabelsCannotAddQueryParameters() async throws {
        let urls = Locked<[URL]>([])
        StubProtocol.handler = { request in
            urls.withLock { $0.append(request.url!) }
            return (200, Data("[]".utf8), [:])
        }
        _ = try await Self.gitea(session, forge: .forgejo).jobs(runnerLabels: [
            "a&limit=1", "b=c", "d+e", "f;g", "h#i", "j?k", "l%26m",
        ])
        let url = try XCTUnwrap(urls.withLock { $0 }.first)
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items.map(\.name), ["labels"], "\(url)")
        XCTAssertNil(url.fragment, "\(url)")
        let sent = try XCTUnwrap(items.first?.value)
        XCTAssertTrue(sent.contains("a&limit=1") || sent.contains("a&limit"), "the label arrives whole: \(sent)")
    }

    func testGiteaJobURLsWithEncodedDotsDoNotNameARepository() throws {
        for url in [
            "https://g/api/v1/repos/%2e%2e/%2e%2e/actions/jobs/1", "https://g/api/v1/repos/../x/actions/jobs/1",
            "https://g/api/v1/repos/x/../actions/jobs/1", "https://g/api/v1/repos/./x/actions/jobs/1",
            "https://g/api/v1/repos//x/actions/jobs/1",
        ] {
            XCTAssertNil(GiteaJob.repository(fromJobURL: url), url)
        }
        XCTAssertEqual(GiteaJob.repository(fromJobURL: "https://g/api/v1/repos/acme/api/actions/jobs/1"), "acme/api")
    }

    // MARK: - Instance URLs

    func testInstanceURLsWithUserinfoQueryOrFragmentAreRejectedByEveryForge() {
        let bad = [
            "https://user:pw@git.example.com", "https://user@git.example.com", "https://git.example.com?x=1",
            "https://git.example.com/#frag", "https://git.example.com/sub?x=1", "https://git.example.com?",
            "https://git.example.com/sub#",
        ]
        for instance in bad {
            XCTAssertThrowsError(try GiteaCredentials.validate(instance: instance), "gitea \(instance)")
            XCTAssertThrowsError(try GitLabCredentials.validate(instance: instance), "gitlab \(instance)")
            XCTAssertThrowsError(try GitHubCredentials.validate(instance: instance), "github \(instance)")
            XCTAssertThrowsError(try AzureDevOpsCredentials.validate(instance: instance), "azure \(instance)")
        }
    }

    func testValidInstanceURLsStillPass() throws {
        for instance in ["https://git.example.com", "https://git.example.com/", "https://git.example.com:8443"] {
            XCTAssertNoThrow(try GiteaCredentials.validate(instance: instance), instance)
        }
        for instance in ["https://git.example.com/gitlab", "https://git.example.com:8443/gitlab/"] {
            XCTAssertNoThrow(try GitLabCredentials.validate(instance: instance), instance)
            XCTAssertNoThrow(try GitHubCredentials.validate(instance: instance), instance)
            XCTAssertNoThrow(try AzureDevOpsCredentials.validate(instance: instance), instance)
        }
    }

    // MARK: - Tokens

    func testATokenWithLineBreaksCannotAddAHeader() async throws {
        let schemes: [ForgeTransport.Authorization] = [
            .bearer("abc\r\nX-Evil: 1"), .privateToken("abc\r\nX-Evil: 1"), .giteaToken("abc\r\nX-Evil: 1"),
            .basicPassword("abc\r\nX-Evil: 1"),
        ]
        for authorization in schemes {
            let seen = Locked<[String: String]>([:])
            StubProtocol.handler = { request in
                seen.withLock { $0 = request.allHTTPHeaderFields ?? [:] }
                return (200, Data(), [:])
            }
            let transport = ForgeTransport(session: session, forge: .gitlab, authorization: authorization, retries: 0)
            _ = try? await transport.send("GET", URL(string: "https://git.example.com/x")!)
            let headers = seen.withLock { $0 }
            XCTAssertNil(headers["X-Evil"], "\(authorization)")
            for (field, value) in headers where field.lowercased() == "authorization" || field == "PRIVATE-TOKEN" {
                XCTAssertFalse(value.contains("\r") || value.contains("\n"), "\(field) carries a line break")
            }
        }
    }

    // MARK: - Wrong-shaped JSON

    /// Bodies a hostile server can send where an object, array or number is expected.
    private static let bodies: [String] = [
        "null", "[]", "{}", "[null]", "{\"jobs\":null}", "{\"value\":null,\"count\":-1}", "{\"values\":null}",
        "[{\"id\":-1}]", "[{\"id\":9223372036854775807,\"name\":null}]", "[{\"id\":1e999}]",
        "{\"total_count\":-9223372036854775808,\"jobs\":[]}", "{\"total_count\":1e400,\"workflow_runs\":null}",
        "{\"count\":99999999999999999999,\"value\":[]}", "[[[[]]]]", "\"text\"", "12", "",
        String(repeating: "[", count: 20_000), String(repeating: "{\"a\":", count: 5_000),
        "[{\"id\":\"1\",\"status\":{\"x\":[]},\"labels\":{\"a\":1},\"repository\":[1]}]",
    ]

    func testEveryForgeDecodePathSurvivesHostileJSON() async {
        let session = self.session
        let clients =
            [
                "gitlab": { try await Self.gitlab(session).listRunners(in: .project(id: 1, path: "a/b")) as Any },
                "gitlab-jobs": {
                    try await Self.gitlab(session).jobs(.pending, in: .project(id: 1, path: "a/b")) as Any
                },
                "gitea-runners": { try await Self.gitea(session).listRunners() as Any },
                "gitea-queued": { try await Self.gitea(session).queuedJobs() as Any },
                "gitea-count": { try await Self.gitea(session).queuedTaskCount() as Any },
                "gitea-tasks": { try await Self.gitea(session).runningTasks() as Any },
                "forgejo-jobs": {
                    try await Self.gitea(session, forge: .forgejo).queuedJobs(runnerLabels: ["a"]) as Any
                },
                "buildkite-agents": {
                    try await BuildkiteClient(
                        credentials: BuildkiteCredentials(token: "t", scope: "acme/ci"), session: session
                    ).listAgents() as Any
                },
                "buildkite-jobs": {
                    try await BuildkiteClient(
                        credentials: BuildkiteCredentials(token: "t", scope: "acme/ci"), session: session
                    ).activeJobs() as Any
                },
                "bitbucket-runners": {
                    try await BitbucketClient(
                        credentials: BitbucketCredentials(token: "t", scope: "acme"), session: session
                    ).listRunners(scope: .workspace("acme")) as Any
                },
                "azure-agents": {
                    try await AzureDevOpsClient(
                        credentials: AzureDevOpsCredentials(
                            token: "t", scope: "pool", instance: "https://dev.azure.com/acme"), session: session
                    ).listAgents(pool: AzureDevOpsPool(id: 1, name: "pool")) as Any
                },
                "github-runs": {
                    try await GitHubClient(
                        credentials: GitHubCredentials(token: "t", scope: "acme/w"), session: session
                    ).fetchRuns(status: "queued") as Any
                },
            ] as [String: @Sendable () async throws -> Any]
        for body in Self.bodies {
            StubProtocol.handler = { _ in (200, Data(body.utf8), [:]) }
            for (name, call) in clients {
                do {
                    let result = try await call()
                    if let jobs = result as? [ForgeJob] { XCTAssertTrue(jobs.count <= 10_000, name) }
                    if let count = result as? Int { XCTAssertTrue((0...100_000).contains(count), "\(name): \(count)") }
                } catch {
                    // A thrown error is the right answer to a reply that is not the expected shape.
                }
            }
        }
    }
}
