import XCTest

@testable import KinhinKit

final class LogRedactorTests: XCTestCase {
    private func assertRedacts(_ input: String, secret: String, file: StaticString = #filePath, line: UInt = #line) {
        let output = LogRedactor.redact(input)
        XCTAssertFalse(output.contains(secret), "leaked \(secret) in: \(output)", file: file, line: line)
        XCTAssertTrue(output.contains(LogRedactor.mask), output, file: file, line: line)
    }

    func testRedactsGitHubTokenFamilies() {
        assertRedacts(
            "using ghp_abcdefghijklmnopqrstuvwxyz0123456789", secret: "ghp_abcdefghijklmnopqrstuvwxyz0123456789")
        assertRedacts("ghs_ABCDEFGHIJKLMNOPQRSTUVWXYZ012345 expired", secret: "ghs_ABCDEFGHIJKLMNOPQRSTUVWXYZ012345")
        assertRedacts(
            "pat github_pat_11ABCDEFG0abcdefghijkl_mnopqrstuvwxyz1234",
            secret: "github_pat_11ABCDEFG0abcdefghijkl_mnopqrstuvwxyz1234")
    }

    func testRedactsGitLabBitbucketAndBuildkiteTokens() {
        assertRedacts("runner glrt-abcdefghij0123456789 registered", secret: "glrt-abcdefghij0123456789")
        assertRedacts("token glpat-abcdef_ghij-0123456789", secret: "glpat-abcdef_ghij-0123456789")
        assertRedacts(
            "got ATCTT3xFfGN0abcdefghijklmnopqrstuvwxyz=12AB", secret: "ATCTT3xFfGN0abcdefghijklmnopqrstuvwxyz=12AB")
        assertRedacts("api bkua_abcdefghijklmnopqrstuvwx used", secret: "bkua_abcdefghijklmnopqrstuvwx")
        assertRedacts("PRIVATE-TOKEN: hunter2hunter2", secret: "hunter2hunter2")
    }

    func testRedactsAuthorizationHeaders() {
        assertRedacts("Authorization: token s3cr3tvalue123", secret: "s3cr3tvalue123")
        assertRedacts("authorization: Bearer abc.def.ghi", secret: "abc.def.ghi")
    }

    /// As HTTP clients, query strings and dumped headers write them.
    func testRedactsOtherSpellingsOfCredentialHeaders() {
        for line in [
            "x-api-key: kQ7hostile9zT", "X-Api-Key=kQ7hostile9zT", #"{"x-api-key":"kQ7hostile9zT"}"#,
            "Authorization=Basic kQ7hostile9zT", #"{"Authorization": "Bearer kQ7hostile9zT"}"#,
            "?authorization=Bearer%20kQ7hostile9zT", "header=Bearer%20kQ7hostile9zT0000",
            "header=Bearer+kQ7hostile9zT0000",
        ] {
            let masked = LogRedactor.redact(line)
            XCTAssertFalse(masked.contains("kQ7hostile9zT"), masked)
            XCTAssertEqual(
                LogRedactor.applyRules(to: line, gated: true), LogRedactor.applyRules(to: line, gated: false), line)
        }
        for line in ["the api-keys page lists two", "authorization is basic", "bearer tokens are not supported"] {
            XCTAssertEqual(LogRedactor.redact(line), line)
        }
    }

