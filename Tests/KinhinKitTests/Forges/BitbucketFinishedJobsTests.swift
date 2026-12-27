import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Finished-job history reads for ETA rebuild: Bitbucket lists successful
/// pipelines newest first and maps each completed step's own times.
final class BitbucketFinishedJobsTests: XCTestCase {
    override func tearDown() {
        StubProtocol.handler = nil
        super.tearDown()
    }

    private func makeForge(scope: String = "acme/api") -> BitbucketForge {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let credentials = BitbucketCredentials(token: "bbtkn", scope: scope)
        return BitbucketForge(
            credentials: ForgeCredentials(forge: .bitbucket, token: "bbtkn", scope: scope),
            labels: ["kinhin"],
            client: BitbucketClient(credentials: credentials, session: URLSession(configuration: config)),
            scope: BitbucketScope(credentials: credentials), workspaceUUID: "{ws-1}", repositoryUUID: nil,
            account: "bb", listTTL: 0)
    }

    private static func json(_ body: String) -> (Int, Data, [String: String]) {
        (200, Data(body.utf8), ["Content-Type": "application/json; charset=utf-8"])
    }

    private static func path(_ request: URLRequest) -> String {
        guard var components = request.url.flatMap({ URLComponents(url: $0, resolvingAgainstBaseURL: false) }) else {
            return ""
        }
        components.query = nil
        components.scheme = nil
        components.host = nil
        return components.percentEncodedPath
    }

