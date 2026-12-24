import Foundation

// MARK: - Production image update

extension ToolchainAdd {
    /// A Tart image is cloned, booted, given the tools and swapped in. A container image gets one build layer on top
    /// of itself.
    public static func hostImageUpdate(config: KinhinConfig, shell: ShellRunning = Shell()) -> ImageUpdate {
        { target, requested in
            switch target.kind {
            case .defaultImage, .image:
                try await updateTartImage(target, adding: requested, config: config)
            case .containerSection, .containerPools:
                try await layerImage(
                    target, adding: requested, binary: AppleContainerRuntime.resolvedBinaryPath,
                    platform: config.container?.platform(forImage: target.imageName),
                    timeout: config.imageBakeTimeout ?? installTimeout, shell: shell)
            case .docker:
                try await layerImage(
                    target, adding: requested, binary: DockerRuntime.resolvedBinaryPath,
                    platform: config.docker?.platform,
                    timeout: config.imageBakeTimeout ?? installTimeout, shell: shell)
            }
        }
    }

    private static func updateTartImage(
        _ target: Target, adding requested: KinhinConfig.ToolchainsConfig, config: KinhinConfig
    ) async throws {
        let tart = try TartController(configuredPath: config.tartPath)
        let local = try await tart.list()
        guard local.contains(where: { $0.name == target.imageName }) else {
            throw ToolchainAddError.usage("\(target.imageName) is not built yet")
        }
        // Apple allows two running macOS VMs: a third would only time out waiting for an address.
        if target.platform == .macOS, local.filter({ $0.status.lowercased() == "running" }).count >= 2 {
            throw ToolchainAddError.usage(
                "two VMs are running, the most macOS allows; run the same command again when one is free")
        }
        var options = ImagePreparer.Options(config: config)
        options.target = target.imageName
        options.toolchains = requested
        try await ImagePreparer(tart: tart, ssh: SSHExecutor()).addToolchains(options)
    }

    static func layerImage(
        _ target: Target, adding requested: KinhinConfig.ToolchainsConfig, binary: String, platform: LinuxPlatform?,
        timeout: TimeInterval = installTimeout, shell: ShellRunning
    ) async throws {
        // `build` would try to pull a missing `FROM` image from a registry.
        let found = try await shell.run([binary, "image", "inspect", target.imageName], cwd: nil, timeout: 60)
        guard found.succeeded else { throw ToolchainAddError.usage("\(target.imageName) is not built yet") }
        let context = FileManager.default.temporaryDirectory
            .appendingPathComponent("kinhin-toolchain-add-\(UUID().uuidString)").resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: context, withIntermediateDirectories: true)
        defer { bestEffort("images", "removing build context") { try FileManager.default.removeItem(at: context) } }
        let script = LinuxImageBaker.managedToolchainsScript(requested, tag: "image")
        // The marker keeps a cached step from standing in for a download of "latest".
        try (script + "\n# \(UUID().uuidString)\n").write(
            to: context.appendingPathComponent("add.sh"), atomically: true, encoding: .utf8)
        try """
        FROM \(target.imageName)
        COPY add.sh /tmp/kinhin-add.sh
        RUN ["/bin/bash", "-l", "/tmp/kinhin-add.sh"]

        """.write(to: context.appendingPathComponent("Dockerfile"), atomically: true, encoding: .utf8)
        let flags = platform.map { AppleContainerRuntime.platformRunFlags($0) } ?? []
        let build = try await shell.run(
            [binary, "build", "--tag", target.imageName] + flags + [context.path], cwd: nil, timeout: timeout)
        guard build.succeeded else {
            throw ImageError.containerProvisioningFailed(build.bakeFailure(limit: timeout))
        }
    }
}

// MARK: - Production exec

extension ToolchainAdd {
    /// Longest one instance's install may take.
    static let installTimeout: TimeInterval = 1800

    /// Tart VMs are reached through the guest agent (`tart exec`), or, when several runners share the guest and the
    /// agent is stopped, over SSH verified against the key the daemon pinned (never rotated here: the daemon uses it).
    /// Containers are reached through their runtime's `exec`, as root.
    public static func hostExec(
        tartPath: String?, shell: ShellRunning = Shell(), ssh: SSHExecuting? = nil
    ) -> GuestExec {
        let ssh = ssh ?? SSHExecutor(shell: shell)
        return { record, script in
            let argv: [String]
            switch record.runtimeID ?? .tart {
            case .tart where record.sharesGuest:
                return try await sharedGuestExec(record, script, ssh: ssh)
            case .tart:
                let tart = try TartController(configuredPath: tartPath)
                argv = [tart.binary, "exec", "-i", record.id, "sudo", "-H", "-u", "admin", "/bin/bash", "-ls"]
            case .appleContainer:
                argv = [AppleContainerRuntime.resolvedBinaryPath, "exec", "-i", record.id, "/bin/bash", "-ls"]
            case .docker:
                argv = [DockerRuntime.resolvedBinaryPath, "exec", "-i", record.id, "/bin/bash", "-ls"]
            case .host:
                throw ToolchainAddError.usage("host runners use the Mac's own tools")
            }
            return try await shell.run(argv, input: Data(script.utf8), cwd: nil, timeout: installTimeout)
        }
    }

    /// What `ssh` exits with when the connection, not the script, failed.
    private static let sshFailureCode: Int32 = 255

    private static func sharedGuestExec(
        _ record: VMRecord, _ script: String, ssh: SSHExecuting
    ) async throws -> ShellResult {
        guard let ip = record.ip, !ip.isEmpty else {
            throw ToolchainAddError.unreachable("its IP address is not known")
        }
        let result: ShellResult
        do {
            result = try await ssh.execPinned(
                vm: record.id, user: "admin", ip: ip, script: script, shell: .adminLogin, timeout: installTimeout)
        } catch is CancellationError {
            throw CancellationError()
        } catch TartError.hostKeyNotPinned {
            throw ToolchainAddError.unreachable("its SSH host key was never verified, so kinhin does not connect")
        } catch {
            throw ToolchainAddError.unreachable("SSH failed (\(error.localizedDescription))")
        }
        guard result.exitCode != sshFailureCode else {
            throw ToolchainAddError.unreachable("SSH failed (\(result.failureExcerpt))")
        }
        return result
    }
}