    func testRedactsRegistrationFlagsInAllQuotingStyles() {
        assertRedacts("./config.sh --token 'AAAA1111BBBB' --labels x", secret: "AAAA1111BBBB")
        assertRedacts("./config.sh --token AAAA1111BBBB --labels x", secret: "AAAA1111BBBB")
        assertRedacts("register --token=AAAA1111BBBB", secret: "AAAA1111BBBB")
        assertRedacts(#"run --token "AAAA 1111" next"#, secret: "AAAA 1111")
    }

    func testRedactsKeyValueSecrets() {
        assertRedacts("failed: access_token=xyz987secret", secret: "xyz987secret")
        assertRedacts("password: hunter2hunter2", secret: "hunter2hunter2")
    }

    /// The literal pre-check must never change a result: every sample that
    /// exercises a rule, in several casings and surroundings, redacts the
    /// same with and without the gate.
    func testGatedRedactionMatchesUngatedOnEveryRuleFamily() {
        let samples = [
            "using ghp_abcdefghijklmnopqrstuvwxyz0123456789", "ghu_ABCDEFGHIJKLMNOPQRSTUVWXYZ012345",
            "github_pat_11ABCDEFG0abcdefghijkl_mnopqrstuvwxyz1234", "runner glrt-abcdefghij0123456789 registered",
            "got ATCTT3xFfGN0abcdefghijklmnopqrstuvwxyz=12AB", "ATBBabcdefghijklmnopqrstuvwxyz",
            "api bkua_abcdefghijklmnopqrstuvwx used", "PRIVATE-TOKEN: hunter2hunter2", "private-token hunter2hunter2",
            "Authorization: token s3cr3tvalue123", "AUTHORIZATION Bearer abc.def.ghi",
            "./config.sh --TOKEN 'AAAA1111BBBB'", "register --password=hunter2", "x --pat abc123",
            "BEARER abcdefghijklmnop1234", "GR1348941abcdef0123456789abcd",
            "clone https://user:s3cret@example.com/x.git", "GITHUB_TOKEN=abc123 ran", #"{"api_key": "abc"}"#,
            "APIKEY=zzz", "client_secret: topsecretvalue", "plain line with nothing", "",
        ]
        for sample in samples {
            XCTAssertEqual(
                LogRedactor.applyRules(to: sample, gated: true), LogRedactor.applyRules(to: sample, gated: false),
                "gate changed the result for: \(sample)")
        }
        XCTAssertNotEqual(LogRedactor.redact("AUTHORIZATION Bearer abc.def.ghi"), "AUTHORIZATION Bearer abc.def.ghi")
        XCTAssertNotEqual(LogRedactor.redact("clone https://user:s3cret@example.com/x.git"), "")
        XCTAssertFalse(LogRedactor.redact("clone https://user:s3cret@example.com/x.git").contains("s3cret"))
    }

    func testLeavesOrdinaryLinesAndChecksumsAlone() {
        let lines = [
            "starting fleet engine for github (capacity cap: 2)",
            "runner tokens refreshed",  // mentions "tokens" but holds no secret
            "SHA-256 mismatch (expected 5a2cd92908a93d7276a194e1de6008099f3e7946f3f8e14aa7a1a7b4a31fdec2)",
            "deleting VM kinhin-1790375001 (failed: tart clone failed)",
        ]
        for line in lines {
            XCTAssertEqual(LogRedactor.redact(line), line)
        }
    }

    func testPreservesSurroundingContext() {
        XCTAssertEqual(
            LogRedactor.redact("config: --token 'abc123' --name 'kinhin-1'"),
            "config: --token [REDACTED] --name 'kinhin-1'")
    }

    func testRedactsJSONQuotedAndEnvironmentStyleSecrets() {
        assertRedacts(#"{"token":"AAAA1111BBBB"}"#, secret: "AAAA1111BBBB")
        assertRedacts(#"{"password": "hunter2hunter2"}"#, secret: "hunter2hunter2")
        assertRedacts("GITHUB_TOKEN=AAAA1111BBBB run", secret: "AAAA1111BBBB")
        assertRedacts("registration_token: AAAA1111BBBB", secret: "AAAA1111BBBB")
    }

    func testRedactsURLUserinfoAndBareBearer() {
        assertRedacts("clone https://oauth2:s3cr3tvalue123@gitea.example/org/repo", secret: "s3cr3tvalue123")
        XCTAssertTrue(LogRedactor.redact("https://oauth2:s3cr3t@host/x").contains("@host/x"))
        assertRedacts("sent Bearer abcdefghijklmnop1234", secret: "abcdefghijklmnop1234")
        assertRedacts("ATBBabcdefghijklmnopqrstuvwx1234", secret: "ATBBabcdefghijklmnopqrstuvwx1234")
    }

    func testMasksRegisteredSecretsLiterally() {
        defer { LogRedactor.forgetAllSecretsForTesting() }
        let unprefixed = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678"
        LogRedactor.registerSecret(unprefixed)
        assertRedacts("request failed for \(unprefixed) at host", secret: unprefixed)
        LogRedactor.registerSecret("short")
        XCTAssertEqual(LogRedactor.redact("a short word"), "a short word")
    }

    /// Registration material (tokens, JIT configs) has no prefix the rules know; it is masked literally, and only
    /// the newest `registrationSecretLimit` values are kept so the per-line scan stays bounded.
    func testMasksRecentRegistrationSecretsAndForgetsTheOldest() {
        defer { LogRedactor.forgetAllSecretsForTesting() }
        let limit = LogRedactor.registrationSecretLimit
        let secrets = (0...limit).map { "jit-config-\($0)-" + String(repeating: "x", count: 12) }
        for secret in secrets { LogRedactor.registerRegistrationSecret(secret) }
        assertRedacts("runner failed: \(secrets[limit])", secret: secrets[limit])
        XCTAssertTrue(LogRedactor.redact(secrets[0]).contains(secrets[0]), "the oldest was evicted")
        LogRedactor.registerRegistrationSecret("tiny")
        XCTAssertEqual(LogRedactor.redact("a tiny word"), "a tiny word")
    }

    /// A secret that contains another is masked whole, not left with the outer part showing.
    func testMasksTheLongerOfNestedSecretsWhole() {
        defer { LogRedactor.forgetAllSecretsForTesting() }
        LogRedactor.registerSecret("inner-secret-value")
        LogRedactor.registerRegistrationSecret("outer-inner-secret-value-tail")
        XCTAssertEqual(LogRedactor.redact("x outer-inner-secret-value-tail y"), "x \(LogRedactor.mask) y")
    }

    // MARK: - Webhook URLs (the secret is in the path)

    /// Fake values, built from pieces so secret scanners do not flag the test file.
    private let slackHook = "https://hooks.slack.com/services/" + "T000AAAA/B000BBBB/XXXXsecretXXXX1234"
    private let discordHook =
        "https://discord.com/api/webhooks/123456789012345678/" + "abcDEF_ghi-JKL0123456789tokenvalue"
    private let discordAppHook =
        "https://discordapp.com/api/webhooks/123456789012345678/" + "abcDEF_ghi-JKL0123456789tokenvalue"
    private let teamsHook =
        "https://contoso.webhook.office.com/webhookb2/"
        + "11111111-2222@33333333-4444/IncomingWebhook/abcd1234efgh/5678"
    private let genericHook = "https://example.com/api/v2/webhook/" + "s3cretpathtoken99"
    private let ntfyHook = "https://ntfy.sh/" + "kinhin-private-topic-8f3a"

    func testRedactsWebhookURLsWhosePathHoldsTheSecret() {
        assertRedacts("alert -> \(slackHook) failed", secret: "XXXXsecretXXXX1234")
        assertRedacts("alert -> \(discordHook)", secret: "abcDEF_ghi-JKL0123456789tokenvalue")
        assertRedacts("alert -> \(discordAppHook)", secret: "abcDEF_ghi-JKL0123456789tokenvalue")
        assertRedacts("alert -> \(teamsHook)", secret: "abcd1234efgh")
        assertRedacts("alert -> \(genericHook)", secret: "s3cretpathtoken99")
        assertRedacts("alert -> \(ntfyHook)", secret: "kinhin-private-topic-8f3a")
        assertRedacts(
            "POST https://api.telegram.org/bot123456:ABCdefGHIjkl_mnoPQR/sendMessage", secret: "ABCdefGHIjkl_mnoPQR")
        assertRedacts(
            "hit https://logic.azure.com/workflows/abc?api-version=1&sig=SiGnAtUrE12345", secret: "SiGnAtUrE12345")
    }

    func testWebhookRedactionKeepsTheHostAndSurroundingText() {
        XCTAssertEqual(
            LogRedactor.redact("sent to \(slackHook) retrying"),
            "sent to https://hooks.slack.com/services/\(LogRedactor.mask) retrying")
        XCTAssertEqual(
            LogRedactor.redact("url: \"\(discordHook)\""),
            "url: \"https://discord.com/api/webhooks/\(LogRedactor.mask)\"")
    }

    // MARK: - Other secret formats

    private func jwt() -> String {
        "eyJ" + "hbGciOiJIUzI1NiJ9." + "eyJ" + "zdWIiOiIxMjM0NTY3ODkwIn0."
            + "dBjftJeZ4CVPmB92K27uhbUJU1p1r_wW1gFWFOEjXk"
    }

    func testRedactsJWTsAWSKeysAndPrefixedAPIKeys() {
        assertRedacts("token is \(jwt()) end", secret: "zdWIiOiIxMjM0NTY3ODkwIn0")
        assertRedacts("key " + "AKIA" + "IOSFODNN7EXAMPLE used", secret: "IOSFODNN7EXAMPLE")
        assertRedacts("key " + "ASIA" + "IOSFODNN7EXAMPLE used", secret: "IOSFODNN7EXAMPLE")
        assertRedacts("openai " + "sk-" + "proj-abcdefghijklmnopqrstuvwx1234", secret: "abcdefghijklmnopqrstuvwx1234")
        assertRedacts(
            "anthropic " + "sk-ant-" + "api03-AbCdEfGhIjKlMnOpQrStUv_12-34", secret: "AbCdEfGhIjKlMnOpQrStUv_12-34")
        assertRedacts(
            "npm " + "npm_" + "abcdefghijklmnopqrstuvwxyz0123456789", secret: "abcdefghijklmnopqrstuvwxyz0123456789")
        assertRedacts("slack " + "xox" + "b-1234567890-0987654321-AbCdEfGhIjKl", secret: "AbCdEfGhIjKl")
        assertRedacts("slack " + "xox" + "p-1234567890-0987654321-AbCdEfGhIjKl", secret: "AbCdEfGhIjKl")
        assertRedacts("aws_secret_access_key=" + "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY", secret: "wJalrXUtnFEMI")
    }

    func testRedactsURLUserinfoPasswordContainingSlash() {
        assertRedacts("clone https://deploy:pa/ss/word99@git.example.com/org/repo.git", secret: "pa/ss/word99")
        XCTAssertTrue(
            LogRedactor.redact("clone https://deploy:pa/ss/word99@git.example.com/org/repo.git").contains(
                "@git.example.com/org/repo.git"))
    }

    private let pem = [
        "-----BEGIN OPENSSH PRIVATE KEY-----", "b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW",
        "QyNTUxOQAAACBkZXBsb3lrZXlkZXBsb3lrZXlkZXBsb3lrZXlkZXBsb3k=", "-----END OPENSSH PRIVATE KEY-----",
    ]

    func testRedactsMultiLinePrivateKeyBlocksFedWhole() {
        let text = "before\n" + pem.joined(separator: "\n") + "\nafter"
        let output = LogRedactor.redact(text)
        XCTAssertFalse(output.contains("b3BlbnNzaC1rZXktdjE"), output)
        XCTAssertFalse(output.contains("QyNTUxOQAAACB"), output)
        XCTAssertTrue(output.hasPrefix("before\n"), output)
        XCTAssertTrue(output.hasSuffix("\nafter"), output)
        let rsa = "-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEAabc\n-----END RSA PRIVATE KEY-----"
        XCTAssertFalse(LogRedactor.redact("k:\n" + rsa).contains("MIIEowIBAAKCAQEAabc"))
        // A truncated block (a log tail cut mid-key) is masked to the end.
        XCTAssertFalse(LogRedactor.redact(pem.prefix(3).joined(separator: "\n")).contains("QyNTUxOQAAACB"))
    }

    /// Redaction is per call: a caller that feeds one line at a time never shows the body lines (plain base64) to
    /// the redactor, so only the header line is masked. This pins that limitation so a change is deliberate.
    func testPrivateKeyHeaderIsMaskedEvenWhenLinesArriveSeparately() {
        XCTAssertFalse(LogRedactor.redact(pem[0] + " trailing").contains("BEGIN OPENSSH"))
        XCTAssertEqual(LogRedactor.redact(pem[1]), pem[1], "a lone base64 line is indistinguishable from other text")
    }

    func testPrivateKeysSurviveChunkedOutputWhenTheBlockIsInOneChunk() {
        var output = LogRedactor.ChunkedOutput()
        let shown = output.append("start\n" + pem.joined(separator: "\n") + "\n") + output.finish()
        XCTAssertFalse(shown.contains("b3BlbnNzaC1rZXktdjE"), shown)
    }

    func testNewRulesLeaveOrdinaryTextHashesAndIDsAlone() {
        let lines = [
            "task-runner-with-a-very-long-descriptive-name-here started",
            "disk-usage-report-for-the-main-volume-is-ready",
            "commit 5a2cd92908a93d7276a194e1de6008099f3e7946 pushed",
            "sha256:5a2cd92908a93d7276a194e1de6008099f3e7946f3f8e14aa7a1a7b4a31fdec2",
            "VM id 7f3c2b1a-9d4e-4f56-8a7b-0c1d2e3f4a5b ready",
            "see https://github.com:443/org/repo@v1 for details",
            "fetch https://example.com/docs/webhooks-guide and https://hooks.example.com/status",
            "visit https://ntfy.sh/ for docs",
            "ASIAN markets and AKIAKI are words; eyJ is a prefix; npm_config is fine",
            "BEGIN PRIVATE KEY is mentioned in a sentence",
            "xoxo hugs, sk-1 short",
            "https://user@example.com/path and http://localhost:8080/api/v1/run",
        ]
        for line in lines {
            XCTAssertEqual(LogRedactor.redact(line), line)
        }
    }

    func testGatedRedactionMatchesUngatedOnNewRules() {
        let samples = [
            slackHook, discordHook, discordAppHook, teamsHook, genericHook, ntfyHook, "x \(slackHook) y", jwt(),
            "AKIA" + "IOSFODNN7EXAMPLE", "ASIA" + "IOSFODNN7EXAMPLE", "sk-" + "proj-abcdefghijklmnopqrstuvwx1234",
            "npm_" + "abcdefghijklmnopqrstuvwxyz0123456789", "xox" + "b-1234567890-0987654321-AbCdEfGhIjKl",
            pem.joined(separator: "\n"), "https://deploy:pa/ss/word99@git.example.com/x",
            "HTTPS://HOOKS.SLACK.COM/SERVICES/T/B/X",
            "https://api.telegram.org/bot123456:ABC_def/send", "?sig=abcdef0123", "aws_secret_access_key=abc/def",
        ]
        for sample in samples {
            XCTAssertEqual(
                LogRedactor.applyRules(to: sample, gated: true), LogRedactor.applyRules(to: sample, gated: false),
                "gate changed the result for: \(sample)")
            XCTAssertNotEqual(LogRedactor.redact(sample), sample, "not redacted: \(sample)")
        }
        let plain = "plain https://example.com/path line"
        XCTAssertEqual(LogRedactor.applyRules(to: plain, gated: true), plain)
        XCTAssertEqual(LogRedactor.applyRules(to: plain, gated: false), plain)
    }

    // MARK: - Hostile input

    func testHostileLongLinesRedactQuicklyAndStillMask() {
        let size = 100_000
        let hostile: [String] = [
            String(repeating: "a_", count: size / 2) + "token",
            String(repeating: "a-", count: size / 2) + "token=hunter2hunter2",
            String(repeating: "a_", count: size / 2) + "token = x",
            String(repeating: "://a:", count: size / 5),
            String(repeating: "://a:b/", count: size / 7),
            String(repeating: "token ", count: size / 6),
            String(repeating: "token=", count: size / 6),
            String(repeating: "Bearer ", count: size / 7),
            String(repeating: "-----BEGIN PRIVATE KEY-----", count: size / 27),
            String(repeating: "eyJ", count: size / 3),
            String(repeating: "eyJabcdefgh.", count: size / 12),
            String(repeating: "https://x/webhook/", count: size / 18),
            String(repeating: "xox", count: size / 3) + "b-",
            String(repeating: "sk-", count: size / 3),
            String(repeating: "a", count: size) + " password: x",
            String(repeating: "?sig=", count: size / 5),
        ]
        for (index, line) in hostile.enumerated() {
            let start = ContinuousClock.now
            _ = LogRedactor.redact(line)
            let elapsed = ContinuousClock.now - start
            XCTAssertLessThan(elapsed, .seconds(1), "hostile line \(index) took \(elapsed)")
        }
        let masked = LogRedactor.redact(String(repeating: "a-", count: size / 2) + "token=hunter2hunter2")
        XCTAssertFalse(masked.contains("hunter2hunter2"))
    }
}
