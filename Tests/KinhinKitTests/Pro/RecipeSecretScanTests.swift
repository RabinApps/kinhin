import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What the scan reports and what it leaves alone. The sample credentials are put together here from parts, so that this
/// file itself holds nothing a scanner would stop at.
final class RecipeSecretScanTests: XCTestCase {
    private let body = "a8Fk2LmQ9zXc4VbN7wErT1yUi5Op3SdGh6Jk"

    private func lines(_ script: String) -> [Int] { RecipeSecretScan.scan(script: script).map(\.line) }

    private func assertFound(_ line: String, _ kind: String, at source: UInt = #line) {
        let findings = RecipeSecretScan.scan(script: "#!/bin/bash\n\(line)\n")
        XCTAssertEqual(findings.map(\.line), [2], line, line: source)
        XCTAssertTrue(findings.first?.kind.contains(kind) == true, "\(findings)", line: source)
    }

    func testTokenFormats() {
        assertFound("echo ghp_\(body)", "GitHub")
        assertFound("x github_pat_\(body)", "GitHub")
        assertFound("glab auth glpat-\(body.prefix(20))", "GitLab")
        assertFound("aws AKIA" + "Q7RT2MLW9XCV4BN8", "AWS")
        assertFound("slack xoxb-\(body)", "Slack")
        assertFound("curl https://hooks.slack.com/services/T0A1B2C3D/B0A1B2C3D/\(body.prefix(24))", "Slack webhook")
        assertFound("stripe sk_live_\(body.prefix(24))", "Stripe")
        assertFound("npm_\(body)", "npm")
        assertFound("//registry.npmjs.org/:_authToken=\(body)", "named like a secret")
        assertFound("jwt eyJhbGciOiJI.eyJzdWIiOiIx.\(body)", "JWT")
    }

    func testPrivateKeysNeedKeyMaterial() {
        let header = "-----BEGIN OPENSSH PRIVATE KEY-----"
        XCTAssertEqual(lines("cat > k <<'E'\n\(header)\n\(body)\(body)\nE"), [2])
        XCTAssertEqual(lines("printf '\(header)\\n\(body)\\n' > k"), [1])
        XCTAssertEqual(lines("grep -q '\(header)' key.pem || exit 1\necho ok"), [])
        XCTAssertEqual(lines("echo '\(header)' > k\necho \"$KEY_BODY\" >> k"), [])
    }

    func testAssignmentsOfLongLiterals() {
        for line in [
            "export API_TOKEN=\(body)", "API_TOKEN=\"\(body)\"", "MY_SECRET='\(body)'", "db_password: \(body)",
            "{\"password\": \"\(body)\"}", "TOKEN=${TOKEN:-\(body)}", "AWS_SECRET_ACCESS_KEY=\(body)",
            "PASSWORD=$'\(body)'", "TOKEN=\"${PREFIX}\(body)\"", "PASSWORD='pa$$word-1234567'",
            "PASSPHRASE=\"correct horse 9 staple\"", "token := \(body)",
            "PASSPHRASE=correct-horse-battery-staple",
        ] {
            assertFound(line, "named like a secret")
        }
        assertFound("mytool login --password \(body)", "option")
        assertFound("docker login -u sam -p \(body) ghcr.io", "option")
        assertFound("curl -u sam:\(body) https://example.test", "curl")
        assertFound("curl -H 'X: Bearer \(body)'", "authorization")
    }

    func testURLsWithUserInfo() {
        assertFound("git clone https://sam:hunter2@git.example.test/x.git", "URL")
        assertFound("git clone https://\(body)@git.example.test/x.git", "URL")
        XCTAssertEqual(
            lines(
                """
                git clone https://$USER:$TOKEN@git.example.test/x.git
                git clone "https://x-access-token:${GH_TOKEN}@github.com/acme/app"
                git clone ssh://git@github.com/acme/app
                curl http://localhost:8080/path@v2
                npm i https://registry.example.test:4873/@scope/pkg
                """), [])
    }

