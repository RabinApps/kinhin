import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class RuntimeInstallerTests: XCTestCase {
    func testEveryToolHasAtLeastOneOptionWithACommandLine() {
        for tool in InstallableTool.allCases {
            let options = RuntimeInstaller.options(for: tool, host: .macOS())
            XCTAssertFalse(options.isEmpty, "\(tool)")
            for option in options {
                XCTAssertFalse(option.commandLine.isEmpty)
                XCTAssertNotNil(option.manualURL, "each option has a manual fallback")
            }
        }
        XCTAssertEqual(
            RuntimeInstaller.options(
                for: .docker,
                host: .macOS()
            ).map(\.id), ["docker-desktop", "docker-orbstack", "docker-colima"])
    }

    func testCommandLineShowsTheExactCommands() {
        let container = RuntimeInstaller.options(for: .appleContainer, host: .macOS())[0]
        XCTAssertEqual(
            container.commandLine, "brew install container && container system start --enable-kernel-install")
        XCTAssertTrue(
            RuntimeInstaller.options(
                for: .tart,
                host: .macOS())[0].commandLine.contains("brew install openai/tools/tart"))
    }

    func testTartOptionInstallsSoftnetAndShowsTheRootStep() {
        // isolation: strict is the default and boots every VM behind Softnet,
        // so installing tart must install Softnet too — otherwise a newcomer's
        // macOS VMs never start.
        let tart = RuntimeInstaller.options(for: .tart, host: .macOS())[0]
        XCTAssertTrue(tart.commands.contains(["brew", "install", "openai/tools/softnet"]))
        XCTAssertTrue(tart.commandLine.contains("brew install openai/tools/softnet"))
        // The privileged root step can't be silent, so it is shown, not run.
        XCTAssertTrue(tart.detail.contains("chmod u+s"))
        XCTAssertFalse(tart.commandLine.contains("sudo"), "sudo never runs as part of the install")
    }

    func testInstallSoftnetRunsBrewWithAnAbsolutePath() async throws {
        let shell = FakeShell()
        try await RuntimeInstaller.installSoftnet(shell: shell, brew: "/opt/homebrew/bin/brew")
        XCTAssertEqual(shell.calls, [["/opt/homebrew/bin/brew", "install", "openai/tools/softnet"]])
    }

    func testInstallSoftnetWithoutBrewFails() async {
        let shell = FakeShell()
        do {
            try await RuntimeInstaller.installSoftnet(shell: shell, brew: nil)
            XCTFail()
        } catch { XCTAssertEqual(error as? RuntimeInstallerError, .brewMissing) }
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testInstallSoftnetReportsAFailedCommand() async {
        let shell = FakeShell()
        shell.failOn = "install"
        do {
            try await RuntimeInstaller.installSoftnet(shell: shell, brew: "/b/brew")
            XCTFail()
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("brew install openai/tools/softnet failed"))
        }
    }

    func testErrorSummaryKeepsTheRealErrorNotTheBrewNoise() {
        let noise = """
            ==> Auto-updating Homebrew...
            Adjust how often this is run with `$HOMEBREW_AUTO_UPDATE_SECS`
            ==> Auto-updated Homebrew!
            Updated 5 taps (heroku/brew, openai/tools).
            ==> New Formulae
            sofka: Kubernetes TUI
            Error: Cask 'container' is unavailable: No Cask with this name exists.
            """
        let summary = summarize(noise)
        XCTAssertEqual(summary, "Error: Cask 'container' is unavailable: No Cask with this name exists.")
        // No explicit error line: fall back to the last few lines, not the first.
        XCTAssertTrue(summarize("a\nb\nc\nd\ne\nf").hasSuffix("f"))
        XCTAssertFalse(summarize("a\nb\nc\nd\ne\nf").hasPrefix("a"))
    }

    func testInstallCommandsUseRealHomebrewNames() {
        // Verified against Homebrew: Apple container is a formula (not a
        // cask); Docker Desktop's cask is docker-desktop.
        XCTAssertEqual(
            RuntimeInstaller.options(
                for: .appleContainer,
                host: .macOS())[0].commands, [["brew", "install", "container"]])
        XCTAssertEqual(
            RuntimeInstaller.options(
                for: .docker,
                host: .macOS())[0].commands, [["brew", "install", "--cask", "docker-desktop"]])
    }

    func testInstallResolvesBrewToAnAbsolutePathAndRunsInOrder() async throws {
        let shell = FakeShell()
        let option = InstallOption(
            id: "x", title: "x", detail: "", commands: [["brew", "install", "foo"]],
            postInstall: [["/bin/echo", "done"]])
        try await RuntimeInstaller.install(
            option, tool: .docker, shell: shell, brew: "/opt/homebrew/bin/brew", isInstalled: { _ in true })
        XCTAssertEqual(
            shell.calls, [["/opt/homebrew/bin/brew", "install", "foo"], ["/bin/echo", "done"]],
            "the process runner needs an absolute path, never a bare 'brew'")
    }

    func testMissingBrewFailsBeforeRunningAnything() async {
        let shell = FakeShell()
        let option = InstallOption(id: "x", title: "x", detail: "", commands: [["brew", "install", "foo"]])
        do {
            try await RuntimeInstaller.install(
                option, tool: .docker, shell: shell, brew: nil, isInstalled: { _ in true });
            XCTFail()
        } catch { XCTAssertEqual(error as? RuntimeInstallerError, .brewMissing) }
        XCTAssertTrue(shell.calls.isEmpty)
    }

    func testFailureStopsAndReportsTheCommand() async {
        let shell = FakeShell()
        shell.failOn = "install"
        let option = InstallOption(
            id: "x", title: "x", detail: "", commands: [["brew", "install", "foo"]],
            postInstall: [["/bin/echo", "never"]])
        do {
            try await RuntimeInstaller.install(
                option, tool: .docker, shell: shell, brew: "/b/brew", isInstalled: { _ in true });
            XCTFail()
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("brew install foo failed"))
            XCTAssertTrue(error.localizedDescription.contains("boom"))
        }
        XCTAssertEqual(shell.calls.count, 1, "post-install steps are skipped after a failure")
    }

    func testSuccessfulCommandsButToolStillMissingIsReported() async {
        let option = InstallOption(id: "x", title: "x", detail: "", commands: [["/bin/echo"]], needsBrew: false)
        do {
            try await RuntimeInstaller.install(
                option, tool: .docker, shell: FakeShell(), brew: nil, isInstalled: { _ in false });
            XCTFail()
        } catch { XCTAssertEqual(error as? RuntimeInstallerError, .notInstalledAfterwards(.docker)) }
    }

    func testUnsupportedHostFailsBeforeRunningAnything() async throws {
        let shell = FakeShell()
        let option = try XCTUnwrap(RuntimeInstaller.options(for: .appleContainer, host: .macOS()).first)
        let intel = HostFacts(
            arm64: false, memoryGB: 16,
            osVersion: OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0))
        do {
            try await RuntimeInstaller.install(
                option, tool: .appleContainer, shell: shell, brew: "/b/brew", host: intel, isInstalled: { _ in true })
            XCTFail()
        } catch {
            guard case .unsupportedHost = error as? RuntimeInstallerError else { return XCTFail("\(error)") }
        }
        XCTAssertTrue(shell.calls.isEmpty, "brew never runs for something that can't run here")
    }

    func testDockerOnLinuxIsNeverInstalledWithoutATerminal() async throws {
        let options = RuntimeInstaller.options(for: .docker, host: .linux)
        XCTAssertEqual(options.map(\.id), ["docker-engine"])
        let engine = try XCTUnwrap(options.first)
        XCTAssertFalse(engine.needsBrew)
        XCTAssertTrue(engine.needsSudo)
        let shell = FakeShell()
        do {
            try await RuntimeInstaller.install(
                engine, tool: .docker, shell: shell, brew: "/b/brew", host: .linux, isInstalled: { _ in true })
            XCTFail("expected a refusal")
        } catch {
            XCTAssertEqual(error as? RuntimeInstallerError, .needsTerminal(.docker))
            XCTAssertTrue(error.localizedDescription.contains("kinhin setup repair docker"))
        }
        XCTAssertEqual(shell.calls, [])
    }

    func testNoMacOptionNeedsSudo() {
        for tool in InstallableTool.allCases {
            XCTAssertFalse(RuntimeInstaller.options(for: tool, host: .macOS()).contains(where: \.needsSudo), "\(tool)")
        }
    }

    func testMethodNamesAreTheIDSuffix() {
        XCTAssertEqual(
            RuntimeInstaller.options(
                for: .docker,
                host: .macOS()
            ).map(\.method), ["desktop", "orbstack", "colima"])
        XCTAssertEqual(RuntimeInstaller.options(for: .appleContainer, host: .macOS()).map(\.method), ["brew"])
    }

    func testUnknownMethodListsTheValidOnes() {
        let host = HostFacts(
            arm64: true, memoryGB: 16,
            osVersion: OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0))
        XCTAssertThrowsError(try RuntimeInstaller.option(for: .docker, method: "podman", on: host)) {
            XCTAssertEqual(
                $0 as? RuntimeInstallerError,
                .unknownMethod(method: "podman", tool: .docker, valid: ["desktop", "orbstack", "colima"]))
        }
    }
}
