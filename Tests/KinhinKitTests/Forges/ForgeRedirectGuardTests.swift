import XCTest

@testable import KinhinKit

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The forge sessions refuse a redirect that would carry credentials somewhere else: another host, another port on the
/// same host, or https down to http. Runs through a real URLSession built the way production builds it, so the
/// delegate (`ForgeHTTP.RedirectGuard`) is the one that decides.
final class ForgeRedirectGuardTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        #if canImport(FoundationNetworking)
            throw XCTSkip(
                "swift-corelibs-foundation traps on a URLProtocol redirect, so the guard cannot be driven here")
        #endif
    }

    override func tearDown() {
        HostileProtocol.reset()
        super.tearDown()
    }

    private func url(_ text: String) -> URL { URL(string: text)! }

    // MARK: - The rule

    func testAllowsRedirectComparesHostAndPort() {
        let rule = ForgeHTTP.allowsRedirect
        // same origin, any path
        XCTAssertTrue(rule(url("https://forge.test/a"), url("https://forge.test/b")))
        XCTAssertTrue(rule(url("http://127.0.0.1:8080/a"), url("http://127.0.0.1:8080/b")))
        XCTAssertTrue(rule(url("https://FORGE.test/a"), url("https://forge.test:443/b")))  // explicit default port
        // another port on the same host is another service
        XCTAssertFalse(rule(url("https://forge.test/a"), url("https://forge.test:9999/b")))
        XCTAssertFalse(rule(url("http://127.0.0.1:8080/a"), url("http://127.0.0.1:9999/b")))
        XCTAssertFalse(rule(url("http://127.0.0.1/a"), url("http://127.0.0.1:9999/b")))
        XCTAssertFalse(rule(url("https://forge.test:8443/a"), url("https://forge.test/b")))
        // another host
        XCTAssertFalse(rule(url("https://forge.test/a"), url("https://evil.test/b")))
        XCTAssertFalse(rule(url("https://forge.test/a"), url("https://forge.test.evil.test/b")))
        // downgrade
        XCTAssertFalse(rule(url("https://forge.test/a"), url("http://forge.test/b")))
        XCTAssertFalse(rule(url("https://forge.test/a"), url("http://forge.test:443/b")))
        // a plain upgrade (no ports named) is fine; an upgrade that also moves ports is not
        XCTAssertTrue(rule(url("http://forge.test/a"), url("https://forge.test/b")))
        XCTAssertFalse(rule(url("http://127.0.0.1:8080/a"), url("https://127.0.0.1:8443/b")))
        // not an http(s) scheme, or missing pieces
        XCTAssertFalse(rule(url("https://forge.test/a"), url("ftp://forge.test/b")))
        XCTAssertFalse(rule(nil, url("https://forge.test/b")))
        XCTAssertFalse(rule(url("https://forge.test/a"), nil))
    }

    // MARK: - Through a real session

    private func send(_ from: String, to: String, status: Int) async throws -> (HTTPURLResponse, [URLRequest]) {
        HostileProtocol.install { request in
            request.url?.absoluteString == from
                ? .respond(status: status, headers: ["Location": to])
                : .respond(status: 200, body: Data("followed".utf8))
        }
        let session = ForgeHTTP.makeSession(
            requestTimeout: 5, resourceTimeout: 10, protocolClasses: [HostileProtocol.self])
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url(from))
        request.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
        request.setValue("secret", forHTTPHeaderField: "PRIVATE-TOKEN")
        let (_, response) = try await session.boundedData(for: request, maxBytes: 1_000_000)
        return (try XCTUnwrap(response as? HTTPURLResponse), HostileProtocol.requests)
    }

    private func assertRefused(_ from: String, to: String, file: StaticString = #filePath, line: UInt = #line)
        async throws
    {
        for status in [301, 302, 307, 308] {
            let (response, requests) = try await send(from, to: to, status: status)
            XCTAssertEqual(response.statusCode, status, "\(from) -> \(to) via \(status)", file: file, line: line)
            XCTAssertEqual(
                requests.map { $0.url?.absoluteString }, [from],
                "\(status) redirect to \(to) must not be followed (credentials would go with it)", file: file,
                line: line)
        }
    }

    func testARedirectToAnotherHostIsNotFollowed() async throws {
        try await assertRefused("https://forge.test/api", to: "https://evil.test/steal")
    }

    func testARedirectToAnotherPortOfTheSameHostIsNotFollowed() async throws {
        try await assertRefused("http://127.0.0.1:8080/api", to: "http://127.0.0.1:9999/steal")
        try await assertRefused("https://forge.test/api", to: "https://forge.test:9999/steal")
    }

    func testARedirectFromHTTPSDownToHTTPIsNotFollowed() async throws {
        try await assertRefused("https://forge.test/api", to: "http://forge.test/api")
    }

    func testAnUpgradeToHTTPSOnAnotherLoopbackPortIsNotFollowed() async throws {
        try await assertRefused("http://127.0.0.1:8080/api", to: "https://127.0.0.1:8443/api")
    }

    func testASameOriginRedirectIsFollowed() async throws {
        for status in [301, 302, 307, 308] {
            let (response, requests) = try await send(
                "https://forge.test/old", to: "https://forge.test/new", status: status)
            XCTAssertEqual(response.statusCode, 200)
            XCTAssertEqual(requests.map { $0.url?.path }, ["/old", "/new"])
        }
        let (upgraded, requests) = try await send("http://forge.test/api", to: "https://forge.test/api", status: 301)
        XCTAssertEqual(upgraded.statusCode, 200)
        XCTAssertEqual(requests.count, 2)
    }
}
