import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class HostAgentInstallerTests: XCTestCase {
    private var dir: URL!
    private let versions = RunnerVersionResolver.Versions(github: "2.999.0", gitea: "9.9.9")

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-host-agent-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)  // scratch dir; a leftover is harmless
    }

    private func installer(
        _ shell: FakeShell, arm64: Bool = true, gitlab: Bool = false, buildkite: Bool = false, azure: Bool = false,
        bitbucket: Bool = false, os: HostOS = .macOS
    ) -> HostAgentInstaller {
        let versions = self.versions
        var forges: Set<ForgeID> = []
        if gitlab { forges.insert(.gitlab) }
        if buildkite { forges.insert(.buildkite) }
        if azure { forges.insert(.azuredevops) }
        if bitbucket { forges.insert(.bitbucket) }
        return HostAgentInstaller(
            shell: shell, agentDir: dir, arm64: arm64, os: os, latestVersions: { versions }, including: forges)
    }

    private func plant(github: Bool = false, gitea: Bool = false) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if github {
            FileManager.default.createFile(atPath: dir.appendingPathComponent("config.sh").path, contents: Data())
        }
        if gitea {
            let path = dir.appendingPathComponent("gitea-runner").path
            FileManager.default.createFile(atPath: path, contents: Data(), attributes: [.posixPermissions: 0o755])
        }
    }

    func testScriptDownloadsBothAgentsVerifiedForThisArchitecture() {
        let arm = installer(FakeShell(), arm64: true).installScript(versions)
        XCTAssertTrue(arm.contains("actions-runner-osx-arm64-2.999.0.tar.gz"))
        XCTAssertTrue(arm.contains("gitea-runner-9.9.9-darwin-arm64.xz"))
        XCTAssertTrue(arm.contains("refusing to install"), "downloads are digest-verified")
        let intel = installer(FakeShell(), arm64: false).installScript(versions)
        XCTAssertTrue(intel.contains("actions-runner-osx-x64-2.999.0.tar.gz"))
        XCTAssertTrue(intel.contains("gitea-runner-9.9.9-darwin-amd64.xz"))
    }

    func testALinuxHostGetsTheBitbucketRunnerWithALinuxJDKAndNothingElse() throws {
        XCTAssertEqual(installer(FakeShell(), os: .linux).installScript(versions), "set -euo pipefail")
        try plant()
        XCTAssertTrue(installer(FakeShell(), os: .linux).isInstalled, "no Mac agent is needed on Linux")
        let arm = installer(FakeShell(), gitlab: true, bitbucket: true, os: .linux).installScript(versions)
        XCTAssertTrue(arm.contains("OpenJDK25U-jdk_aarch64_linux_hotspot"), arm)
        XCTAssertTrue(arm.contains(#"-x "\#(dir.path)/bitbucket-runner/jdk/bin/java""#), arm)
        XCTAssertTrue(arm.contains(".sha256.txt"), "the Linux JDK is verified against Temurin's digest too")
        for mac in ["actions-runner-osx", "darwin", "_mac_", "Contents/Home/bin/java", "gitlab-runner"] {
            XCTAssertFalse(arm.contains(mac), mac)
        }
        let intel = installer(FakeShell(), arm64: false, bitbucket: true, os: .linux).installScript(versions)
        XCTAssertTrue(intel.contains("OpenJDK25U-jdk_x64_linux_hotspot"), intel)
        XCTAssertFalse(installer(FakeShell(), bitbucket: true, os: .linux).isInstalled)
    }

    func testAStrictRunnerLooksForTheJDKOfItsHost() throws {
        let program = LiveOutsideRunners.program(in: dir)
        let linux = LiveOutsideRunners(agentDirectory: dir, host: .linux)
        XCTAssertEqual(
            linux.missingAgent(), "the Bitbucket runner is not installed on this host: kinhin setup repair host-agent")
        try FileManager.default.createDirectory(
            at: program.appendingPathComponent("jdk/bin"), withIntermediateDirectories: true)
        for file in ["runner.sh", "jdk/bin/java"] {
            FileManager.default.createFile(
                atPath: program.appendingPathComponent(file).path, contents: Data(),
                attributes: [.posixPermissions: 0o755])
        }
        XCTAssertNil(linux.missingAgent())
        let mac = try XCTUnwrap(LiveOutsideRunners(agentDirectory: dir, host: .macOS).missingAgent())
        XCTAssertTrue(mac.hasPrefix("the Bitbucket runner's JDK is missing"), mac)
    }

    func testGitLabAgentOnlyWhenAGitLabAccountIsConfigured() throws {
        XCTAssertFalse(installer(FakeShell()).installScript(versions).contains("gitlab-runner"))
        let script = installer(FakeShell(), gitlab: true).installScript(versions)
        XCTAssertTrue(script.contains("/v\(versions.gitlab)/binaries/gitlab-runner-darwin-arm64"), script)

        try plant(github: true, gitea: true)
        XCTAssertTrue(installer(FakeShell()).isInstalled, "no GitLab account: the GitLab agent is not required")
        XCTAssertFalse(installer(FakeShell(), gitlab: true).isInstalled)
        let path = dir.appendingPathComponent("gitlab-runner").path
        FileManager.default.createFile(atPath: path, contents: Data(), attributes: [.posixPermissions: 0o755])
        XCTAssertTrue(installer(FakeShell(), gitlab: true).isInstalled)
    }

    func testBuildkiteAgentOnlyWhenABuildkiteAccountIsConfigured() throws {
        XCTAssertFalse(installer(FakeShell()).installScript(versions).contains("buildkite-agent"))
        let script = installer(FakeShell(), buildkite: true).installScript(versions)
        XCTAssertTrue(
            script.contains("/v\(versions.buildkite)/buildkite-agent-darwin-arm64-\(versions.buildkite).tar.gz"), script
        )
        XCTAssertTrue(script.contains("buildkite-agent-\(versions.buildkite).SHA256SUMS"), "digest-verified")

        try plant(github: true, gitea: true)
        XCTAssertTrue(installer(FakeShell()).isInstalled, "no Buildkite account: the agent is not required")
        XCTAssertFalse(installer(FakeShell(), buildkite: true).isInstalled)
        let path = dir.appendingPathComponent("buildkite-agent").path
        FileManager.default.createFile(atPath: path, contents: Data(), attributes: [.posixPermissions: 0o755])
        XCTAssertTrue(installer(FakeShell(), buildkite: true).isInstalled)
    }

    func testAzureAgentOnlyWhenAnAzureDevOpsAccountIsConfigured() throws {
        XCTAssertFalse(installer(FakeShell()).installScript(versions).contains("vsts-agent"))
        let script = installer(FakeShell(), azure: true).installScript(versions)
        XCTAssertTrue(
            script.contains("/agent/\(versions.azure)/vsts-agent-osx-arm64-\(versions.azure).tar.gz"), script)
        XCTAssertTrue(script.contains("mkdir -p azure-agent"), "the agent is the template runners clone")

        try plant(github: true, gitea: true)
        XCTAssertTrue(installer(FakeShell()).isInstalled, "no Azure DevOps account: the agent is not required")
        XCTAssertFalse(installer(FakeShell(), azure: true).isInstalled)
        let template = dir.appendingPathComponent("azure-agent")
        try FileManager.default.createDirectory(at: template, withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: template.appendingPathComponent("config.sh").path, contents: Data(),
            attributes: [.posixPermissions: 0o755])
        XCTAssertTrue(installer(FakeShell(), azure: true).isInstalled)
    }

    func testSummaryNamesTheAgentsInUse() {
        XCTAssertEqual(
            installer(FakeShell()).installedSummary(versions),
            "actions-runner \(versions.github) and gitea-runner \(versions.gitea)")
        XCTAssertEqual(
            installer(FakeShell(), gitlab: true, buildkite: true).installedSummary(versions),
            "actions-runner \(versions.github), gitea-runner \(versions.gitea), gitlab-runner \(versions.gitlab)"
                + " and buildkite-agent \(versions.buildkite)")
    }

    func testScriptSkipsAgentsAlreadyInstalled() throws {
        try plant(github: true)
        let script = installer(FakeShell()).installScript(versions)
        XCTAssertFalse(script.contains("actions-runner-osx"))
        XCTAssertTrue(script.contains("gitea-runner-9.9.9"))
    }

    func testInstallRunsInAgentDirAndReportsVersions() async throws {
        let shell = FakeShell()
        try plant(github: true, gitea: true)  // the fake shell can't unpack; pretend it did
        let result = try await installer(shell).install()
        XCTAssertEqual(result, versions)
        XCTAssertEqual(shell.calls.count, 1)
        XCTAssertEqual(shell.calls[0][0], "/bin/bash")
    }

    func testInstallFailsWhenDownloadFails() async {
        let shell = FakeShell()
        shell.failAll = "error: SHA-256 mismatch"
        do {
            _ = try await installer(shell).install()
            XCTFail("expected failure")
        } catch let error as ImageError {
            XCTAssertTrue(error.localizedDescription.contains("SHA-256"))
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testInstallFailsWhenAnAgentIsMissingAfterUnpack() async throws {
        try plant(github: true)
        do {
            _ = try await installer(FakeShell()).install()
            XCTFail("expected failure")
        } catch let error as ImageError {
            XCTAssertTrue(error.localizedDescription.contains("gitea-runner"))
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testIsInstalledNeedsBothAgents() throws {
        let sut = installer(FakeShell())
        XCTAssertFalse(sut.isInstalled)
        try plant(github: true)
        XCTAssertFalse(sut.isInstalled, "the GitHub agent alone is not enough")
        try plant(github: true, gitea: true)
        XCTAssertTrue(sut.isInstalled)
    }
}
