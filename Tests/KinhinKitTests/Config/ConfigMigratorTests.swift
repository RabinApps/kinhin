import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class ConfigMigratorTests: XCTestCase {
    private func parsed(_ migration: ConfigMigration, file: StaticString = #filePath, line: UInt = #line) throws
        -> KinhinConfig
    {
        XCTAssertEqual(migration.warnings.filter { $0.contains("does not validate") }, [], file: file, line: line)
        return try ConfigLoader.parse(migration.yaml, host: .macOS())
    }

    // MARK: - No-ops

    func testCurrentSchemaIsLeftAlone() throws {
        let yaml =
            "# my config\naccounts:\n  - name: github\n    forge: github\n    scope: acme/widgets\nmax_runners: 3\n"
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        XCTAssertTrue(migration.isNoop)
        XCTAssertEqual(migration.yaml, yaml)
        XCTAssertEqual(migration.warnings, [])
    }

    func testMigrationIsIdempotent() throws {
        let first = try ConfigMigrator.migrate("repo: acme/widgets\nlabels: [a]\n", host: .macOS())
        XCTAssertFalse(first.isNoop)
        let second = try ConfigMigrator.migrate(first.yaml, host: .macOS())
        XCTAssertTrue(second.isNoop)
        XCTAssertEqual(second.yaml, first.yaml)
    }

    func testNonYAMLThrows() {
        XCTAssertThrowsError(try ConfigMigrator.migrate("labels: [unterminated\n", host: .macOS())) { error in
            XCTAssertTrue(error is ConfigError)
        }
    }

    // MARK: - provision_script

    func testTheTopLevelProvisionScriptMovesToBothTartGuests() throws {
        let yaml = """
            accounts:
              - name: github
                forge: github
                scope: acme/widgets
            # bake my tools
            provision_script: "~/kinhin/provision.sh"
            max_runners: 3
            """
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        let cfg = try parsed(migration)
        XCTAssertEqual(
            cfg.tart,
            KinhinConfig.TartConfig(
                macOSProvisionScript: "~/kinhin/provision.sh", linuxProvisionScript: "~/kinhin/provision.sh"))
        XCTAssertEqual(cfg.maxRunners, 3)
        XCTAssertTrue(migration.yaml.contains("# bake my tools"), migration.yaml)
        XCTAssertFalse(migration.yaml.contains("\nprovision_script:"), migration.yaml)
        XCTAssertEqual(migration.changes.count, 1)
        XCTAssertTrue(migration.warnings.contains { $0.contains("per guest OS") }, "\(migration.warnings)")
        XCTAssertTrue(try ConfigMigrator.migrate(migration.yaml, host: .macOS()).isNoop, "idempotent")
    }

    func testAnEmptyTopLevelProvisionScriptIsRemoved() throws {
        let migration = try ConfigMigrator.migrate(
            "accounts: [{name: github, forge: github, scope: acme/widgets}]\nprovision_script: \"\"\n",
            host: .macOS())
        XCTAssertEqual(try parsed(migration).tart, KinhinConfig.TartConfig())
        XCTAssertFalse(migration.yaml.contains("provision_script"), migration.yaml)
    }

    // MARK: - repo:

    func testRepoBecomesTheGitHubAccount() throws {
        let yaml = """
            # fleet for the widgets repo
            repo: acme/widgets
            labels: ["self-hosted", "macos"]
            max_runners: 3   # keep small
            """
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        let cfg = try parsed(migration)
        XCTAssertEqual(cfg.accounts, [AccountConfig(name: "github", forge: .github, scope: "acme/widgets")])
        XCTAssertEqual(cfg.maxRunners, 3)
        XCTAssertTrue(migration.yaml.contains("# fleet for the widgets repo"), "comments elsewhere survive")
        XCTAssertTrue(migration.yaml.contains("max_runners: 3   # keep small"))
        XCTAssertFalse(migration.yaml.contains("repo: acme"), migration.yaml)
        XCTAssertEqual(migration.changes.count, 1)
    }

    func testOrgScopeKeepsItsShape() throws {
        let cfg = try parsed(try ConfigMigrator.migrate("repo: acme\n", host: .macOS()))
        XCTAssertEqual(cfg.accounts.first?.scope, "acme")
    }

    func testEmptyRepoIsJustRemoved() throws {
        let migration = try ConfigMigrator.migrate("repo: \"\"\nlabels: [a]\n", host: .macOS())
        XCTAssertFalse(migration.isNoop)
        XCTAssertFalse(migration.yaml.contains("repo"), migration.yaml)
        XCTAssertTrue(try parsed(migration).accounts.isEmpty)
    }

    // MARK: - gitea: / forgejo:

    func testGiteaAndForgejoBecomeAccounts() throws {
        let yaml = """
            repo: acme/widgets
            gitea:
              instance: https://gitea.example.com
              scope: acme/widgets
              labels: ["macos:host"]
            forgejo:
              instance: https://forge.example.com
              scope: acme
            min_runners: 1
            """
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        let cfg = try parsed(migration)
        XCTAssertEqual(cfg.accounts.map(\.name), ["github", "gitea", "forgejo"])
        XCTAssertEqual(cfg.accounts[1].forge, .gitea)
        XCTAssertEqual(cfg.accounts[1].instance, "https://gitea.example.com")
        XCTAssertEqual(cfg.accounts[1].labels, ["macos:host"])
        XCTAssertEqual(cfg.accounts[2].forge, .forgejo)
        XCTAssertEqual(cfg.minRunners, 1)
        XCTAssertEqual(migration.yaml.components(separatedBy: "accounts:").count - 1, 1, "one accounts: block")
    }

    func testGiteaWithoutInstanceWarns() throws {
        let migration = try ConfigMigrator.migrate("gitea:\n  scope: acme/widgets\n", host: .macOS())
        XCTAssertTrue(migration.warnings.contains { $0.contains("instance") }, "\(migration.warnings)")
    }

    func testGiteaWithoutScopeIsLeftInPlaceWithAWarning() throws {
        let migration = try ConfigMigrator.migrate(
            "gitea:\n  instance: https://g.example.com\nlabels: [a]\n", host: .macOS())
        XCTAssertTrue(migration.isNoop)
        XCTAssertTrue(migration.warnings.contains { $0.contains("gitea:") })
    }

    // MARK: - existing accounts:

    func testLegacyKeysAreAppendedToAnExistingAccountsBlock() throws {
        let yaml = """
            repo: acme/widgets
            accounts:
              - name: work
                forge: gitlab
                scope: group/project
            labels: [a]
            """
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        let cfg = try parsed(migration)
        XCTAssertEqual(cfg.accounts.map(\.name), ["work", "github"])
        XCTAssertTrue(migration.yaml.contains("labels: [a]"))
    }

    func testFlowStyleAccountsCannotBeExtendedAndKeepTheLegacyKey() throws {
        let yaml = "repo: acme/widgets\naccounts: [{name: work, forge: gitlab, scope: group/project}]\n"
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        XCTAssertTrue(migration.isNoop)
        XCTAssertEqual(migration.yaml, yaml)
        XCTAssertTrue(migration.warnings.contains { $0.contains("accounts:") })
    }

    // MARK: - toolchains:

    func testTheOldCachePolicyMovesOutAndTheRestStaysForTheDefaultImage() throws {
        let yaml = """
            repo: acme/widgets
            toolchains:
              specs: ["go@1.23.4", "node@22", "trimtest@v0.1.6"]
              brew: [wget]
              stacks: [flutter]
              releases:
                trimtest: {checksum: "sha256:0000000000000000000000000000000000000000000000000000000000000000"}
              share_cache: true
              cache:
                auto_prune: true
                max_age_days: 30
                max_gb: 20
            labels: [a]
            """
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        let cfg = try parsed(migration)
        XCTAssertEqual(cfg.projects, [])
        XCTAssertEqual(cfg.toolchains?.specs, ["go@1.23.4", "node@22", "trimtest@v0.1.6"])
        XCTAssertEqual(cfg.toolchains?.brew, ["wget"])
        XCTAssertEqual(cfg.toolchains?.stacks, ["flutter"])
        XCTAssertEqual(cfg.toolchains?.releases?["trimtest"]?.checksum?.hasPrefix("sha256:"), true)
        XCTAssertEqual(
            cfg.toolchainCache, KinhinConfig.ToolchainCacheConfig(autoPrune: true, maxAgeDays: 30, maxGB: 20))
        XCTAssertTrue(migration.warnings.contains { $0.contains("share_cache") })
    }

    func testCurrentTopLevelToolchainsAreLeftAlone() throws {
        let yaml = "toolchains:\n  specs: [\"go@1.23.4\"]\n"
        let migration = try ConfigMigrator.migrate(yaml, host: .macOS())
        XCTAssertTrue(migration.isNoop)
        XCTAssertEqual(migration.yaml, yaml)
    }

    // MARK: - Messages and files

    func testRemovedKeyErrorsPointAtTheMigration() {
        for legacy in [
            "repo: acme/widgets", "gitea:\n  scope: a/b\n  instance: https://g.example.com",
            "toolchains:\n  cache:\n    max_gb: 5",
        ] {
            XCTAssertThrowsError(try ConfigLoader.parse(legacy, host: .macOS())) { error in
                XCTAssertTrue(error.localizedDescription.contains(ConfigMigrator.hint), error.localizedDescription)
            }
        }
    }

    func testMigratedLegacyConfigLoadsWhereTheOriginalDoesNot() throws {
        let legacy = "repo: acme/widgets\nlabels: [a]\n"
        XCTAssertThrowsError(try ConfigLoader.parse(legacy, host: .macOS()))
        XCTAssertNoThrow(
            try ConfigLoader.parse(try ConfigMigrator.migrate(legacy, host: .macOS()).yaml, host: .macOS()))
    }

    func testMigratingAFileDoesNotWriteIt() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).yaml")
        let legacy = "repo: acme/widgets\n"
        try legacy.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let migration = try ConfigMigrator.migrate(fileAt: url)
        XCTAssertFalse(migration.isNoop)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), legacy)
    }

    func testMigratingAMissingFileThrowsNotFound() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).yaml")
        XCTAssertThrowsError(try ConfigMigrator.migrate(fileAt: url)) { error in
            XCTAssertEqual(error as? ConfigError, .notFound(url.path))
        }
    }
}
