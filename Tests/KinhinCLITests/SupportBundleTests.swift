import XCTest

@testable import kinhin

final class SupportBundleTests: XCTestCase {
    func testBundleRedactsEverySectionAndKeepsTheStructure() {
        let text = SupportBundle.render(
            version: "0.1.0", system: "macOS 15", doctor: "token ghp_abcdefghijklmnopqrstuvwxyz0123456789 ok",
            config: "instance: https://user:hunter2hunter2@git.example/x",
            logTail: "Authorization: token s3cr3tvalue123")
        for secret in ["ghp_abcdefghijklmnopqrstuvwxyz0123456789", "hunter2hunter2", "s3cr3tvalue123"] {
            XCTAssertFalse(text.contains(secret), "leaked \(secret)")
        }
        for heading in ["===== kinhin =====", "===== doctor =====", "===== config.yaml =====", "===== log"] {
            XCTAssertTrue(text.contains(heading), heading)
        }
    }

    func testBundleMasksWebhookURLsInEverySection() {
        let slack = "https://hooks.slack.com/services/" + "T000AAAA/B000BBBB/XXXXsecretXXXX1234"
        let discord = "https://discord.com/api/webhooks/123456789012345678/" + "abcDEF_ghi-JKL0123456789tokenvalue"
        let discordApp = "https://discordapp.com/api/webhooks/123456789012345678/" + "appTokenValue_0123456789abcdef"
        let teams =
            "https://contoso.webhook.office.com/webhookb2/" + "11111111-2222@3333/IncomingWebhook/teamsSecret1234/5678"
        let ntfy = "https://ntfy.sh/" + "kinhin-private-topic-8f3a"
        let generic = "https://example.com/api/webhook/" + "genericPathSecret99"
        let config = """
            alerts:
              webhooks:
                - url: \(slack)
                - url: "\(discord)"
                - url: '\(discordApp)'
                - url: \(teams)
                - url: \(ntfy)
                - url: \(generic)
            """
        let text = SupportBundle.render(
            version: "0.1.0", system: "macOS 15", doctor: "alert target \(slack) unreachable", config: config,
            logTail: "post to \(discord) failed\npost to \(ntfy) failed\n\(generic)")
        for secret in [
            "XXXXsecretXXXX1234", "abcDEF_ghi-JKL0123456789tokenvalue", "appTokenValue_0123456789abcdef",
            "teamsSecret1234", "kinhin-private-topic-8f3a", "genericPathSecret99",
        ] {
            XCTAssertFalse(text.contains(secret), "leaked \(secret)")
        }
        XCTAssertTrue(text.contains("hooks.slack.com/services/"), "the host stays so the report is useful")
    }

    func testBundleMasksAMultiLinePrivateKeyAndTokenFormats() {
        let key =
            "-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEAsecretbody\nmoreBody123\n-----END RSA PRIVATE KEY-----"
        let text = SupportBundle.render(
            version: "0.1.0", system: "macOS 15", doctor: "ok",
            config: "ssh_key: |\n\(key)\naws: " + "AKIA" + "IOSFODNN7EXAMPLE",
            logTail: "npm_" + "abcdefghijklmnopqrstuvwxyz0123456789")
        for secret in [
            "MIIEowIBAAKCAQEAsecretbody", "moreBody123", "IOSFODNN7EXAMPLE", "abcdefghijklmnopqrstuvwxyz0123456789",
        ] {
            XCTAssertFalse(text.contains(secret), "leaked \(secret)")
        }
    }

    func testTailKeepsTheLastLinesAndToleratesAMissingFile() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kn-tail-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: file) }
        try (1...10).map(String.init).joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        XCTAssertEqual(SupportBundle.tail(of: file, lines: 3), "8\n9\n10")
        XCTAssertEqual(SupportBundle.tail(of: file.appendingPathExtension("missing"), lines: 3), "")
    }
}
