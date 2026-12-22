import XCTest

@testable import KinhinKit

final class TaskTemplateTests: XCTestCase {
    private func template(_ id: String) throws -> TaskTemplate {
        try XCTUnwrap(TaskTemplateCatalog.all.first { $0.id == id })
    }

    func testCatalogHasEightUniqueTemplates() {
        XCTAssertEqual(TaskTemplateCatalog.all.count, 8)
        XCTAssertEqual(Set(TaskTemplateCatalog.all.map(\.id)).count, 8)
        XCTAssertEqual(Set(TaskTemplateCatalog.all.map(\.name)).count, 8)
    }

    func testAIReviewRunsTheProgramAgainstLoopbackOllamaOnly() throws {
        let review = try template("ai-review")
        XCTAssertNil(review.problem())
        let draft = review.draft()
        XCTAssertNil(draft.cron)
        XCTAssertEqual(draft.network, ["github.com", "static.rust-lang.org", "127.0.0.1:11434"])
        XCTAssertEqual(draft.artifacts, ["decision.json", "review.md"])
        XCTAssertTrue(draft.run.contains("rustc --edition 2021 -O kinhin/examples/ai-review/src/main.rs"))
        XCTAssertTrue(draft.run.contains("--ollama 127.0.0.1:11434"))
        XCTAssertNotNil(review.problem(["ollama": "203.0.113.5:11434"]))
        XCTAssertNotNil(review.problem(["ollama": "localhost"]))
        XCTAssertNotNil(review.problem(["ollama": "127.0.0.1:99999"]))
        XCTAssertNotNil(review.problem(["decision_model": "clef flash"]))
        XCTAssertNotNil(review.problem(["program_ref": "--upload-pack=x"]))
        XCTAssertNil(review.problem(["ollama": "localhost:9000"]))
    }

    func testAIReviewCustomizedRepositoryAddsItsHost() throws {
        let review = try template("ai-review")
        let draft = review.draft(["repository": "https://gitlab.example.org/team/app.git"])
        XCTAssertEqual(draft.network, ["github.com", "gitlab.example.org", "static.rust-lang.org", "127.0.0.1:11434"])
        XCTAssertTrue(
            draft.run.contains("git clone --no-checkout --depth 2 https://gitlab.example.org/team/app.git repo"))
    }

    /// Every template, with its defaults, must make a task the config validator accepts.
    func testEveryDefaultDraftIsAValidTask() throws {
        for template in TaskTemplateCatalog.all {
            XCTAssertNil(template.problem(), template.id)
            let definition = try template.draft().definition()
            XCTAssertEqual(definition.name, template.draft().name, template.id)
        }
    }

    /// The gallery's schedule text must agree with the default cron of its draft.
    func testScheduleTextMatchesTheDefaultCron() throws {
        for template in TaskTemplateCatalog.all {
            XCTAssertFalse(template.schedule.isEmpty, template.id)
            XCTAssertEqual(template.schedule == "By hand", template.draft().cron == nil, template.id)
        }
    }

    func testTemplatesRunSandboxedOrInAVM() throws {
        for template in TaskTemplateCatalog.all {
            let definition = try template.draft().definition()
            // Network needs a sandbox: a VM or container cannot enforce a host list, so a template that names
            // network hosts must not ask for a VM.
            if !definition.network.isEmpty {
                XCTAssertEqual(definition.runtime, .sandboxed, template.id)
            }
        }
    }

    func testNoTemplateIsRefusedBecauseOfItsIsolation() throws {
        for template in TaskTemplateCatalog.all {
            XCTAssertNotEqual(try template.draft().definition().isolation, .none, template.id)
        }
    }

    func testDependencyAuditCustomizesTheLevelAndRepository() throws {
        let audit = try template("dependency-audit")
        let draft = audit.draft([
            "repository": "https://github.com/example/app.git", "level": "critical",
        ])
        XCTAssertTrue(draft.run.contains("git clone --depth 1 https://github.com/example/app.git"))
        XCTAssertTrue(draft.run.contains("--audit-level=critical"))
        XCTAssertEqual(draft.network, ["github.com", "registry.npmjs.org"])
        XCTAssertEqual(draft.artifacts, ["audit.json"])
    }

    func testDefaultsFillInputsNotGiven() throws {
        let audit = try template("dependency-audit")
        let values = audit.values(overriding: ["level": "moderate"])
        XCTAssertEqual(values["level"], "moderate")
        XCTAssertEqual(values["repository"], "https://github.com/acme/web.git")
        // A key the template does not have is ignored rather than added.
        XCTAssertNil(audit.values(overriding: ["nope": "x"])["nope"])
    }

    func testRepositoryMustBeHTTPSAndCannotCarryShellSyntax() throws {
        let audit = try template("dependency-audit")
        XCTAssertNotNil(audit.problem(["repository": "http://github.com/acme/web.git"]))
        XCTAssertNotNil(audit.problem(["repository": "git@github.com:acme/web.git"]))
        XCTAssertNotNil(audit.problem(["repository": "https://github.com/acme/web.git; rm -rf ~"]))
        XCTAssertNotNil(audit.problem(["repository": "https://github.com/acme/$(id)"]))
        XCTAssertNil(audit.problem(["repository": "https://github.com/acme/web.git"]))
    }

