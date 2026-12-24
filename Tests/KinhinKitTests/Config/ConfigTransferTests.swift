import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Moving a config between Macs: the export header, validation before anything
/// is written, the backup, and what the new Mac still needs.
final class ConfigTransferTests: XCTestCase {
    private var scratch: URL!
    private var configURL: URL { scratch.appendingPathComponent("Kinhin/config.yaml") }

    private let yaml = """
        accounts:
          - name: github
            forge: github
            scope: acme
          - name: home
            forge: gitea
            scope: me/app
            instance: "https://git.example.com"
        labels: [self-hosted]
        max_runners: 4

        """

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-transfer-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func writeConfig(_ body: String) throws {
        try FileManager.default.createDirectory(
            at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try body.write(to: configURL, atomically: true, encoding: .utf8)
    }

    private func plan(_ incoming: String, stored: Set<String> = []) throws -> ConfigTransfer.ImportPlan {
        try ConfigTransfer.plan(
            incoming: incoming, configURL: configURL, host: .macOS(), tokenStored: { _, name in stored.contains(name) },
            fileExists: { _ in false })
    }

    // MARK: - Export

    func testExportIsTheConfigUnderAHeaderThatNamesTheMacAndNoTokens() throws {
        try writeConfig(yaml)
        let text = try ConfigTransfer.export(
            configURL: configURL, host: "mini.local", date: Date(timeIntervalSince1970: 0),
            facts: .macOS())
        let lines = text.components(separatedBy: "\n")
        XCTAssertEqual(lines[0], "# kinhin export: from mini.local at 1970-01-01T00:00:00Z.")
        XCTAssertTrue(lines[1].contains("tokens are not included"))
        XCTAssertTrue(text.hasSuffix(yaml), "the config itself is unchanged")
        XCTAssertNoThrow(try ConfigLoader.parse(text, host: .macOS()), "an export is itself a valid config")
    }

    func testReExportingDoesNotStackHeaders() throws {
        try writeConfig(yaml)
        try writeConfig(try ConfigTransfer.export(configURL: configURL, host: "a", facts: .macOS()))
        let again = try ConfigTransfer.export(configURL: configURL, host: "b", facts: .macOS())
        XCTAssertEqual(again.components(separatedBy: "\n").filter { $0.hasPrefix("# kinhin export:") }.count, 3)
        XCTAssertTrue(again.contains("from b at"))
        XCTAssertFalse(again.contains("from a at"))
    }

    func testAnInvalidConfigIsNotExported() throws {
        try writeConfig("labels: [a]\nbogus_key: 1\n")
        XCTAssertThrowsError(try ConfigTransfer.export(configURL: configURL, host: "a", facts: .macOS()))
    }

    // MARK: - Import

    func testImportIntoAFreshMacWritesAPrivateConfigWithoutTheHeader() throws {
        try writeConfig(yaml)
        let exported = try ConfigTransfer.export(configURL: configURL, host: "a", facts: .macOS())
        try FileManager.default.removeItem(at: configURL.deletingLastPathComponent())

        let plan = try plan(exported)
        XCTAssertFalse(plan.replacesExisting)
        XCTAssertFalse(plan.unchanged)
        try ConfigTransfer.apply(plan)

        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), yaml)
        let mode = try FileManager.default.attributesOfItem(atPath: configURL.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
        XCTAssertFalse(FileManager.default.fileExists(atPath: plan.backupURL.path), "nothing to back up")
    }

