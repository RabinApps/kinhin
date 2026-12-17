import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// `isolation:` in config.yaml: parsing at each level and the shared-guest validation.
final class IsolationConfigTests: XCTestCase {
    private func yaml(
        forge: String = "github", scope: String = "acme/web", top: String = "", projects: String = "",
        routes: String = ""
    ) -> String {
        """
        accounts:
          - name: main
            forge: \(forge)
            scope: "\(scope)"
        labels: [x]
        \(top)
        \(projects.isEmpty ? "" : "projects:\n\(projects)")
        \(routes.isEmpty ? "" : "runtimes:\n  routes:\n\(routes)")
        """
    }

    private func message(_ text: String) -> String? {
        do {
            _ = try ConfigLoader.parse(text, host: .macOS())
            return nil
        } catch ConfigError.invalid(let message) {
            return message
        } catch {
            return "\(error)"
        }
    }

    // MARK: - Parsing

    func testAccountIsolationIsParsedValidatedAndWritten() throws {
        let text =
            "accounts:\n  - name: ado\n    forge: azuredevops\n    scope: Default\n"
            + "    instance: https://dev.azure.com/acme\n    isolation: shared\n"
        let cfg = try ConfigLoader.parse(text, host: .macOS())
        XCTAssertEqual(cfg.accounts.first?.isolation, .shared)
        XCTAssertNil(cfg.isolation, "the fleet's mode is untouched")
        XCTAssertTrue(AccountsConfigEditor.sectionText(cfg.accounts).contains("isolation: shared"))
        let bad = try XCTUnwrap(message(text.replacingOccurrences(of: "shared", with: "loose")))
        XCTAssertTrue(bad.contains("account 'ado' isolation"), bad)
    }

    /// One key for every mode: `isolation:` decides how runners are kept apart, `runners_per_vm` how many share a VM.
    func testRunnersPerVMIsKeptInEveryMode() throws {
        for mode in ["", "isolation: strict\n", "isolation: shared\n", "isolation: none\n"] {
            XCTAssertEqual(
                try ConfigLoader.parse(
                    yaml(top: mode + "runners_per_vm: 2"),
                    host: .macOS()
                ).runnersPerVM, 2, mode)
        }
        for bad in ["0", "9"] {
            let text = try XCTUnwrap(message(yaml(top: "isolation: strict\nrunners_per_vm: \(bad)")), bad)
            XCTAssertTrue(text.contains("runners_per_vm must be"), text)
        }
    }

    func testTheRemovedStrictKeyNamesItsReplacement() throws {
        for value in ["1", "2", "9"] {
            let text = try XCTUnwrap(message(yaml(top: "strict_runners_per_vm: \(value)")), value)
            XCTAssertTrue(text.contains("strict_runners_per_vm is gone"), text)
            XCTAssertTrue(text.contains("set runners_per_vm: N"), text)
        }
        XCTAssertThrowsError(
            try ConfigTransfer.plan(
                incoming: yaml(top: "strict_runners_per_vm: 2"),
                configURL: URL(fileURLWithPath: "/nonexistent/config.yaml"), host: .macOS(),
                tokenStored: { _, _ in false }))
    }

    func testValidateNotesSayWhatSharingAStrictVMMeans() {
        func notes(_ top: String, forge: String = "github") -> String {
            ConfigLoader.notes(forYAML: yaml(forge: forge, top: "image: base\n" + top), host: .macOS()).joined(
                separator: "\n")
        }
        let upgraded = notes("runners_per_vm: 2")
        XCTAssertTrue(upgraded.contains("no VM boundary between those jobs"), upgraded)
        XCTAssertTrue(upgraded.contains("without sudo"), upgraded)
        XCTAssertTrue(notes("runners_per_vm: 2", forge: "gitlab").contains("every instance gets one runner"))
        let linux = notes("runners_per_vm: 2\nbase_image: \(TartBaseImage.defaultLinuxReference)")
        XCTAssertTrue(linux.contains("strict keeps one runner in each of these: Linux Tart VMs"), linux)
        XCTAssertFalse(linux.contains("no VM boundary"), linux)
        XCTAssertEqual(notes("runners_per_vm: 1"), "")
        XCTAssertEqual(notes("isolation: shared\nrunners_per_vm: 2"), "")
    }

    func testAbsentKeysLeaveTheModeUnset() throws {
        let cfg = try ConfigLoader.parse(yaml(), host: .macOS())
        XCTAssertNil(cfg.isolation)
    }

    func testEachLevelParses() throws {
        let cfg = try ConfigLoader.parse(
            yaml(
                top: "isolation: shared",
                projects: "  - pattern: acme/web\n    isolation: strict",
                routes: "    - pattern: acme/web\n      runtime: tart\n      isolation: none"), host: .macOS())
        XCTAssertEqual(cfg.isolation, .shared)
        XCTAssertEqual(cfg.projects.first?.isolation, .strict)
        XCTAssertEqual(cfg.runtimes?.routes.first?.isolation, .off)
    }

