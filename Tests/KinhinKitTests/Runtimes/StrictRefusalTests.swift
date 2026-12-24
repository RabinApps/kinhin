import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class StrictRefusalTests: XCTestCase {
    private let strict = IsolationPolicy.make(.strict, explicit: false, origin: .unknown)

    private func route(_ policy: IsolationPolicy) -> RepoRoute {
        RepoRoute(repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30, isolation: policy)
    }

    func testFlagsThatWidenAccessInEverySpelling() {
        let widening: [[String]] = [
            ["--ssh"], ["--publish-socket", "/a:/b"], ["--publish=8080:80"], ["-p", "8080:80"], ["-p8080:80"],
            ["--cap-add", "NET_ADMIN"], ["--cap-add=ALL"], ["--kernel", "/k"], ["-k", "/k"], ["--network", "default"],
            ["--virtualization"], ["--volume", "/a:/b"], ["-v", "/a:/b"], ["-v/a:/b"], ["-itv", "/a:/b"],
            ["--mount", "type=bind,source=/a,target=/b"], ["--mount=type=volume,source=x,target=/b"],
            ["--init-image", "other"], ["--kernel-arg=x=1"], ["--env-file", "/etc/env"], ["--masked-path", "NONE"],
            ["--read-only-path=NONE"],
        ]
        for flags in widening {
            XCTAssertFalse(StrictRefusal.wideningFlags(in: flags).isEmpty, "\(flags)")
        }
        let harmless = [
            "--shm-size", "2g", "--dns", "1.1.1.1", "--cap-drop", "ALL", "--read-only", "--tmpfs", "/tmp", "-e",
            "KEY=v", "-eKEY=v", "-uroot", "--env=A=--ssh", "--mount", "type=tmpfs,target=/x", "--masked-path", "/sys/x",
            "--read-only-path=/sys", "-i",
        ]
        XCTAssertEqual(StrictRefusal.wideningFlags(in: harmless), [])
        XCTAssertEqual(StrictRefusal.wideningFlags(in: ["--ssh", "-v", "a:b", "-v", "c:d"]), ["--ssh", "-v"])
    }

    func testAStrictContainerIsNotStartedWithWideningFlags() async throws {
        let shell = FakeShell()
        let runtime = AppleContainerRuntime(
            shell: shell, image: "img", flags: ["--ssh"], binPath: "/usr/local/bin/container")
        do {
            try await runtime.provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected a refusal")
        } catch let error as StrictRefusal {
            XCTAssertTrue(try XCTUnwrap(error.errorDescription).contains("--ssh"))
        }
        XCTAssertTrue(shell.calls.isEmpty)
        try await runtime.provision(id: "kinhin-1", route: route(.standard))
        XCTAssertTrue(shell.calls.contains { $0.contains("--ssh") }, "shared keeps the flags")
    }

    func testAStrictContainerIsNotStartedWithDockerInside() async throws {
        let shell = FakeShell()
        let runtime = AppleContainerRuntime(
            shell: shell, image: "img", docker: true, binPath: "/usr/local/bin/container")
        do {
            try await runtime.provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected a refusal")
        } catch is StrictRefusal {}
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testDockerIsRefusedOnAMacAndKeptOnLinux() async throws {
        let shell = FakeShell()
        shell.scriptedResponses = ScriptedResponse.guestFirewall
        var runtime = DockerRuntime(shell: shell, image: "img", binPath: "/usr/local/bin/docker")
        runtime.isMacOSHost = true
        do {
            try await runtime.provision(id: "kinhin-1", route: route(strict))
            XCTFail("expected a refusal")
        } catch is StrictRefusal {}
        XCTAssertTrue(shell.calls.isEmpty)
        try await runtime.provision(id: "kinhin-2", route: route(.standard))
        runtime.isMacOSHost = false
        try await runtime.provision(id: "kinhin-3", route: route(strict))
        XCTAssertEqual(shell.calls.filter { $0.contains("--detach") }.count, 2)
    }

    private func config() -> KinhinConfig {
        var config = makeTestConfig()
        config.isolation = nil
        config.container = .init(
            image: "kinhin-ci-linux",
            pools: [
                .init(name: "plain", image: "kinhin-ci-linux"),
                .init(name: "wide", image: "kinhin-ci-linux", flags: ["--ssh"]),
                .init(name: "dind", image: "kinhin-ci-linux", docker: true),
                .init(name: "off", image: "kinhin-ci-linux", docker: true, enabled: false),
            ])
        config.docker = .init(image: "kinhin-ci-linux")
        return config
    }

    func testRefusedEntriesAreNamed() {
        // Pools in the config's order, Docker last; a disabled pool is not named.
        XCTAssertEqual(
            config().strictRefusedEntries(isMacOSHost: true).map(\.key),
            ["container.pools.wide", "container.pools.dind", "docker"])
        XCTAssertFalse(config().strictRefusedEntries(isMacOSHost: false).map(\.key).contains("docker"))
        var shared = config()
        shared.isolation = .shared
        XCTAssertEqual(shared.strictRefusedEntries(isMacOSHost: true), [])
    }

    func testDoctorNamesEachRefusedEntryAndIsNotReady() throws {
        let section = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config(), softnetInstalled: true, usesTart: false, isMacOSHost: true))
        XCTAssertFalse(section.ok)
        for key in ["container.pools.wide:", "container.pools.dind:", "docker:"] {
            XCTAssertTrue(section.warnings.contains { $0.hasPrefix(key) }, "\(key) \(section.warnings)")
        }
        XCTAssertFalse(section.warnings.contains { $0.hasPrefix("container.pools.plain") })
    }

    /// An old Gitea/Forgejo server (`Forge.runnersLimitedToOneJob` false) is refused outright with no `strict`
    /// container, and otherwise only on the VMs and the host, as partial entries.
    func testAnOldServerIsRefusedOnTheVMsWhenAStrictContainerServesIt() throws {
        var config = config()
        config.isolation = .strict
        let account = try XCTUnwrap(config.accounts.first?.name)
        let partial = config.strictOneJobRefusedEntries([account], isMacOSHost: true)
        XCTAssertTrue(partial.allSatisfy(\.isPartial), "\(partial)")
        XCTAssertFalse(partial.contains { $0.key == "accounts.\(account)" })

        config.container = .init(image: "kinhin-ci-linux", pools: [.init(name: "dind", image: "x", docker: true)])
        XCTAssertFalse(config.hasStrictContainer(isMacOSHost: true))
        XCTAssertTrue(config.hasStrictContainer(isMacOSHost: false), "Docker on a Linux host hides it too")
        XCTAssertEqual(
            config.strictOneJobRefusedEntries([account], isMacOSHost: true),
            [.init(key: "accounts.\(account)", refusal: .oneJobServer())])
        XCTAssertEqual(config.strictOneJobRefusedEntries([], isMacOSHost: true), [])
        config.isolation = .shared
        XCTAssertEqual(config.strictOneJobRefusedEntries([account], isMacOSHost: true), [])
    }
}
