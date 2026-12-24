import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class LinuxImageBakerTests: XCTestCase {
    private func options() -> LinuxImageOptions {
        LinuxImageOptions(
            image: "missing-base", target: "out", storedTokens: [.github])
    }

    func testFailsImmediatelyWithTheCLIsReasonWhenTheScratchContainerWontStart() async {
        let shell = FakeShell()
        shell.failOn = "run"
        shell.defaultResult = ShellResult(exitCode: 0, stdout: "", stderr: "")
        let started = Date()
        do {
            _ = try await DockerImagePreparer(shell: shell).prepare(
                options(), versions: .init(github: "1", gitea: "1"))
            XCTFail("expected the bake to fail")
        } catch let error as ImageError {
            guard case .containerProvisioningFailed(let why) = error else { return XCTFail("wrong error: \(error)") }
            XCTAssertTrue(why.contains("could not start a container from 'missing-base'"), why)
        } catch {
            XCTFail("wrong error: \(error)")
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 5, "must not poll exec for the full readiness timeout")
        XCTAssertFalse(shell.calls.contains { $0.contains("exec") }, "never got as far as exec")
    }

    // MARK: - Time limits (#321)

    /// A full Docker bake (toolchains and a provision script) on a recording shell: the limit of each step by name.
    private func dockerStepLimits(stepTimeout: TimeInterval?) async throws -> [String: TimeInterval] {
        let script = FileManager.default.temporaryDirectory.appendingPathComponent("bake-\(UUID().uuidString).sh")
        try "echo hi".write(to: script, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: script) }
        let shell = FakeShell()
        let opts = LinuxImageOptions(
            image: "ubuntu:24.04", target: "out", toolchains: .init(specs: ["go@1.23.4"]), storedTokens: [.github],
            provisionScriptPath: script.path, stepTimeout: stepTimeout)
        _ = try await DockerImagePreparer(shell: shell).prepare(opts, versions: .init(github: "1", gitea: "1"))

        var limits: [String: TimeInterval] = [:]
        for (argv, timeout) in zip(shell.calls, shell.timeouts) {
            switch argv.dropFirst().first {
            case "run": limits["start"] = timeout
            case "commit": limits["commit"] = timeout
            case "exec" where argv.contains("-s"): limits["provision"] = timeout
            case "exec" where argv.contains("-lc"):
                limits[argv.last?.contains("/opt/actions-runner") == true ? "agents" : "toolchains"] = timeout
            default: break
            }
        }
        return limits
    }

    func testDockerBakeStepsGetTheLongLimitNotTheShellDefault() async throws {
        let limits = try await dockerStepLimits(stepTimeout: nil)
        XCTAssertEqual(
            limits, ["start": 1800, "agents": 1800, "toolchains": 1800, "provision": 1800, "commit": 1800])
    }

    func testStepTimeoutReplacesTheLimitOfEveryDockerStep() async throws {
        let limits = try await dockerStepLimits(stepTimeout: 5400)
        XCTAssertEqual(
            limits, ["start": 5400, "agents": 5400, "toolchains": 5400, "provision": 5400, "commit": 5400])
    }

    func testStepTimeoutAppliesToTheAppleContainerBuild() async throws {
        for (stepTimeout, expected) in [(nil, 3600.0), (5400, 10_800)] as [(TimeInterval?, TimeInterval)] {
            let shell = FakeShell()
            let opts = LinuxImageOptions(
                image: "ubuntu:24.04", target: "out", toolchains: .init(specs: ["go@1.23.4"]),
                storedTokens: [.github], stepTimeout: stepTimeout)
            _ = try await ContainerImagePreparer(shell: shell).prepare(opts, versions: .init(github: "1", gitea: "1"))
            let build = try XCTUnwrap(shell.calls.firstIndex { $0.dropFirst().first == "build" })
            XCTAssertEqual(shell.timeouts[build], expected, "one build: the install and toolchain limits together")
        }
    }

    func testStepStoppedAtItsLimitSaysSoAndRemovesTheScratchContainer() async throws {
        for step in ["run", "-lc", "commit"] {
            let shell = FakeShell()
            shell.scriptedResponses = [
                ScriptedResponse(whenContains: "command -v apt-get", ShellResult(exitCode: 0, stdout: "", stderr: "")),
                ScriptedResponse(
                    whenContainsAll: ["docker", step],
                    ShellResult(exitCode: 124, stdout: "", stderr: "context canceled", timedOut: true)),
            ]
            var opts = options()
            opts.stepTimeout = 2700
            do {
                _ = try await DockerImagePreparer(shell: shell).prepare(opts, versions: .init(github: "1", gitea: "1"))
                XCTFail("expected the bake to fail at \(step)")
            } catch let error as ImageError {
                guard case .containerProvisioningFailed(let why) = error else {
                    return XCTFail("wrong error: \(error)")
                }
                XCTAssertTrue(why.contains("timed out after 45m"), why)
                XCTAssertTrue(why.contains("image_bake_timeout"), why)
            }
            XCTAssertEqual(shell.calls.last?.dropFirst().first, "rm", "\(step): the scratch container is removed")
        }
    }

    func testAScriptsOwnExit124IsNotReportedAsTheBakeLimit() {
        let own = ShellResult(exitCode: 124, stdout: "", stderr: "curl gave up")
        XCTAssertEqual(own.bakeFailure(limit: 1800), "curl gave up")
    }

    func testCancelDuringTheStartRemovesTheScratchContainer() async throws {
        let shell = CancelledStartShell()
        do {
            _ = try await DockerImagePreparer(shell: shell).prepare(
                options(), versions: .init(github: "1", gitea: "1"))
            XCTFail("expected the cancellation")
        } catch is CancellationError {}
        XCTAssertEqual(shell.inner.calls.last?.dropFirst().first, "rm")
    }

    func testBaseImageIsTheConfiguredOneOnlyWhenItExistsLocally() {
        XCTAssertEqual(
            LinuxImageOptions.baseImage(configured: "kinhin-ci-linux", localImages: ["kinhin-ci-linux:latest"]),
            "kinhin-ci-linux")
        XCTAssertEqual(
            LinuxImageOptions.baseImage(configured: "kinhin-ci-linux", localImages: ["kinhin-ci-linux"]),
            "kinhin-ci-linux")
        XCTAssertEqual(
            LinuxImageOptions.baseImage(
                configured: "kinhin-ci-linux", localImages: ["ubuntu:24.04", "kinhin-ci-linux-2"]),
            "ubuntu:24.04", "a first bake has no local image to start from")
        XCTAssertEqual(
            LinuxImageOptions.baseImage(configured: "x", localImages: [], fallback: "debian:12"), "debian:12")
    }

    func testBakeInstallsCommonAndBitbucketStepToolsBeforeAnyAgent() async throws {
        // The baked default image must include CI tools plus the zsh and rsync
        // Bitbucket needs for Linux steps; install them before any agent.
        let shell = BuildContextCapturingShell()
        let opts = LinuxImageOptions(
            image: "ubuntu:24.04", target: "out", storedTokens: [.github])
        _ = try await ContainerImagePreparer(shell: shell).prepare(opts, versions: .init(github: "1", gitea: "1"))

        let script = try XCTUnwrap(shell.builds.first?.scripts["install.sh"])
        XCTAssertTrue(script.hasPrefix("set -euo pipefail"), "the common block runs with errexit")
        XCTAssertTrue(script.contains("command -v git"), "git must be checked for")
        XCTAssertTrue(script.contains("command -v jq"), "jq must be checked for")
        XCTAssertTrue(script.contains("command -v sudo"), "runner_user_sudo needs sudo in the image")
        XCTAssertTrue(script.contains("command -v unzip"), "unzip must be checked for")
        XCTAssertTrue(script.contains("command -v zsh"), "Bitbucket Linux steps need zsh in the baked image")
        XCTAssertTrue(script.contains("command -v rsync"), "Bitbucket Linux steps need rsync in the baked image")
        XCTAssertTrue(script.contains("need=\"$need zsh\""), "install zsh when the base image lacks it")
        XCTAssertTrue(script.contains("need=\"$need rsync\""), "install rsync when the base image lacks it")
        XCTAssertTrue(script.contains("need=\"$need libatomic1\""), "libatomic1 has no command to check")
        let common = try XCTUnwrap(script.range(of: "command -v git"), "no git prerequisite")
        let agent = try XCTUnwrap(script.range(of: "mkdir -p /opt/actions-runner"), "no GitHub agent install")
        XCTAssertLessThan(common.upperBound, agent.lowerBound, "git installs before the agent does")

        let syntax = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(syntax.succeeded, "composed bake script: \(syntax.stderr)")
    }

    // MARK: - Docker (container.docker)

    private func bakeScript(docker: Bool) async throws -> String {
        let shell = BuildContextCapturingShell()
        let opts = LinuxImageOptions(image: "ubuntu:24.04", target: "out", storedTokens: [.github], docker: docker)
        _ = try await ContainerImagePreparer(shell: shell).prepare(opts, versions: .init(github: "1", gitea: "1"))
        return try XCTUnwrap(shell.builds.first?.scripts["install.sh"])
    }

    func testBakeInstallsDockerOnlyWhenAsked() async throws {
        let plain = try await bakeScript(docker: false)
        XCTAssertFalse(plain.contains("docker.io"), "no Docker unless container.docker is on")

        let script = try await bakeScript(docker: true)
        XCTAssertTrue(script.contains(RunnerBootstrap.linuxDockerInstallScript()), script)
        let common = try XCTUnwrap(script.range(of: "command -v jq"), "no CI prerequisites")
        let docker = try XCTUnwrap(script.range(of: "docker_packages=\"docker.io\""), "no Docker install")
        let agent = try XCTUnwrap(script.range(of: "mkdir -p /opt/actions-runner"), "no GitHub agent install")
        XCTAssertLessThan(common.upperBound, docker.lowerBound, "Docker installs after the CI prerequisites")
        XCTAssertLessThan(docker.upperBound, agent.lowerBound, "Docker installs before the agents")

        let syntax = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(syntax.succeeded, "composed bake script: \(syntax.stderr)")
    }

    func testDockerInstallAddsTheOptionalPluginsAndHoldsBackServices() {
        let script = RunnerBootstrap.linuxDockerInstallScript()
        XCTAssertTrue(script.hasPrefix("# Docker"), script)
        XCTAssertTrue(script.contains("if ! command -v dockerd >/dev/null 2>&1; then"), "skipped when present")
        XCTAssertTrue(script.contains("docker_packages=\"$docker_packages iptables\""))
        XCTAssertTrue(script.contains("for optional in docker-buildx docker-compose-v2; do"))
        XCTAssertTrue(script.contains("apt-cache show \"$optional\""), "plugins only where the distribution has them")
        XCTAssertTrue(script.contains("apt-get install -y --no-install-recommends $docker_packages"))
        XCTAssertTrue(script.contains("printf '#!/bin/sh\\nexit 101\\n' > /usr/sbin/policy-rc.d"))
    }

    func testDockerInstallDoesNothingWhenTheBaseHasDockerd() async throws {
        // A fake dockerd on PATH and an apt-get that records any call: with dockerd present, apt is never run.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("docker-bake-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let calls = dir.appendingPathComponent("apt-calls")
        for (tool, body) in [("dockerd", "echo 'Docker version 99'"), ("apt-get", "echo \"$@\" >> '\(calls.path)'")] {
            let url = dir.appendingPathComponent(tool)
            try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        let script =
            "PATH='\(dir.path)':/usr/bin:/bin\nset -euo pipefail\n" + RunnerBootstrap.linuxDockerInstallScript()
        let result = try await Shell().run(["/bin/bash", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(result.succeeded, result.stderr)
        XCTAssertTrue(result.stdout.contains("Docker version 99"), result.stdout)
        XCTAssertFalse(FileManager.default.fileExists(atPath: calls.path), "apt-get must not run")
    }
}

/// `docker run` ends as it does when the caller is cancelled; everything else succeeds.
private struct CancelledStartShell: ShellRunning {
    let inner = FakeShell()

    func run(_ argv: [String], cwd: URL?, timeout: TimeInterval) async throws -> ShellResult {
        let result = try await inner.run(argv, cwd: cwd, timeout: timeout)
        if argv.dropFirst().first == "run" { throw CancellationError() }
        return result
    }
}
