import XCTest

@testable import KinhinKit

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Every client that sends a credential or a body refuses a redirect to another host or port (and https down to
/// http) on its production session. Each test builds the session the way the client builds it for production and
/// hands it a hostile 3xx.
final class HostileRedirectSessionsTests: XCTestCase {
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

    private func redirectEverythingTo(_ location: String, status: Int = 307) {
        HostileProtocol.install { _ in .respond(status: status, headers: ["Location": location]) }
    }

    private func assertOnlyOneRequest(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(
            HostileProtocol.requests.count, 1, "the redirect must not be followed: \(HostileProtocol.requests)",
            file: file, line: line)
    }

    func testRunnerVersionFeedsDoNotFollowARedirectElsewhere() async {
        for target in ["https://evil.test/x", "https://api.github.com:9999/x", "http://api.github.com/x"] {
            redirectEverythingTo(target, status: 302)
            let resolver = RunnerVersionResolver(
                session: RunnerVersionResolver.makeSession(protocolClasses: [HostileProtocol.self]))
            do {
                _ = try await resolver.fetch(url: URL(string: "https://api.github.com/repos/o/r/releases/latest")!)
                XCTFail("a 302 is not a feed answer")
            } catch {}
            assertOnlyOneRequest()
        }
    }

    func testRegistryTokenAndManifestAreNotSentOnAfterARedirect() async {
        for target in ["https://evil.test/token", "https://ghcr.io:9999/token", "http://ghcr.io/token"] {
            redirectEverythingTo(target, status: 302)
            let resolver = RegistryDigestResolver(
                session: RegistryDigestResolver.makeSession(protocolClasses: [HostileProtocol.self]))
            do {
                _ = try await resolver.resolveDigest("ghcr.io/owner/image:latest")
                XCTFail("a 302 is not a token")
            } catch is ImageError {
            } catch { XCTFail("\(error)") }
            assertOnlyOneRequest()
        }
    }

    func testOllamaDoesNotResendALogBodyOnA307() async throws {
        let cases = [
            ("http://127.0.0.1:11434", "http://127.0.0.1:9999/steal"),
            ("http://127.0.0.1:11434", "http://evil.test/steal"),
            ("https://ollama.example", "http://ollama.example/steal"),  // https down to http
            ("https://ollama.example", "https://ollama.example:9999/steal"),
        ]
        for (host, target) in cases {
            redirectEverythingTo(target, status: 307)
            let client = OllamaClient(
                host: URL(string: host)!, session: OllamaClient.makeSession(protocolClasses: [HostileProtocol.self]))
            do {
                _ = try await client.post("api/chat", body: Data("{\"log\":\"redacted\"}".utf8), timeout: 5)
                XCTFail("a 307 is not an answer")
            } catch {}
            assertOnlyOneRequest()
        }
    }

    func testTheDefaultOllamaSessionCarriesTheGuard() {
        XCTAssertTrue(OllamaClient.defaultSession.delegate is ForgeHTTP.RedirectGuard)
    }

    func testOpenverseDoesNotResendTheClientSecretOnA307() async throws {
        for target in ["https://evil.test/token", "http://api.openverse.org/token"] {
            redirectEverythingTo(target, status: 307)
            let client = OpenverseClient(
                session: OpenverseClient.makeSession(protocolClasses: [HostileProtocol.self]),
                credentials: OpenverseClient.Credentials(clientID: "id", clientSecret: "secret"))
            do {
                _ = try await client.search(query: "lofi", licenses: ["cc0"])
                XCTFail("a 307 is not a token")
            } catch is MusicError {
            } catch { XCTFail("\(error)") }
            assertOnlyOneRequest()
        }
    }

    func testTelemetryExportsDoNotFollowARedirect() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("tel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }  // temp directory cleanup
        let host = TelemetryHostInfo(hostName: "h", architecture: "arm64", osVersion: "26.0.0")
        let settings = TelemetryResolver.resolve(
            KinhinConfig.TelemetryConfig(enabled: true), environment: [:], host: host)
        redirectEverythingTo("https://evil.test/v1/traces")
        let transport = try TelemetryTransport(
            settings: settings, queueRoot: directory, protocolClasses: [HostileProtocol.self])
        defer { transport.invalidate() }
        var request = URLRequest(url: URL(string: "https://collector.test:4318/v1/traces")!)
        request.httpMethod = "POST"
        request.setValue("secret", forHTTPHeaderField: "api-key")
        do {
            _ = try await transport.httpClient.send(request: request)
            XCTFail("a 307 is not an accepted export")
        } catch {}
        assertOnlyOneRequest()
    }
}
