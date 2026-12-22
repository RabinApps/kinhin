import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class AccountsConfigTests: XCTestCase {
    private let base = """
        accounts:
          - name: github
            forge: github
            scope: acme/widgets
        labels: [self-hosted]

        """

    func testParsesExplicitAccounts() throws {
        let cfg = try ConfigLoader.parse(
            """
            accounts:
              - name: work
                forge: github
                scope: bigco
              - name: home-gitea
                forge: gitea
                scope: me/repo
                instance: https://git.home.lan
                labels: [macos:host]
            labels: [self-hosted]
            """, host: .macOS())
        XCTAssertEqual(cfg.accounts.count, 2)
        XCTAssertEqual(
            cfg.accounts.first { $0.name == "work" }, AccountConfig(name: "work", forge: .github, scope: "bigco"))
        XCTAssertEqual(cfg.accounts.first { $0.name == "home-gitea" }?.instance, "https://git.home.lan")
        XCTAssertEqual(cfg.allAccounts.map(\.name), ["work", "home-gitea"])
    }

    func testGiteaAccountEnablesItsForge() throws {
        let cfg = try ConfigLoader.parse(
            """
            labels: [self-hosted]
            accounts:
              - {name: work, forge: github, scope: bigco}

            """, host: .macOS())
        XCTAssertTrue(cfg.githubEnabled)
        XCTAssertTrue(ConfigLoader.hasAnyForge(cfg))
    }

    func testEmptyAccountsIsTheTemplateState() throws {
        // The starter template parses (the checklist classifies it) but no
        // forge is configured yet.
        let cfg = try ConfigLoader.parse("labels: [x]\n", host: .macOS())
        XCTAssertTrue(cfg.accounts.isEmpty)
        XCTAssertFalse(ConfigLoader.hasAnyForge(cfg))
    }

    func testRejectsBadAccounts() {
        let cases: [(String, String)] = [
            ("- {forge: github, scope: a}", "name is required"),
            ("- {name: Work, forge: github, scope: a}", "must be lowercase"),
            ("- {name: a, forge: github, scope: x}\n  - {name: a, forge: github, scope: y}", "duplicate"),
            ("- {name: a, forge: sourcehut, scope: x}", "forge must be one of github, gitlab"),
            ("- {name: a, forge: github, scope: x/y/z}", "scope must be"),
            ("- {name: a, forge: gitea, scope: x}", "instance is required"),
            ("- {name: a, forge: gitea, scope: x, instance: 'https://h/api'}", "instance must be a base URL"),
        ]
        for (entry, expected) in cases {
            let yaml = "labels: [self-hosted]\naccounts:\n  \(entry)\n"
            XCTAssertThrowsError(try ConfigLoader.parse(yaml, host: .macOS()), entry) { error in
                XCTAssertTrue("\(error.localizedDescription)".contains(expected), "\(entry): \(error)")
            }
        }
    }

    func testGitHubEnterpriseInstanceParsesAndStaysValidated() throws {
        let yaml = """
            accounts:
              - name: ghes
                forge: github
                scope: acme/widgets
                instance: https://github.example.com
            labels: [self-hosted]
            """
        XCTAssertEqual(
            try ConfigLoader.parse(
                yaml,
                host: .macOS()
            ).accounts.first?.instance, "https://github.example.com")

        // GHEC data residency uses the sub.ghe.com form too.
        let residency = yaml.replacingOccurrences(of: "https://github.example.com", with: "https://acme.ghe.com")
        XCTAssertEqual(
            try ConfigLoader.parse(
                residency,
                host: .macOS()
            ).accounts.first?.instance, "https://acme.ghe.com")

        // An /api path is still rejected…
        let apiPath = yaml.replacingOccurrences(
            of: "https://github.example.com", with: "https://github.example.com/api")
        XCTAssertThrowsError(try ConfigLoader.parse(apiPath, host: .macOS())) { error in
            XCTAssertTrue("\(error.localizedDescription)".contains("instance must be a base URL"), "\(error)")
        }

        // …and labels stay gitea-only for GitHub accounts.
        let labelled = """
            accounts:
              - {name: ghes, forge: github, scope: acme/widgets, labels: [macos:host]}
            labels: [self-hosted]
            """
        XCTAssertThrowsError(try ConfigLoader.parse(labelled, host: .macOS())) { error in
            XCTAssertTrue(
                "\(error.localizedDescription)".contains("labels select runners with `runs-on:`"), "\(error)")
        }
    }

    func testParsesScaleSetAndRejectsItOnNonGitHubAccounts() throws {
        let cfg = try ConfigLoader.parse(
            """
            accounts:
              - name: github
                forge: github
                scope: acme/widgets
                scale_set:
                  name: kinhin
                  runner_group: default
            labels: [kinhin]
            """, host: .macOS())
        XCTAssertEqual(cfg.accounts.first?.scaleSet, .init(name: "kinhin", runnerGroup: "default"))

        XCTAssertThrowsError(
            try ConfigLoader.parse(
                """
                accounts:
                  - name: work
                    forge: gitea
                    scope: acme/widgets
                    instance: https://git.example.com
                    scale_set: {name: kinhin}
                labels: [kinhin]
                """, host: .macOS())
        ) { error in
            XCTAssertTrue("\(error.localizedDescription)".contains("scale_set is github-only"), "\(error)")
        }
    }

    func testAScaleSetValueWithANewlineCannotInjectKeys() throws {
        // `name` carries a newline then a `runner_group:` line. Re-parsed as "key: value" text this would have set
        // runner_group to "injected" and left name valid.
        let injected = "kinhin\\nrunner_group: injected"
        let yaml = base.replacingOccurrences(
            of: "scope: acme/widgets\n", with: "scope: acme/widgets\n    scale_set:\n      name: \"\(injected)\"\n")
        do {
            let cfg = try ConfigLoader.parse(yaml, host: .macOS())
            XCTAssertNil(cfg.accounts.first?.scaleSet?.runnerGroup, "the injected key must not take effect")
            XCTFail(
                "a name with a newline is not a valid runs-on label, got \(String(describing: cfg.accounts.first?.scaleSet))"
            )
        } catch {
            XCTAssertTrue("\(error)".contains("scale_set.name"), "\(error)")
        }
    }

    func testEngineTokenCountsExtraAccountTokens() throws {
        let cfg = try ConfigLoader.parse(
            """
            labels: [x]
            accounts:
              - {name: work, forge: github, scope: bigco}

            """, host: .macOS())
        XCTAssertNil(try ConfigLoader.engineToken(for: cfg, loadAccount: { _, _ in nil }))
        XCTAssertEqual(
            try ConfigLoader.engineToken(
                for: cfg, loadAccount: { _, name in name == "work" ? "t" : nil }),
            "")
    }
}