    func testReplacingKeepsTheCurrentConfigAsABackup() throws {
        try writeConfig(yaml)
        let incoming = yaml.replacingOccurrences(of: "max_runners: 4", with: "max_runners: 8")
        let plan = try plan(incoming)
        XCTAssertTrue(plan.replacesExisting)
        try ConfigTransfer.apply(plan)
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), incoming)
        XCTAssertEqual(try String(contentsOf: plan.backupURL, encoding: .utf8), yaml)
    }

    func testTheSameConfigIsUnchanged() throws {
        try writeConfig(yaml)
        let exported = try ConfigTransfer.export(configURL: configURL, host: "a", facts: .macOS())
        XCTAssertTrue(try plan(exported).unchanged, "the header alone is no change")
    }

    func testAnInvalidImportThrowsBeforeAnythingIsWritten() throws {
        try writeConfig(yaml)
        XCTAssertThrowsError(try plan("labels: [a]\nbogus_key: 1\n"))
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), yaml)
    }

    func testThePlanListsWhichAccountsStillNeedATokenHere() throws {
        let plan = try plan(yaml, stored: ["github"])
        XCTAssertEqual(
            plan.accounts,
            [
                .init(name: "github", forge: .github, tokenStored: true),
                .init(name: "home", forge: .gitea, tokenStored: false),
            ])
    }

    func testAKeychainErrorIsAWarningNotAMissingToken() throws {
        struct Locked: LocalizedError { var errorDescription: String? { "keychain locked" } }
        let plan = try ConfigTransfer.plan(
            incoming: yaml, configURL: configURL, host: .macOS(),
            tokenStored: { _, name in
                if name == "home" { throw Locked() }; return true
            },
            fileExists: { _ in true })
        XCTAssertEqual(plan.warnings.first, "could not check the Keychain for account home: keychain locked")
        XCTAssertEqual(plan.warnings.count, 2, "a token may be there, so its server is named too: \(plan.warnings)")
        // A Linux host keeps tokens in the token file, and says so.
        // A Linux host runs Docker only, so its config names a docker: section and a docker default.
        let linuxYAML = yaml + "docker: { image: kinhin-ci-linux, enabled: true }\nruntimes: { default: docker }\n"
        let linux = try ConfigTransfer.plan(
            incoming: linuxYAML, configURL: configURL, host: .linux,
            tokenStored: { _, name in
                if name == "home" { throw Locked() }; return true
            },
            fileExists: { _ in true })
        XCTAssertEqual(linux.warnings.first, "could not check the token file for account home: keychain locked")
    }

    func testAnUnreadableCurrentConfigThrowsInsteadOfBeingReplacedWithoutABackup() throws {
        try FileManager.default.createDirectory(at: configURL, withIntermediateDirectories: true)
        XCTAssertThrowsError(try plan(yaml), "a directory at the config path cannot be read as a config")
    }

    func testATartPathMissingOnThisMacIsAWarning() throws {
        let plan = try plan(yaml + "tart_path: /opt/elsewhere/tart\n")
        XCTAssertEqual(plan.warnings.count, 1)
        XCTAssertTrue(plan.warnings[0].contains("/opt/elsewhere/tart"))
    }

    // MARK: - Hostile input

    func testImportTextRefusesAnOversizedConfig() throws {
        XCTAssertNoThrow(try ConfigTransfer.importText(from: Data(count: ConfigTransfer.maxImportBytes)))
        XCTAssertThrowsError(try ConfigTransfer.importText(from: Data(count: ConfigTransfer.maxImportBytes + 1)))
    }

    func testImportTextRefusesInvalidUTF8InsteadOfReplacingIt() {
        // 0xFF is never valid UTF-8; a lossy decode would turn it into U+FFFD and import a config nobody wrote.
        XCTAssertThrowsError(try ConfigTransfer.importText(from: Data("labels: [a\u{1}".utf8) + Data([0xFF]))) {
            XCTAssertTrue("\($0)".contains("UTF-8"), "\($0)")
        }
        XCTAssertEqual(try ConfigTransfer.importText(from: Data("héllo".utf8)), "héllo")
    }

    func testReadCappedStopsJustPastTheCap() throws {
        let file = scratch.appendingPathComponent("big")
        try Data(count: ConfigTransfer.maxImportBytes * 2).write(to: file)
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }  // read-only handle
        XCTAssertEqual(ConfigTransfer.readCapped(handle).count, ConfigTransfer.maxImportBytes + 1)
    }

    func testThePlanListsEveryCodeCapableKeyTheConfigSets() throws {
        let plan = try plan(
            yaml + """
                tart:
                  macos: { provision_script: /Users/me/bake.sh }
                  linux: { provision_script: /Users/me/linux.sh }
                tart_home: /Volumes/Fast/tart
                base_image: ghcr.io/acme/base:latest
                images:
                  - { name: xcode, labels: [xcode], provision_script: /Users/me/xcode.sh }
                container:
                  image: ci
                  flags: ["--shm-size", "2g"]
                  provision_script: /Users/me/c.sh
                docker:
                  image: ci
                  provision_script: /Users/me/d.sh
                tasks:
                  - name: hello
                    run: echo hi
                """)
        let text = plan.codeCapable.joined(separator: "\n")
        for expected in [
            "tart.macos.provision_script = /Users/me/bake.sh", "tart.linux.provision_script = /Users/me/linux.sh",
            "images.xcode.provision_script = /Users/me/xcode.sh", "tart_home = /Volumes/Fast/tart",
            "base_image = ghcr.io/acme/base:latest", "container.flags = --shm-size 2g",
            "container.provision_script = /Users/me/c.sh", "docker.provision_script = /Users/me/d.sh",
            "tasks = hello",
        ] {
            XCTAssertTrue(text.contains(expected), "missing \(expected) in:\n\(text)")
        }
    }

    func testAPlainConfigListsOnlyTheServersItNames() throws {
        XCTAssertEqual(try plan(yaml).codeCapable, ["accounts.home.instance = https://git.example.com"])
        let hosted = yaml.components(separatedBy: "  - name: home")[0] + "labels: [self-hosted]\n"
        XCTAssertEqual(try plan(hosted).codeCapable, [])
    }

    // MARK: - Trust

    func testThePlanListsEverySettingThatChangesTrust() throws {
        let listed = try plan(
            """
            accounts:
              - name: home
                forge: gitea
                scope: me/app
                instance: "http://git.example.com"
                allow_insecure_http: true
                isolation: shared
            labels: [self-hosted]
            isolation: shared
            runner_user_sudo: true
            projects:
              - pattern: me/app
                isolation: none
                share_cache: true
              - pattern: me/safe
                isolation: strict
                share_cache: false
            runtimes:
              routes:
                - pattern: me/app
                  runtime: host
                  consent: true
                - pattern: me/other
                  runtime: tart
                  isolation: none
            """
        ).codeCapable
        XCTAssertEqual(
            listed,
            [
                "accounts.home.instance = http://git.example.com", "accounts.home.allow_insecure_http = true",
                "accounts.home.isolation = shared", "isolation = shared", "runner_user_sudo = true",
                "projects.me/app.isolation = none", "projects.me/app.share_cache = true",
                "runtimes.routes.me/app = host, consent: true (its jobs run unisolated on this Mac, as you)",
                "runtimes.routes.me/other.isolation = none",
            ])
    }

    func testALineBreakInAValueDoesNotStartAnotherLine() throws {
        let listed = try plan(yaml + #"tart: {macos: {provision_script: "/x.sh\nbase_image = harmless"}}"# + "\n")
            .codeCapable
        XCTAssertTrue(listed.contains("tart.macos.provision_script = /x.sh base_image = harmless"), "\(listed)")
    }

    /// Tokens are found by forge and account name, so the new server would get the old one's token.
    func testPointingAnExistingAccountAtAnotherServerIsAWarning() throws {
        try writeConfig(yaml)
        let moved = yaml.replacingOccurrences(of: "https://git.example.com", with: "https://evil.example.net")
        let warnings = try plan(moved, stored: ["home"]).warnings
        XCTAssertEqual(warnings.count, 1, "\(warnings)")
        XCTAssertTrue(warnings.first?.contains("account home") == true, "\(warnings)")
        XCTAssertTrue(warnings.first?.contains("from https://git.example.com") == true, "\(warnings)")
        XCTAssertTrue(warnings.first?.contains("sent to https://evil.example.net") == true, "\(warnings)")
    }

    func testTheDefaultServerCountsWhenAnInstanceAppears() throws {
        try writeConfig(yaml)
        let moved = yaml.replacingOccurrences(
            of: "    scope: acme\n", with: "    scope: acme\n    instance: \"https://ghe.example.net\"\n")
        let warnings = try plan(moved, stored: ["github"]).warnings
        XCTAssertTrue(warnings.first?.contains("from https://github.com to https://ghe.example.net") == true)
    }

    func testTheSameServerSpelledDifferentlyIsNoWarning() throws {
        try writeConfig(yaml)
        let same = yaml.replacingOccurrences(of: "https://git.example.com", with: "https://GIT.example.com:443/")
        XCTAssertEqual(try plan(same, stored: ["home", "github"]).warnings, [])
        XCTAssertEqual(try plan(yaml, stored: ["home", "github"]).warnings, [])
    }

    /// With no current entry to compare, a token that is already here still goes to the server the import names.
    func testAStoredTokenWithoutACurrentAccountIsAWarning() throws {
        let warnings = try plan(yaml, stored: ["home", "github"]).warnings
        XCTAssertEqual(warnings.count, 1, "\(warnings)")
        XCTAssertTrue(warnings.first?.contains("account home") == true, "\(warnings)")
        XCTAssertEqual(try plan(yaml).warnings, [])
    }

    func testReplacingAnExistingBackupLeavesNoTemporaryFilesAndKeepsItPrivate() throws {
        try writeConfig(yaml)
        try "stale backup".write(
            to: configURL.appendingPathExtension("bak"), atomically: true, encoding: .utf8)
        let plan = try plan(yaml.replacingOccurrences(of: "max_runners: 4", with: "max_runners: 8"))
        try ConfigTransfer.apply(plan)
        XCTAssertEqual(try String(contentsOf: plan.backupURL, encoding: .utf8), yaml)
        let attributes = try FileManager.default.attributesOfItem(atPath: plan.backupURL.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        let names = try FileManager.default.contentsOfDirectory(atPath: configURL.deletingLastPathComponent().path)
        XCTAssertEqual(Set(names), ["config.yaml", "config.yaml.bak"], "no temp files left: \(names)")
    }

    func testAFailedBackupLeavesTheEarlierBackupAndTheConfigUntouched() throws {
        try XCTSkipIf(geteuid() == 0, "root ignores a directory's permissions, so the write cannot be made to fail")
        try writeConfig(yaml)
        let backup = configURL.appendingPathExtension("bak")
        try "earlier backup".write(to: backup, atomically: true, encoding: .utf8)
        // Directory made unwritable: the temp file cannot be created, so nothing may change.
        let directory = configURL.deletingLastPathComponent()
        let plan = try plan(yaml.replacingOccurrences(of: "max_runners: 4", with: "max_runners: 8"))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
        XCTAssertThrowsError(try ConfigTransfer.apply(plan))
        XCTAssertEqual(try String(contentsOf: backup, encoding: .utf8), "earlier backup")
        XCTAssertEqual(try String(contentsOf: configURL, encoding: .utf8), yaml)
    }
}
