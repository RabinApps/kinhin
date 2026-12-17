import Synchronization
import XCTest

@testable import KinhinKit

/// The isolation/transport posture `kinhin doctor` reports.
final class DoctorSecuritySectionTests: XCTestCase {
    private let host = HostResources(logicalCores: 10, memoryGB: 32, freeDiskGB: 200, arm64: true)

    private func config(
        softnet: Bool? = nil, shareCache: Bool? = nil, accounts: [AccountConfig] = [],
        projectIsolation: IsolationMode? = nil
    ) -> KinhinConfig {
        var cfg = KinhinConfig.default
        cfg.accounts = [AccountConfig(name: "github", forge: .github, scope: "acme/widgets")] + accounts
        cfg.tartSoftnet = softnet
        if let shareCache {
            cfg.projects = [
                KinhinConfig.ProjectConfig(
                    pattern: "acme/widgets", toolchains: KinhinConfig.ToolchainsConfig(specs: ["node@22"]),
                    shareCache: shareCache, isolation: projectIsolation)
            ]
        }
        return cfg
    }

    private func report(_ cfg: KinhinConfig, softnetInstalled: Bool = true) async -> DoctorReport {
        await DoctorReportBuilder(
            host: host, clt: .ok(version: "26.6"), tartHealth: .healthy, tartList: [],
            config: .loaded(cfg), authLoad: { _ in "tok" }, accountLoad: { _, _ in "tok" },
            softnetInstalled: softnetInstalled,
            hostKeyMarker: FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-no-marker-\(UUID())"),
            tokenFileIsPlain: false
        ).build()
    }

    /// The checklist and the auth half share one Keychain read per account
    /// token, and the doctor probes the Linux runtimes once (the section
    /// reuses the checklist's answers).
    func testDoctorReadsEachAccountTokenOnceAndProbesEachRuntimeOnce() async {
        let reads = Locked<[String: Int]>([:])
        var cfg = config()
        cfg.docker = KinhinConfig.DockerForgeConfig(image: "kinhin-ci-linux")
        let report = await DoctorReportBuilder(
            host: host, clt: .ok(version: "26.6"), tartHealth: .healthy, tartList: [],
            config: .loaded(cfg), authLoad: { _ in "tok" },
            accountLoad: { forge, name in
                reads.withLock { $0["\(forge.rawValue):\(name)", default: 0] += 1 }
                return "tok"
            },
            dockerHealth: .ready, dockerImages: ImageInventory.RuntimeImages(names: ["kinhin-ci-linux:latest"]),
            softnetInstalled: true
        ).build()
        XCTAssertFalse(reads.withLock { $0 }.isEmpty, "the accounts were read")
        XCTAssertTrue(reads.withLock { $0 }.values.allSatisfy { $0 == 1 }, "\(reads.withLock { $0 })")
        XCTAssertEqual(report.docker?.state, .ready)
        XCTAssertEqual(report.docker?.imageFound, true)
        XCTAssertEqual(report.checks.first { $0.id == "docker-image" }?.ok, true)
    }

    /// A fleet that opts out of `strict`, so nothing but `tart_softnet` asks for Softnet.
    private func sharedConfig() -> KinhinConfig {
        var cfg = config()
        cfg.isolation = .shared
        return cfg
    }

    func testStrictByDefaultNeedsSoftnetAndFailsWithoutIt() async throws {
        let section = try XCTUnwrap(DoctorReportBuilder.securitySection(config: config(), softnetInstalled: false))
        XCTAssertTrue(section.softnetEnabled)
        XCTAssertEqual(section.softnetRequired, true)
        XCTAssertFalse(section.ok)
        XCTAssertTrue(try XCTUnwrap(section.fix).contains("kinhin setup repair tart"))
        XCTAssertTrue(section.warnings.isEmpty, "\(section.warnings)")

        let missing = await report(config(), softnetInstalled: false)
        XCTAssertFalse(missing.ready)
        XCTAssertTrue(missing.plainText.contains("NOT INSTALLED"), missing.plainText)
        let installed = await report(config(), softnetInstalled: true).plainText
        XCTAssertTrue(installed.contains("on ✓ (runner VMs are isolated"), installed)
    }

