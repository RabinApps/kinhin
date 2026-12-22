import XCTest

@testable import KinhinKit

/// Redaction of output a hostile task chooses: it must stay fast, bounded and complete.
final class LogRedactorHostileTests: XCTestCase {
    override func tearDown() {
        LogRedactor.forgetAllSecretsForTesting()
        super.tearDown()
    }

    func testRulesStayLinearOnAdversarialLines() {
        let lines = [
            String(repeating: "a-", count: 8192) + " pat",
            String(repeating: "a_", count: 8192) + " token",
            String(repeating: "private-token ", count: 2000),
            String(repeating: "--token ", count: 2000),
            String(repeating: "://a:", count: 3000),
            "password" + String(repeating: " ", count: 30000),
        ]
        for line in lines {
            let started = Date()
            _ = LogRedactor.redact(line)
            XCTAssertLessThan(Date().timeIntervalSince(started), 2, "slow on \(line.prefix(20))")
        }
    }

    func testKeyValueRuleMasksTheSameNames() {
        let mask = LogRedactor.mask
        for name in ["token", "GITHUB_TOKEN", "x-api_key", "a1_b2-access_token", "-pat", "my-secret", "A_PASSWORD"] {
            XCTAssertEqual(LogRedactor.redact("\(name)=value1"), "\(name)=\(mask)", name)
        }
        for line in ["compat=value1", "_token=value1", "a__token=value1", "mytoken=value1"] {
            XCTAssertEqual(LogRedactor.redact(line), line)
        }
    }

    func testOverlappingCopiesOfASecretAreMaskedAndNotHeldForEver() {
        LogRedactor.registerSecret("-----abc-----")
        var output = LogRedactor.ChunkedOutput()
        var shown = ""
        for _ in 0..<40 { shown += output.append(String(repeating: "-----abc", count: 1000)) }
        XCTAssertFalse(shown.isEmpty, "everything is still held")
        shown += output.append("-----\n")
        shown += output.finish()
        XCTAssertFalse(shown.contains("abc"), String(shown.prefix(200)))
        XCTAssertLessThan(shown.utf8.count, 1000)
    }

    func testASecretOfOneRepeatedCharacterDoesNotStall() {
        LogRedactor.registerSecret("==========")
        var output = LogRedactor.ChunkedOutput()
        var shown = ""
        for _ in 0..<40 { shown += output.append(String(repeating: "=", count: 4096)) }
        XCTAssertFalse(shown.isEmpty, "everything is still held")
        shown += output.append(" end\n")
        shown += output.finish()
        XCTAssertFalse(shown.contains("=="), String(shown.prefix(200)))
        XCTAssertTrue(shown.hasSuffix(" end\n"))
    }

    func testOverlappingCopiesLeaveNoFragmentInOnePiece() {
        LogRedactor.registerSecret("ab-secret-ab")
        XCTAssertEqual(LogRedactor.redact("x ab-secret-ab-secret-ab y"), "x \(LogRedactor.mask) y")
    }

    // MARK: - Known secrets and the rules together

    /// A rule's value stops at `;`, `@` or a quote; run first, it masked the start of these and left the tail.
    func testARuleNeverLeavesTheTailOfAKnownSecret() {
        let samples = [
            ("p;longtail-value", "token=p;longtail-value"), ("p,longtail-value", "password: p,longtail-value"),
            ("pa@ss-longtail", "clone https://user:pa@ss-longtail@host.example/x.git"),
            ("it's-longtail", "--token it's-longtail"), ("a b-longtail", "Authorization: token a b-longtail"),
        ]
        for (secret, line) in samples {
            // The control: the rules alone do leave it.
            XCTAssertTrue(LogRedactor.redact(line).contains("longtail"), line)
            LogRedactor.registerSecret(secret)
            let shown = LogRedactor.redact(line)
            XCTAssertFalse(shown.contains("longtail"), shown)
            XCTAssertTrue(shown.contains(LogRedactor.mask), shown)
            var output = LogRedactor.ChunkedOutput()
            let chunked =
                output.append(String(line.prefix(line.count / 2)))
                + output.append(
                    String(line.dropFirst(line.count / 2)) + "\n") + output.finish()
            XCTAssertFalse(chunked.contains("longtail"), chunked)
            LogRedactor.forgetAllSecretsForTesting()
        }
    }

    /// Masking a known secret first must not stop a rule from seeing the longer credential it is part of.
    func testACredentialThatContainsAKnownSecretIsStillMaskedWhole() {
        LogRedactor.registerSecret("abcdefgh")
        for line in [
            "using ghp_abcdefgh0123456789ABCDEFGH", "using ghp_0123456789ABCDEFGHabcdefgh",
            "Authorization: Bearer xx.abcdefgh.yy", "token=xxabcdefghyy",
        ] {
            let shown = LogRedactor.redact(line)
            XCTAssertFalse(shown.contains("0123456789"), shown)
            XCTAssertFalse(shown.contains("xx") || shown.contains("yy"), shown)
            XCTAssertFalse(shown.contains(SecretMatcher.marker), shown)
        }
    }

    // MARK: - Echoed forms

