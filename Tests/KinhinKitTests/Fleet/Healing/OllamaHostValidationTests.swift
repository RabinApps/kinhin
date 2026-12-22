import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Hostile `healing.ollama.host` values. The redacted job logs the healing advisor sends must reach this Mac or an
/// https server, never another machine over cleartext and never with credentials in the URL, whatever spelling the
/// host takes. The rule is `OllamaConfig.problem(with:)`: the config loader applies it, and so does the client before
/// every request (`OllamaConfig.init(host:)` takes any URL).
final class OllamaHostValidationTests: XCTestCase {
    typealias Config = KinhinConfig.HealingConfig.OllamaConfig

    override func tearDown() {
        HostileProtocol.reset()
        super.tearDown()
    }

    private let accounts = "accounts:\n  - name: github\n    forge: github\n    scope: acme/widgets\n"

    private func load(_ host: String) throws -> KinhinConfig {
        try ConfigLoader.parse(
            accounts + "healing:\n  ai: ollama\n  ollama:\n    model: m\n    host: \"\(host)\"\n", host: .macOS())
    }

    /// Hosts that must be refused, with the reason the loader gives.
    private let refused: [(String, String)] = [
        ("http://127.0.0.1.evil.com", "https unless"),
        ("http://127.0.0.1.evil.com:11434", "https unless"),
        ("http://localhost.evil.com", "https unless"),
        ("http://localhost@evil.com", "user name or password"),
        ("http://127.0.0.1@evil.com:11434", "user name or password"),
        ("http://127.0.0.1:80@evil.com", "user name or password"),
        ("https://user:pass@ollama.example.com", "user name or password"),
        ("https://user@ollama.example.com", "user name or password"),
        ("http://user:pass@127.0.0.1:11434", "user name or password"),
        ("http://0.0.0.0:11434", "https unless"),
        ("http://[::ffff:127.0.0.1]:11434", "https unless"),
        ("http://[::]:11434", "https unless"),
        ("http://127.1:11434", "https unless"),
        ("http://2130706433:11434", "https unless"),
        ("http://0x7f.0.0.1:11434", "https unless"),
        ("http://[0:0:0:0:0:0:0:1]:11434", "https unless"),
        ("http://10.0.0.5:11434", "https unless"),
        ("http://ollama.example.com", "https unless"),
        ("ftp://127.0.0.1", "http or https"),
        ("file:///tmp/ollama", "http or https"),
        ("//127.0.0.1", "http or https"),
        ("127.0.0.1:11434", "http or https"),
        ("http://", "http or https"),
        ("https://", "http or https"),
    ]

    func testTheLoaderRefusesHostileHosts() {
        for (host, reason) in refused {
            XCTAssertThrowsError(try load(host), host) { error in
                XCTAssertTrue("\(error.localizedDescription)".contains(reason), "\(host): \(error)")
            }
        }
    }

    func testTheLoaderAcceptsThisMacAndHTTPSHosts() throws {
        let accepted = [
            "http://127.0.0.1:11434", "HTTP://LOCALHOST:11434", "http://LocalHost", "http://[::1]:11434",
            "http://localhost:11434/", "https://ollama.example.com", "HTTPS://Ollama.Example.com:8443",
            "https://203.0.113.9:11434", "https://[2001:db8::1]:11434",
        ]
        for host in accepted {
            XCTAssertNoThrow(try load(host), host)
        }
    }

    func testTheRuleIsTheSameWhenTheConfigIsBuiltInCode() {
        for (host, _) in refused {
            guard let url = URL(string: host) else { continue }
            XCTAssertNotNil(Config.problem(with: url), host)
        }
        XCTAssertNil(Config.problem(with: Config.defaultHost))
    }

    // MARK: - init(host:) does not validate, so the client does

    func testAClientForAnUnvalidatedHostSendsNothing() async {
        HostileProtocol.install { _ in .respond(status: 200, body: Data("{\"models\":[]}".utf8)) }
        for host in [
            "http://evil.example", "http://localhost@evil.example", "https://u:p@ollama.example.com", "ftp://x",
        ] {
            let config = Config(host: URL(string: host)!, model: "m")  // the public init accepts anything
            let client = OllamaClient(host: config.host, session: HostileProtocol.session())
            do {
                _ = try await client.post("api/chat", body: Data("{\"log\":\"x\"}".utf8), timeout: 5)
                XCTFail("\(host) must not be contacted")
            } catch let error as EngineError {
                XCTAssertTrue("\(error)".contains("not allowed"), "\(error)")
            } catch {
                XCTFail("\(error)")
            }
            let ready = await client.isReady(model: "m", minimumVersion: "0.1")
            XCTAssertFalse(ready)
        }
        XCTAssertTrue(HostileProtocol.requests.isEmpty, "nothing left for \(HostileProtocol.requests)")
    }

    func testALegitimateHostStillWorks() async throws {
        HostileProtocol.install { _ in .respond(status: 200, body: Data("{\"version\":\"0.40.4\"}".utf8)) }
        let client = OllamaClient(
            host: URL(string: "HTTP://LOCALHOST:11434")!, session: HostileProtocol.session())
        let version = try await client.version()
        XCTAssertEqual(version, "0.40.4")
    }
}