    func testAnUnknownModeNamesTheKeyAndTheChoices() {
        let top = message(yaml(top: "isolation: paranoid"))
        XCTAssertTrue(top?.contains("isolation must be one of strict, shared, none") == true, top ?? "")
        let project = message(yaml(projects: "  - pattern: acme/web\n    isolation: strct"))
        XCTAssertTrue(project?.contains("projects 'acme/web' isolation") == true, project ?? "")
        XCTAssertTrue(project?.contains("did you mean 'strict'") == true, project ?? "")
        let route = message(yaml(routes: "    - pattern: acme/web\n      runtime: tart\n      isolation: x"))
        XCTAssertTrue(route?.contains("runtimes.routes entry 'acme/web' isolation") == true, route ?? "")
    }

    /// Routes match a repository exactly, so a wildcard route would set no isolation at all.
    func testAWildcardRouteCannotSetIsolation() throws {
        for pattern in ["acme/*", "*/web", "acme/web-*", "acme/*@CI"] {
            let text = yaml(routes: "    - pattern: \"\(pattern)\"\n      runtime: tart\n      isolation: strict")
            let said = message(text) ?? ""
            XCTAssertTrue(said.contains(pattern) && said.contains("projects:"), "\(pattern): \(said)")
        }
        XCTAssertNil(message(yaml(routes: "    - pattern: \"acme/*\"\n      runtime: tart")))
    }

    func testAHostRouteCanOnlyBeUnisolated() throws {
        let host = "    - pattern: acme/web\n      runtime: host\n      consent: true\n"
        let strict = message(yaml(routes: host + "      isolation: strict"))
        XCTAssertTrue(strict?.contains("host jobs run unisolated") == true, strict ?? "")
        XCTAssertNotNil(message(yaml(routes: host + "      isolation: shared")))
        let none = try ConfigLoader.parse(yaml(routes: host + "      isolation: none"), host: .macOS())
        XCTAssertEqual(none.runtimes?.routes.first?.isolation, .off)
    }

    func testAFleetWideStrictForcesSoftnetAndKeepsTheRunners() throws {
        let cfg = try ConfigLoader.parse(
            yaml(top: "isolation: strict\nrunners_per_vm: 3\ntart_softnet: false"),
            host: .macOS())
        XCTAssertEqual(cfg.runnersPerVM, 3)
        XCTAssertEqual(cfg.tartSoftnet, true)
    }

    func testOtherFleetModesLeaveRunnersAndSoftnetAlone() throws {
        let cfg = try ConfigLoader.parse(yaml(top: "isolation: shared\nrunners_per_vm: 3"), host: .macOS())
        XCTAssertEqual(cfg.runnersPerVM, 3)
        XCTAssertNil(cfg.tartSoftnet)
    }

    func testUnknownKeysAreStillCaughtInProjectsAndRoutes() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(yaml(projects: "  - pattern: acme/web\n    isolaton: strict"), host: .macOS()))
    }

    // MARK: - runners_per_vm on forges without runner users

    func testSharedGuestsAreRefusedWhereAForgeCannotKeepRunnersApart() {
        let result = message(yaml(forge: "bitbucket", top: "runners_per_vm: 2"))
        XCTAssertTrue(result?.contains("does not keep runners apart") == true, result ?? "accepted")
        XCTAssertTrue(result?.contains("isolation: shared") == true, result ?? "")
    }

    func testSharedOrNoneOrStrictOptsOutOfTheRefusal() throws {
        for mode in ["shared", "none", "strict"] {
            let cfg = try ConfigLoader.parse(
                yaml(forge: "bitbucket", top: "runners_per_vm: 2\nisolation: \(mode)"), host: .macOS())
            XCTAssertEqual(cfg.isolation?.rawValue, mode)
        }
    }

    func testAnAccountLooserThanAStrictFleetDoesNotOptItOut() throws {
        func text(_ strictAccount: String) -> String {
            """
            isolation: strict
            runners_per_vm: 2
            labels: [x]
            accounts:
              - name: team
                forge: bitbucket
                scope: acme/web
                isolation: shared
            \(strictAccount)
            """
        }
        let result = message(text(""))
        XCTAssertTrue(result?.contains("does not keep runners apart") == true, result ?? "accepted")

        let held = try ConfigLoader.parse(text("  - {name: gh, forge: github, scope: acme/api}"), host: .macOS())
        XCTAssertEqual(FleetEngine.effectiveRunnersPerVM(config: held), 1, "a strict account holds every VM to one")
    }

    func testAProjectLevelModeDoesNotOptTheFleetOut() {
        let text = yaml(
            forge: "bitbucket", top: "runners_per_vm: 2", projects: "  - pattern: acme/web\n    isolation: shared")
        XCTAssertNotNil(message(text), "runners_per_vm is fleet-wide, so the opt-in must be too")
    }

    func testOneRunnerPerVMAndRunnerUserForgesAreNeverRefused() throws {
        _ = try ConfigLoader.parse(yaml(forge: "gitlab", top: "runners_per_vm: 1"), host: .macOS())
        for forge in ["github", "gitea", "forgejo", "gitlab"] {
            let instance = forge == "github" ? "" : "\n    instance: https://git.example.com"
            let text = """
                accounts:
                  - name: main
                    forge: \(forge)
                    scope: "acme/web"\(instance)
                labels: [x]
                runners_per_vm: 3
                """
            XCTAssertNil(message(text), forge)
        }
    }
}
