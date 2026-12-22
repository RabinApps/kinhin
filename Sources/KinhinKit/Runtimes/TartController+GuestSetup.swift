import Foundation

/// Guest preparation: SSH key, hardening and host key, plus Linux VM creation and installer boot.
extension TartController {
    public func installGuestSSHKey(vm: String, user: String) async throws {
        guard SSHExecutor.isSafeUser(user) else {
            throw TartError.commandFailed(what: "exec \(vm)", stderr: "refusing unsafe ssh user '\(user)'")
        }
        let key = try await GuestSSHKey.publicKey(in: guestKeyDirectory, shell: shell)
        let script = GuestSSHKey.installScript(publicKey: key, user: user)
        let res = try await exec(["exec", vm, "bash", "-c", script], timeout: 60)
        guard res.succeeded else { throw TartError.commandFailed(what: "exec \(vm)", stderr: res.failureExcerpt) }
    }

    public func hardenGuestSSH(vm: String) async throws {
        let res = try await exec(["exec", vm, "bash", "-c", RunnerBootstrap.sshHardeningScript()], timeout: 120)
        guard res.succeeded else { throw TartError.commandFailed(what: "exec \(vm)", stderr: res.failureExcerpt) }
    }

    public func rotateGuestHostKey(vm: String) async throws -> String? {
        let res = try await exec(["exec", vm, "bash", "-c", GuestHostKeyPinning.rotateScript], timeout: 120)
        guard res.succeeded else { throw TartError.commandFailed(what: "exec \(vm)", stderr: res.failureExcerpt) }
        guard let key = GuestHostKeyPinning.parseHostKey(res.stdout) else {
            throw TartError.commandFailed(what: "exec \(vm)", stderr: "the guest returned no ssh-ed25519 host key")
        }
        return key
    }

    public func createLinux(name: String) async throws {
        // A configured TART_HOME on a volume that is away: stop before tart writes anywhere else.
        try StoragePreflight.live.requireReady(.tartHome)
        defer { listCache?.invalidate() }
        let res = try await exec(["create", "--linux", name])
        guard res.succeeded else {
            throw TartError.commandFailed(what: "create --linux \(name)", stderr: res.stderr)
        }
    }

    /// The `tart run` argument list of `runWithDisk`.
    static func installArguments(
        name: String, isoPath: String, hostDevices: [String] = TartHostDevices.refusals
    ) -> [String] {
        ["run", "--no-graphics"] + hostDevices + ["--disk", isoPath, name]
    }

    public func runWithDisk(name: String, isoPath: String) async throws {
        // A configured TART_HOME on a volume that is away: stop before tart writes anywhere else.
        try StoragePreflight.live.requireReady(.tartHome)
        let hostDevices = try await hostDeviceRefusals(required: false)
        defer { listCache?.invalidate() }
        // `tart run` blocks while the VM runs; launch it detached like `run`.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = Self.installArguments(name: name, isoPath: isoPath, hostDevices: hostDevices)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.runWithClearSignalMask()
        } catch {
            throw TartError.commandFailed(what: "run --disk \(name)", stderr: error.localizedDescription)
        }
    }
}