    private func since(_ iso: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso))
    }

    func testFinishedJobsMapsCompletedStepsAndFiltersSince() async throws {
        StubProtocol.handler = { request in
            let path = Self.path(request)
            if path == "/2.0/repositories/acme/api/pipelines/" {
                let query = request.url?.query ?? ""
                XCTAssertTrue(query.contains("status=PASSED"), query)
                XCTAssertTrue(query.contains("sort=-created_on"), query)
                XCTAssertTrue(query.contains("pagelen=100"), query)
                return Self.json(
                    #"""
                    {"values":[{"uuid":"{p1}","build_number":9,"repository":{"full_name":"acme/api"},
                     "state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                     "created_on":"2026-10-02T09:59:00Z","completed_on":"2026-10-02T10:10:00Z"}]}
                    """#)
            }
            XCTAssertTrue(path.contains("/pipelines/{p1}/steps") || path.contains("/pipelines/%7Bp1%7D/steps"), path)
            return Self.json(
                #"""
                {"values":[
                  {"uuid":"{s1}","name":"Build","state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                   "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:05:00Z"},
                  {"uuid":"{s2}","name":"Lint","state":{"name":"COMPLETED","result":{"name":"SKIPPED"}},
                   "started_on":"2026-10-02T10:05:30Z","completed_on":"2026-10-02T10:06:00Z"},
                  {"uuid":"{s3}","name":"Old","state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                   "started_on":"2026-10-02T09:00:00Z","completed_on":"2026-10-02T09:01:00Z"},
                  {"uuid":"{s4}","name":"Live","state":{"name":"IN_PROGRESS"}}
                ]}
                """#)
        }
        let jobs = try await makeForge().finishedJobs(
            since: try since("2026-10-02T09:30:00Z"), limit: 10)
        XCTAssertEqual(jobs?.compactMap { $0.correlation.jobID }, ["{s2}", "{s1}"])
        XCTAssertEqual(jobs?.first?.outcome.result, .skip)
        let build = try XCTUnwrap(jobs?.last)
        XCTAssertEqual(build.correlation.runID, "{p1}")
        XCTAssertEqual(build.correlation.repository, "acme/api")
        XCTAssertEqual(build.correlation.jobName, "Build")
        XCTAssertNotNil(build.correlation.enqueuedAt)
        XCTAssertEqual(build.outcome.result, .success)
        XCTAssertEqual(
            try XCTUnwrap(build.outcome.completedAt).timeIntervalSince(try XCTUnwrap(build.outcome.startedAt)), 300)
    }

    func testFinishedJobsSkipsPipelinesCompletedBeforeSince() async throws {
        StubProtocol.handler = { request in
            let path = Self.path(request)
            if path == "/2.0/repositories/acme/api/pipelines/" {
                return Self.json(
                    #"""
                    {"values":[
                      {"uuid":"{new}","repository":{"full_name":"acme/api"},"state":{"name":"COMPLETED"},
                       "created_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:05:00Z"},
                      {"uuid":"{old}","repository":{"full_name":"acme/api"},"state":{"name":"COMPLETED"},
                       "created_on":"2026-09-01T09:00:00Z","completed_on":"2026-09-01T09:05:00Z"},
                      {"uuid":"{next}","repository":{"full_name":"acme/api"},"state":{"name":"COMPLETED"},
                       "created_on":"2026-10-02T09:40:00Z","completed_on":"2026-10-02T09:45:00Z"}
                    ]}
                    """#)
            }
            XCTAssertFalse(request.url?.absoluteString.contains("old") ?? false, "an old pipeline's steps are not read")
            let uuid = path.contains("next") ? "{s2}" : "{s1}"
            let started = path.contains("next") ? "2026-10-02T09:40:00Z" : "2026-10-02T10:00:00Z"
            let completed = path.contains("next") ? "2026-10-02T09:44:00Z" : "2026-10-02T10:04:00Z"
            return Self.json(
                """
                {"values":[{"uuid":"\(uuid)","name":"Build",
                  "state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                  "started_on":"\(started)","completed_on":"\(completed)"}]}
                """)
        }
        let jobs = try await makeForge().finishedJobs(
            since: try since("2026-10-02T09:30:00Z"), limit: 10)
        XCTAssertEqual(jobs?.map { $0.correlation.runID }, ["{new}", "{next}"])
    }

    func testFinishedJobsHonoursLimit() async throws {
        StubProtocol.handler = { request in
            let path = Self.path(request)
            if path == "/2.0/repositories/acme/api/pipelines/" {
                return Self.json(
                    #"""
                    {"values":[
                      {"uuid":"{p1}","repository":{"full_name":"acme/api"},"state":{"name":"COMPLETED"},
                       "created_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:05:00Z"},
                      {"uuid":"{p2}","repository":{"full_name":"acme/api"},"state":{"name":"COMPLETED"},
                       "created_on":"2026-10-02T09:50:00Z","completed_on":"2026-10-02T10:06:00Z"}
                    ]}
                    """#)
            }
            XCTAssertFalse(path.contains("p2"), "the walk stops once the limit is met")
            return Self.json(
                #"""
                {"values":[{"uuid":"{s1}","name":"Build",
                  "state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                  "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:04:00Z"}]}
                """#)
        }
        let jobs = try await makeForge().finishedJobs(
            since: try since("2026-10-02T09:30:00Z"), limit: 1)
        XCTAssertEqual(jobs?.count, 1)
        XCTAssertEqual(jobs?.first?.correlation.runID, "{p1}")
    }

    func testWorkspaceScopeReadsRecentRepositoriesAndSkipsForbidden() async throws {
        StubProtocol.handler = { request in
            let path = Self.path(request)
            if path == "/2.0/repositories/acme" {
                return Self.json(
                    #"""
                    {"values":[{"full_name":"acme/forbidden"},{"full_name":"acme/api"}]}
                    """#)
            }
            if path == "/2.0/repositories/acme/forbidden/pipelines/" {
                return (403, Data("no".utf8), [:])
            }
            if path == "/2.0/repositories/acme/api/pipelines/" {
                return Self.json(
                    #"""
                    {"values":[{"uuid":"{p1}","repository":{"full_name":"acme/api"},
                      "state":{"name":"COMPLETED"},"created_on":"2026-10-02T10:00:00Z",
                      "completed_on":"2026-10-02T10:05:00Z"}]}
                    """#)
            }
            XCTAssertTrue(path.contains("/pipelines/{p1}/steps") || path.contains("/pipelines/%7Bp1%7D/steps"), path)
            return Self.json(
                #"""
                {"values":[{"uuid":"{s1}","name":"Build",
                  "state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                  "started_on":"2026-10-02T10:00:00Z","completed_on":"2026-10-02T10:04:00Z"}]}
                """#)
        }
        let jobs = try await makeForge(scope: "acme").finishedJobs(
            since: try since("2026-10-02T09:30:00Z"), limit: 10)
        XCTAssertEqual(jobs?.count, 1)
        XCTAssertEqual(jobs?.first?.correlation.repository, "acme/api")
    }
}