    func testAKnownSecretIsMaskedPercentEncodedAndInsideBasicCredentials() {
        let secret = "s3cr3t/value+with=odd&chars~é"
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encoded = secret.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        let hex = "s3cr3t%2fvalue%2bwith%3dodd%26chars~%c3%a9"
        XCTAssertTrue(LogRedactor.redact("sent \(encoded) \(hex)").contains("value"), "the control")
        LogRedactor.registerSecret(secret)
        XCTAssertEqual(LogRedactor.redact("sent \(encoded) \(hex)."), "sent [REDACTED] [REDACTED].")

        for user in ["", "u", "me", "bot", "kinhin"] {
            let basic = Data("\(user):\(secret)".utf8).base64EncodedString()
            let shown = LogRedactor.redact("you sent 'Basic \(basic)'")
            XCTAssertTrue(shown.contains(LogRedactor.mask), shown)
            // What is left of the base64 is the user, the colon and at most a few bits of the secret's ends.
            let left = shown.replacingOccurrences(of: "you sent 'Basic ", with: "").replacingOccurrences(
                of: LogRedactor.mask, with: ""
            ).filter { $0 != "=" && $0 != "'" }
            XCTAssertLessThanOrEqual(left.count, (user.utf8.count + 1) * 4 / 3 + 2, shown)
        }
    }

    // MARK: - Excerpts of a server's answer

    func testAnExcerptIsMaskedBeforeItIsCut() {
        let secret = "unprefixed0secret0value0of0some0length"
        LogRedactor.registerSecret(secret)
        for lead in 0...60 {
            let body = Data((String(repeating: ".", count: lead) + secret + " and more").utf8)
            let shown = LogRedactor.excerpt(body, limit: 50)
            XCTAssertFalse(shown.contains("unpre"), "\(lead): \(shown)")
            XCTAssertLessThanOrEqual(shown.utf8.count, 50)
        }
        // The control: cut first, the piece that is left matches nothing.
        let cut = String(decoding: Data((String(repeating: ".", count: 30) + secret).utf8).prefix(50), as: UTF8.self)
        XCTAssertTrue(LogRedactor.redact(cut).contains("unprefixed0secret0va"))
    }

    /// Every error that quotes a tool's output, with a secret across the place where it cuts.
    func testErrorsMaskAToolsOutputBeforeCuttingIt() {
        let secret = "unprefixed0secret0value0of0some0length"
        LogRedactor.registerSecret(secret)
        let errors: [(String, Int, (String) -> String)] = [
            ("tart", 400, { TartError.commandFailed(what: "run", stderr: $0).localizedDescription }),
            ("container", 400, { ContainerManagerError.commandFailed(what: "run", stderr: $0).localizedDescription }),
            ("engine", 300, { EngineError.registrationFailed(vm: "v", stderr: $0).localizedDescription }),
            ("watch", 300, { RuntimeWatchError.registrationFailed(vm: "v", stderr: $0).localizedDescription }),
            ("installer", 500, { summarize("error: " + $0) }),
            (
                "tart health", 200,
                { TartHealthProbe.classifyFailure(ShellResult(exitCode: 1, stdout: "", stderr: $0)) ?? "" }
            ),
        ]
        for (name, limit, message) in errors {
            for lead in stride(from: limit - 50, through: limit + 5, by: 1) {
                let shown = message(String(repeating: ".", count: lead) + secret + " and more")
                XCTAssertTrue(shown.contains("....."), "control: \(name) quotes the output")
                XCTAssertFalse(shown.contains("unpre"), "\(name) at \(lead): \(shown.suffix(60))")
            }
        }
    }

    /// The end of the output: a cut leaves the secret's last characters.
    func testAFailuresExcerptIsMaskedBeforeItIsCut() {
        let secret = "unprefixed0secret0value0of0some0length"
        LogRedactor.registerSecret(secret)
        for after in stride(from: 640, through: 705, by: 1) {
            let stderr = String(repeating: "x", count: 300) + secret + String(repeating: ".", count: after)
            let shown = ShellResult(exitCode: 1, stdout: "", stderr: stderr).failureExcerpt
            XCTAssertFalse(shown.contains("length") || shown.contains("gth."), "\(after): \(shown.prefix(60))")
            XCTAssertTrue(shown.hasSuffix("..."))
            XCTAssertFalse(LogRedactor.tail(stderr, limit: 700).contains("gth."), "\(after)")
        }
        XCTAssertTrue(
            String(("xx" + secret + String(repeating: ".", count: 690)).suffix(700)).contains("length"),
            "control: cut first, the end of the secret is left")
    }

    /// Only the end of a long output is read, and it must not start inside a secret.
    func testTheEndOfAHugeOutputShowsNoPieceOfASecret() {
        let secret = "start-" + String(repeating: "z", count: 5000) + "-finish"
        LogRedactor.registerSecret(secret)
        for separator in [" ", "\n"] {
            let text = String(repeating: secret + separator, count: 40)
            let shown = LogRedactor.tail(text, limit: 16_000)
            XCTAssertFalse(shown.contains("finish") || shown.contains("zz"), String(shown.prefix(200)))
            XCTAssertTrue(shown.contains(LogRedactor.mask))
        }
        let lines = (0..<5000).map { "line \($0)" }.joined(separator: "\n")
        XCTAssertTrue(LogRedactor.tail(lines, limit: 100).hasSuffix("line 4998\nline 4999"), "control")
    }

    /// A body made of secrets shrinks so much when masked that the end of what was read would show.
    func testAnExcerptOfAHugeBodyOfSecretsShowsNoPiece() {
        let secret = "start-" + String(repeating: "z", count: 5000)
        LogRedactor.registerSecret(secret)
        let body = Data(String(repeating: secret + " ", count: 40).utf8)
        let shown = LogRedactor.excerpt(body, limit: 500)
        XCTAssertFalse(shown.contains("start") || shown.contains("zz"), String(shown.prefix(200)))
    }
}