    func testOneStrictAccountAmongSharedOnesNeedsSoftnetForItsVMsOnly() async throws {
        var cfg = config(accounts: [AccountConfig(name: "lab", forge: .github, scope: "acme/lab")])
        cfg.projects = [KinhinConfig.ProjectConfig(pattern: "acme/lab", isolation: .shared)]
        let section = try XCTUnwrap(DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: true))
        XCTAssertFalse(section.softnetEnabled)
        XCTAssertEqual(section.softnetRequired, true)
        XCTAssertTrue(section.ok)
        XCTAssertTrue(section.warnings.contains { $0.hasPrefix("runner VMs that are not isolation: strict") })
        let text = await report(cfg).plainText
        XCTAssertTrue(text.contains("on for strict VMs only"), text)
        XCTAssertFalse(try XCTUnwrap(DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: false)).ok)
    }

    func testAFleetWithoutTartNeedsNoSoftnet() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(), softnetInstalled: false, usesTart: false))
        XCTAssertEqual(section.softnetRequired, false)
        XCTAssertTrue(section.ok)
        XCTAssertTrue(section.warnings.isEmpty)
        XCTAssertEqual(section.isolation?.strictNeedsSoftnet, false)
    }

    func testAStrictVMTaskNeedsSoftnet() throws {
        var cfg = sharedConfig()
        cfg.tasks = [TaskDefinition(name: "nightly", run: "true")]
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: false, isMacOSHost: true))
        XCTAssertFalse(section.ok)
        cfg.tasks = [TaskDefinition(name: "nightly", run: "true", runtime: .container)]
        XCTAssertTrue(
            try XCTUnwrap(
                DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: false, isMacOSHost: true)
            ).ok)
        // A Linux host has no Tart VM to boot, so the same strict task is refused rather than run: Softnet is not what
        // it needs, and the section does not ask for it.
        cfg.tasks = [TaskDefinition(name: "nightly", run: "true")]
        XCTAssertTrue(
            try XCTUnwrap(
                DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: false, isMacOSHost: false)
            ).ok)
    }

    func testSharedFleetAdvisesAboutTheSharedNetwork() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: sharedConfig(), softnetInstalled: false))
        XCTAssertFalse(section.softnetEnabled)
        XCTAssertTrue(section.ok, "an advisory never blocks readiness")
        XCTAssertNil(section.fix)
        XCTAssertEqual(section.warnings.count, 1)
        XCTAssertTrue(section.warnings[0].contains("tart_softnet: true"))
    }

    func testNoNetworkAdvisoryWhenTartIsNotInUse() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: sharedConfig(), softnetInstalled: false, tartHealthy: false))
        XCTAssertTrue(section.warnings.isEmpty)
    }

    func testSoftnetOnAndInstalledIsQuiet() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(softnet: true), softnetInstalled: true))
        XCTAssertTrue(section.softnetEnabled)
        XCTAssertTrue(section.softnetInstalled)
        XCTAssertTrue(section.ok)
        XCTAssertTrue(section.warnings.isEmpty)
    }

    func testSoftnetOnButMissingIsAFailureWithTheInstallCommand() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(softnet: true), softnetInstalled: false))
        XCTAssertFalse(section.ok)
        XCTAssertTrue(try XCTUnwrap(section.fix).contains("kinhin setup repair tart"))
    }

    func testInsecureHTTPAccountsAndSharedCacheAreListed() throws {
        let lan = AccountConfig(
            name: "lab", forge: .gitea, scope: "me/repo", instance: "http://gitea.lan:3000", allowInsecureHTTP: true)
        let local = AccountConfig(name: "dev", forge: .gitea, scope: "me/r2", instance: "http://localhost:3000")
        let secure = AccountConfig(name: "ok", forge: .gitlab, scope: "g/p", instance: "https://gitlab.example.com")
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config(
                    softnet: true, shareCache: true, accounts: [lan, local, secure], projectIsolation: .off),
                softnetInstalled: true)
        )
        XCTAssertEqual(section.insecureHTTPAccounts, ["lab"], "loopback and https accounts are not flagged")
        XCTAssertTrue(section.sharedCacheWritable, "isolation: none shares the cache itself")
        XCTAssertEqual(section.warnings.count, 5, "the two forges a strict runner cannot reach are named too")
        XCTAssertTrue(section.warnings.contains { $0.contains("'lab'") && $0.contains("plain http") })
        XCTAssertTrue(section.warnings.contains { $0.contains("share_cache") })
        XCTAssertTrue(section.warnings.contains { $0.contains("isolation: none for project acme/widgets") })
    }

    func testShareCacheWithoutIsolationNoneIsAPrivateCopyNotAnAdvisory() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(softnet: true, shareCache: true), softnetInstalled: true)
        )
        XCTAssertFalse(section.sharedCacheWritable)
        XCTAssertTrue(section.warnings.isEmpty, "\(section.warnings)")
    }

    // MARK: - isolation posture

    func testPostureOfAnUnconfiguredFleet() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(softnet: true), softnetInstalled: true))
        let posture = try XCTUnwrap(section.isolation)
        XCTAssertNil(posture.fleetMode)
        XCTAssertEqual(posture.untrustedDefault, "strict")
        XCTAssertEqual(posture.runnersPerVM, 1)
        XCTAssertTrue(posture.overrides.isEmpty)
        XCTAssertTrue(posture.unisolated.isEmpty)
        XCTAssertTrue(posture.sharedGuestsWithoutRunnerUsers.isEmpty)
        XCTAssertTrue(posture.strictNeedsSoftnet)
    }

    func testPostureListsOverridesAndUnisolatedScopes() throws {
        var cfg = config(softnet: true, shareCache: false, projectIsolation: .strict)
        cfg.isolation = .shared
        cfg.runtimes = .init(routes: [
            .init(pattern: "acme/scripts", runtime: .host, consent: true, isolation: .off),
            .init(pattern: "acme/web", runtime: .tart, isolation: .strict),
        ])
        let posture = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: true)?.isolation)
        XCTAssertEqual(posture.fleetMode, "shared")
        XCTAssertEqual(
            posture.overrides,
            ["project acme/widgets": "strict", "route acme/scripts": "none", "route acme/web": "strict"])
        XCTAssertEqual(posture.unisolated, ["route acme/scripts"])
        let warnings = try XCTUnwrap(DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: true)).warnings
        XCTAssertTrue(warnings.contains { $0.contains("isolation: none for route acme/scripts") })
    }

    func testPostureListsAccountsThatChooseTheirOwnLevel() throws {
        var cfg = config(softnet: true)
        // Only accounts that are not strict: one that is would cap every VM at one runner.
        cfg.accounts = [
            AccountConfig(name: "ci", forge: .bitbucket, scope: "acme", isolation: .shared),
            AccountConfig(name: "lab", forge: .github, scope: "lab", isolation: .off),
        ]
        cfg.runnersPerVM = 2
        let posture = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: true)?.isolation)
        XCTAssertEqual(posture.overrides, ["account ci": "shared", "account lab": "none"])
        XCTAssertEqual(posture.unisolated, ["account lab"])
        XCTAssertEqual(posture.sharedGuestsWithoutRunnerUsers, ["ci"])
    }

    func testPostureFlagsSharedGuestsOnForgesWithoutRunnerUsers() throws {
        var cfg = config(softnet: true, accounts: [AccountConfig(name: "ci", forge: .bitbucket, scope: "acme")])
        cfg.runnersPerVM = 2
        cfg.isolation = .shared
        let section = try XCTUnwrap(DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: true))
        XCTAssertEqual(section.isolation?.sharedGuestsWithoutRunnerUsers, ["ci"])
        XCTAssertTrue(
            section.warnings.contains { $0.contains("account 'ci'") && $0.contains("does not keep them apart") })
        cfg.isolation = .strict
        let strict = try XCTUnwrap(DoctorReportBuilder.securitySection(config: cfg, softnetInstalled: true))
        XCTAssertEqual(strict.isolation?.sharedGuestsWithoutRunnerUsers, [], "strict runs one runner per VM")
    }

    func testStrictNeedsSoftnetUnlessTheFleetOptsOut() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(softnet: true), softnetInstalled: false))
        XCTAssertTrue(section.isolation?.strictNeedsSoftnet == true)
        var off = config(softnet: true)
        off.isolation = .off
        let none = try XCTUnwrap(DoctorReportBuilder.securitySection(config: off, softnetInstalled: false))
        XCTAssertFalse(none.isolation?.strictNeedsSoftnet ?? true)
    }

    func testTheSecurityBlockStaysBackwardCompatible() throws {
        let old =
            #"{"softnetEnabled": true, "softnetInstalled": true, "ok": true, "fix": null, "insecureHTTPAccounts": [], "sharedCacheWritable": false, "warnings": []}"#
        let decoded = try JSONDecoder().decode(DoctorReport.SecuritySection.self, from: Data(old.utf8))
        XCTAssertNil(decoded.isolation, "a report from before isolation still decodes")
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(config: config(softnet: true), softnetInstalled: true))
        let json = try XCTUnwrap(
            String(data: try JSONEncoder().encode(section), encoding: .utf8))
        for key in [
            "softnetEnabled", "sharedCacheWritable", "warnings", "insecureHTTPAccounts", "isolation",
            "strictNeedsSoftnet",
        ] {
            XCTAssertTrue(json.contains("\"\(key)\""), key)
        }
    }

    func testNoSectionWhenTheConfigDidNotParse() {
        XCTAssertNil(DoctorReportBuilder.securitySection(config: nil))
    }

    // MARK: - Whole report

    func testReportCarriesTheSectionAndAFailureBlocksReadiness() async throws {
        let healthy = await report(config(softnet: true), softnetInstalled: true)
        XCTAssertEqual(try XCTUnwrap(healthy.security).ok, true)

        let broken = await report(config(softnet: true), softnetInstalled: false)
        XCTAssertFalse(try XCTUnwrap(broken.security).ok)
        XCTAssertFalse(broken.ready, "the fleet would refuse to start")

        let advisoryOnly = await report(sharedConfig(), softnetInstalled: false)
        XCTAssertEqual(advisoryOnly.ready, healthy.ready, "advisories do not change readiness")
    }

    func testAPlainTokenFileIsAnAdvisoryOnlyWhenTheHostKeepsTokensInOne() {
        let plain = DoctorReportBuilder.securitySection(
            config: config(softnet: true), softnetInstalled: true, tokenFileIsPlain: true)
        XCTAssertTrue(try XCTUnwrap(plain).warnings.contains { $0.contains("plain owner-only file") })
        let sealed = DoctorReportBuilder.securitySection(
            config: config(softnet: true), softnetInstalled: true, tokenFileIsPlain: false)
        XCTAssertEqual(try XCTUnwrap(sealed).warnings, [])
    }

    func testPlainTextShowsSoftnetStateAndAdvisories() async {
        var optedOut = config(shareCache: true, projectIsolation: .off)
        optedOut.isolation = .shared
        let off = await report(optedOut).plainText
        XCTAssertTrue(off.contains("softnet:"), off)
        XCTAssertTrue(off.contains("off (runner VMs share one network)"), off)
        XCTAssertTrue(off.contains("a project has share_cache on"), off)
        XCTAssertTrue(off.contains("isolation:"), off)
        let unset = await report(config()).plainText
        XCTAssertTrue(unset.contains("unset, so strict for every runner VM and container"), unset)

        let on = await report(config(softnet: true)).plainText
        XCTAssertTrue(on.contains("on ✓ (runner VMs are isolated"), on)
        XCTAssertTrue(on.contains("no advisories ✓"), on)

        let missing = await report(config(softnet: true), softnetInstalled: false).plainText
        XCTAssertTrue(missing.contains("NOT INSTALLED"), missing)
    }

    func testSectionRoundTripsThroughJSON() async throws {
        let original = await report(config(softnet: true, shareCache: true))
        let decoded = try JSONDecoder().decode(DoctorReport.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(decoded.security, original.security)
    }

    func testStrictNamesAnOldTartAnOldContainerAndSoftnetWithoutRoot() throws {
        let config = config()
        let tart = DoctorReportBuilder.securitySection(
            config: config, softnetInstalled: true, softnetHasRules: true, isMacOSHost: true, tartHasRules: false)
        XCTAssertTrue(try XCTUnwrap(tart?.fix).contains("openai/tools/tart"))
        let container = DoctorReportBuilder.securitySection(
            config: config, softnetInstalled: true, softnetHasRules: true, isMacOSHost: true,
            containerHasVMInit: false)
        XCTAssertTrue(try XCTUnwrap(container?.fix).contains("1.7"))
        let softnet = DoctorReportBuilder.securitySection(
            config: config, softnetInstalled: true, softnetHasRules: true, isMacOSHost: true,
            softnetRunsAsRoot: false)
        XCTAssertNil(softnet?.fix)
        XCTAssertTrue(try XCTUnwrap(softnet?.warnings).contains { $0.contains("set-user-ID") })
    }
}