    func testReferencesAndOrdinaryScriptsAreLeftAlone() {
        let script = #"""
            TOKEN="$GITHUB_TOKEN"
            export TOKEN=$TOKEN
            API_KEY="$(security find-generic-password -s "ci key" -w)"
            API_KEY=$(cat "$HOME/.config/a-long-file-name-1234567")
            PASSWORD=`openssl rand -base64 32`
            : "${NPM_TOKEN:?set NPM_TOKEN to a token that can read packages}"
            TOKEN=${TOKEN:-}
            if [ "$TOKEN" == "not-a-real-token-1" ]; then exit 1; fi
            SECRET_FILE=/run/secrets/a-long-file-name-1234567
            TOKEN=/run/secrets/a-long-file-name-1234567
            TOKEN_URL=https://example.test/oauth/token/1234567890
            PASSWORD=admin
            docker build --secret id=npm-token-for-ci-1,src=/run/npm .
            kinhin task add report --env-secret API_TOKEN=report-token
            API_TOKEN=<your-token-goes-here-123>
            API_TOKEN=xxxxxxxxxxxxxxxxxxxxxxxxxxxx
            echo ghp_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE
            # The token: ask an administrator for one
            token: ${{ secrets.DEPLOY_TOKEN_FOR_PRODUCTION_1 }}
            npm config set //registry.npmjs.org/:_authToken "$NPM_TOKEN"
            curl -H "Authorization: Bearer $TOKEN" https://example.test
            docker run -u 1000:1000 --user runner:staff image
            sha256=9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08
            mise use --global node@22 java@temurin-21
            read -rsp "Password: " PASSWORD
            """#
        XCTAssertEqual(RecipeSecretScan.scan(script: script), [])
    }

    /// The scripts kinhin gives people to start from, and every code block in the documentation.
    func testTheRepositorysOwnScriptsAreClean() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        var scanned = 0
        for folder in ["examples", "docs"] {
            let walker = FileManager.default.enumerator(
                at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            for case let url as URL in walker ?? FileManager.DirectoryEnumerator()
            where ["sh", "md", "yml", "yaml"].contains(url.pathExtension) {
                let found = RecipeSecretScan.scan(script: try String(contentsOf: url, encoding: .utf8))
                XCTAssertEqual(found, [], url.path)
                scanned += 1
            }
        }
        XCTAssertGreaterThan(scanned, 20)
    }

    func testLabelsAndToolchainsAreScannedAndTheValueIsNeverShown() throws {
        let token = "ghp_\(body)"
        let recipe = Recipe(
            runtime: .container, guest: .linux, base: .init(reference: "ubuntu:24.04"), labels: ["fine", token],
            toolchains: .init(
                specs: ["node@22"],
                releases: [
                    "mytool": .init(
                        checksum: "sha256:" + String(repeating: "0f", count: 32),
                        baseURL: "https://sam:\(body)@mirror.example.test/releases")
                ]), provisionScript: "echo hi\nTOKEN=\(token)\n")
        let findings = RecipeSecretScan.scan(recipe)
        XCTAssertEqual(findings.map(\.place), ["setup script", "labels", "toolchains"])
        XCTAssertEqual(findings.map(\.line), [2, 2, 3])
        let text = RecipeError.secretsFound(findings).localizedDescription
        XCTAssertTrue(text.contains("setup script, line 2: a GitHub token"), text)
        XCTAssertFalse(text.contains(body))
    }

    func testAStoredTokenIsRecognizedWhateverItLooksLike() {
        defer { LogRedactor.forgetAllSecretsForTesting() }
        LogRedactor.registerSecret("plainlooking")
        XCTAssertEqual(lines("echo a\nlogin plainlooking\n"), [2])
    }

    func testAHugeLineIsScannedQuickly() {
        let start = Date()
        for piece in ["a", "token ", "://a:", "a-", "--password "] {
            _ = RecipeSecretScan.scan(script: String(repeating: piece, count: 250_000 / piece.count))
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 60)
    }
}