    /// To `Character`, "\r\n" is one character and not "\n", and `URL(string:)` takes it: the check goes by scalar.
    func testRepositoryCannotCarryALineBreakOrControlCharacter() throws {
        let audit = try template("dependency-audit")
        for value in [
            "https://github.com/acme/web.git\r\n{touch,/tmp/x}", "https://github.com/acme/web.git\ntouch",
            "https://github.com/acme/web.git\rx", "https://github.com/acme/web\u{0B}.git",
            "https://github.com/acme/web\u{85}.git", "https://github.com/acme/web\u{2028}.git",
        ] {
            XCTAssertNotNil(audit.problem(["repository": value]), value.debugDescription)
        }
    }

    /// The command takes each URL as one word, whatever the check let through: globs and braces stay literal.
    func testURLsGoIntoTheCommandAsOneQuotedWord() throws {
        let odd = "https://example.com/{a,b}/*?x=[1]"
        for (id, key) in [
            ("dependency-audit", "repository"), ("stale-branches", "repository"),
            ("outdated-dependencies", "repository"), ("endpoint-uptime", "url"), ("api-report", "url"),
            ("repository-mirror", "repository"),
        ] {
            let draft = try template(id).draft([key: odd])
            XCTAssertTrue(draft.run.contains(" '\(odd)' "), "\(id): \(draft.run)")
        }
        // A plain URL is left bare, so the commands stay readable.
        let plain = try template("repository-mirror").draft(["repository": "https://github.com/acme/web.git"])
        XCTAssertTrue(plain.run.contains("git clone --mirror https://github.com/acme/web.git mirror.git"))
    }

    func testStaleBranchesCutoffIsCheckedAndPassedAsEnvironment() throws {
        let stale = try template("stale-branches")
        let draft = stale.draft(["days": "30"])
        XCTAssertEqual(draft.env, ["STALE_DAYS": "30"])
        XCTAssertFalse(draft.run.contains("30"))
        XCTAssertEqual(draft.artifacts, ["stale-branches.txt"])
        XCTAssertNotNil(stale.problem(["days": "0"]))
        XCTAssertNotNil(stale.problem(["days": "soon"]))
    }

    func testOutdatedDependenciesNeedsNodeProfileAndRegistry() throws {
        let outdated = try template("outdated-dependencies")
        let draft = try outdated.draft().definition()
        XCTAssertEqual(draft.profile, .node)
        XCTAssertTrue(draft.network.contains("registry.npmjs.org"))
        XCTAssertEqual(draft.artifacts, ["outdated.json"])
    }

    func testEndpointUptimeChecksTheURLAndStatus() throws {
        let uptime = try template("endpoint-uptime")
        let draft = uptime.draft(["url": "https://status.example.org/health", "status": "204"])
        XCTAssertEqual(draft.env, ["EXPECTED_STATUS": "204"])
        XCTAssertEqual(draft.network, ["status.example.org"])
        XCTAssertTrue(draft.run.contains("https://status.example.org/health"))
        XCTAssertNotNil(uptime.problem(["url": "http://example.org"]))
        XCTAssertNotNil(uptime.problem(["status": "ok"]))
        XCTAssertNotNil(uptime.problem(["status": "999"]))
    }

    func testCertificateExpiryWindowIsSecondsAndHostIsChecked() throws {
        let cert = try template("certificate-expiry")
        let draft = cert.draft(["host": "example.org", "days": "14"])
        XCTAssertTrue(draft.run.contains("-checkend 1209600"))
        XCTAssertTrue(draft.run.contains("-connect example.org:443"))
        XCTAssertEqual(draft.network, ["example.org"])
        XCTAssertNotNil(cert.problem(["host": "example.org;id"]))
        XCTAssertNotNil(cert.problem(["days": "0"]))
        XCTAssertNotNil(cert.problem(["days": "soon"]))
    }

    /// The token is a Keychain item the run reads from a file. Its name lands in the secrets map, never in the command.
    func testAPIReportReadsTheTokenFromAFileNotTheCommand() throws {
        let api = try template("api-report")
        let draft = api.draft(["url": "https://api.example.com/v2/report", "item": "report-token"])
        XCTAssertEqual(draft.secrets["API_TOKEN"], TaskSecret(keychain: "report-token"))
        XCTAssertFalse(draft.run.contains("report-token"))
        XCTAssertTrue(draft.run.contains("$KINHIN_SECRETS_DIR/API_TOKEN"))
        XCTAssertEqual(draft.network, ["api.example.com"])
        XCTAssertNil(api.problem(["url": "https://api.example.com/report"]))
        XCTAssertNotNil(api.problem(["url": "https://api.example.com/x\" -d @/etc/passwd"]))
    }

    func testMirrorKeepsABundleAsItsArtifact() throws {
        let mirror = try template("repository-mirror")
        let draft = mirror.draft()
        XCTAssertEqual(draft.artifacts, ["repo.bundle"])
        XCTAssertEqual(draft.cron, "0 4 * * 0")
        XCTAssertNil(mirror.problem())
    }

    /// An invalid customization is reported by `problem`, which the New Task sheet shows and gates Add Task on.
    func testAnInvalidCustomizationReportsAProblem() throws {
        let cert = try template("certificate-expiry")
        XCTAssertNotNil(cert.problem(["days": "0"]))
    }
}
