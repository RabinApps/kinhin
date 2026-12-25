import Foundation

/// The command `ssh` starts in the guest to read a script from stdin. A closed set: nothing else is ever put there.
public enum GuestShell: String, Sendable {
    case plain = "bash -s"
    /// A login shell of `admin` with that user's own `HOME`, as `kinhin toolchains add` runs through `tart exec`.
    case adminLogin = "sudo -H -u admin /bin/bash -ls"
}

public protocol SSHExecuting: Sendable {
    func exec(vm: String, user: String, ip: String, script: String, timeout: TimeInterval) async throws -> ShellResult
    /// Like `exec`, handing the script's stdout to `onOutput` as it is written (a long-running
    /// tail). The default runs `exec` and delivers all of stdout at once.
    func stream(
        vm: String, user: String, ip: String, script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult
    /// Like `exec`, only ever over a connection whose host key is pinned (by this process, or by the daemon on disk):
    /// without a pin it throws `TartError.hostKeyNotPinned` and connects to nothing. The default, for executors that
    /// pin nothing, always throws.
    func execPinned(
        vm: String, user: String, ip: String, script: String, shell: GuestShell, timeout: TimeInterval
    ) async throws -> ShellResult
    func allowKeys(_ key: String) async throws
    /// A cheap check that the guest's sshd accepts connections, so callers
    /// poll this instead of spawning `ssh` per attempt. Executors with no
    /// network transport (fakes) report true.
    func isSSHPortOpen(ip: String) async -> Bool
    /// Pins the guest's ssh-ed25519 host key (`ssh-ed25519 AAAA...`) for `vm`,
    /// learned over the guest-agent channel, so later `exec` calls verify it.
    /// Executors with no network transport (fakes) ignore it.
    func pinHostKey(vm: String, publicKey: String) async throws
    /// Whether `vm` has a pin already, from this process or from the daemon before a restart.
    func isHostKeyPinned(vm: String) async -> Bool
    /// From now on `exec` and `stream` refuse `vm` (`TartError.hostKeyNotPinned`) while it has no pin, instead of
    /// connecting unverified. Executors with no network transport (fakes) ignore it.
    func requireHostKeyPin(vm: String)
    /// Drops what `pinHostKey` stored for `vm` (VM teardown).
    func forgetHostKey(vm: String) async
    /// The host key of `vm` could not be learned; connections to it stay unverified.
    /// `softnet`: the VM booted behind Softnet.
    func noteHostKeyUnpinned(vm: String, reason: String, softnet: Bool) async
}

extension SSHExecuting {
    public func stream(
        vm: String, user: String, ip: String, script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult {
        let result = try await exec(vm: vm, user: user, ip: ip, script: script, timeout: timeout)
        if !result.stdout.isEmpty { onOutput(result.stdout) }
        return result
    }
    public func execPinned(
        vm: String, user: String, ip: String, script: String, shell: GuestShell, timeout: TimeInterval
    ) async throws -> ShellResult {
        throw TartError.hostKeyNotPinned(vm: vm)
    }
    public func isSSHPortOpen(ip: String) async -> Bool { true }
    public func pinHostKey(vm: String, publicKey: String) async throws {}
    public func isHostKeyPinned(vm: String) async -> Bool { false }
    public func requireHostKeyPin(vm: String) {}
    public func forgetHostKey(vm: String) async {}
    public func noteHostKeyUnpinned(vm: String, reason: String, softnet: Bool) async {}
}

/// Executes scripts inside runner VMs over SSH. Tart images ship with the
/// `admin` user; `kinhin image prepare` installs our key (see `GuestSSHKey`).
public struct SSHExecutor: SSHExecuting {
    public func isSSHPortOpen(ip: String) async -> Bool {
        await TCPProbe.isOpen(host: ip, port: 22)
    }

    let shell: ShellRunning
    let user: String
    private let pins: GuestHostKeyPins

    /// `knownHostsDirectory` holds the per-instance known-hosts files (default:
    /// a private temp directory made on first use); `fallbackMarker` is where
    /// an unverified connection is recorded for `kinhin doctor`.
    public init(shell: ShellRunning = Shell(), user: String = "admin") {
        self.init(shell: shell, user: user, knownHostsDirectory: nil, fallbackMarker: GuestHostKeyPinning.markerURL)
    }

    init(shell: ShellRunning, user: String, knownHostsDirectory: URL?, fallbackMarker: URL) {
        self.shell = shell
        self.user = user
        self.pins = GuestHostKeyPins(directory: knownHostsDirectory, marker: fallbackMarker)
    }

    public func pinHostKey(vm: String, publicKey: String) async throws {
        try pins.pin(vm: vm, publicKey: publicKey)
    }

    public func isHostKeyPinned(vm: String) async -> Bool { pins.pinnedOptions(vm: vm) != nil }

    public func requireHostKeyPin(vm: String) { pins.require(vm: vm) }

    public func forgetHostKey(vm: String) async { pins.forget(vm: vm) }

    public func noteHostKeyUnpinned(vm: String, reason: String, softnet: Bool) async {
        pins.noteUnpinned(vm: vm, reason: reason, softnet: softnet)
    }

    public func exec(vm: String, user: String, ip: String, script: String, timeout: TimeInterval) async throws
        -> ShellResult
    {
        let argv = try sshArgv(vm: vm, user: user, ip: ip, hostKeyOptions: pins.connectionOptions(vm: vm))
        // The script (it carries registration tokens) goes over stdin, not the
        // command line, so it never shows up in the host's process list.
        return try await shell.run(argv, input: Data(script.utf8), cwd: nil, timeout: timeout)
    }

    public func stream(
        vm: String, user: String, ip: String, script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws -> ShellResult {
        let argv = try sshArgv(vm: vm, user: user, ip: ip, hostKeyOptions: pins.connectionOptions(vm: vm))
        return try await shell.run(argv, input: Data(script.utf8), cwd: nil, timeout: timeout, onStdout: onOutput)
    }

    public func execPinned(
        vm: String, user: String, ip: String, script: String, shell guestShell: GuestShell, timeout: TimeInterval
    ) async throws -> ShellResult {
        guard let pinned = pins.pinnedOptions(vm: vm) else { throw TartError.hostKeyNotPinned(vm: vm) }
        // An install can print nothing for minutes: keep the connection in use, and notice a guest that is gone.
        let options = pinned + ["-o", "ServerAliveInterval=30", "-o", "ServerAliveCountMax=10"]
        let argv = try sshArgv(vm: vm, user: user, ip: ip, hostKeyOptions: options, guestShell: guestShell)
        return try await shell.run(argv, input: Data(script.utf8), cwd: nil, timeout: timeout)
    }

    private func sshArgv(
        vm: String, user: String, ip: String, hostKeyOptions: [String], guestShell: GuestShell = .plain
    ) throws -> [String] {
        // The user is spliced into "user@ip"; a leading dash or odd character would
        // let a config value become an ssh option.
        guard Self.isSafeUser(user) else {
            throw TartError.commandFailed(what: "ssh to \(vm)", stderr: "refusing unsafe ssh user '\(user)'")
        }
        // The guest may be hostile: nothing from the user's ssh_config (agent or port forwarding, a shared control
        // socket) applies to a connection into it.
        var argv =
            [Self.sshPath, "-F", "/dev/null"] + hostKeyOptions + [
                "-o", "ForwardAgent=no",
                "-o", "ForwardX11=no",
                "-o", "ClearAllForwardings=yes",
                "-o", "ControlMaster=no",
                "-o", "ControlPath=none",
                "-o", "BatchMode=yes",
                "-o", "LogLevel=ERROR",
                "-o", "ConnectTimeout=10",
            ]
        // kinhin's own guest key (~/.tart/ssh): `image prepare` trusts it in the VM via `tart exec`.
        if let tartKey = Self.tartHostKey() {
            argv += ["-i", tartKey]
        }
        argv += ["\(user)@\(ip)", guestShell.rawValue]
        return argv
    }

    public func allowKeys(_ key: String) async throws {
        // No-op: the host key kinhin already trusts in the VM is the one that
        // matters; an additional allowlist entry is not required.
    }

    /// Absolute, so a file named `ssh` in the working directory is never run.
    static let sshPath = "/usr/bin/ssh"

    static func isSafeUser(_ user: String) -> Bool {
        user.range(of: #"^[A-Za-z_][A-Za-z0-9._-]{0,63}\z"#, options: .regularExpression) != nil
    }

    static func tartHostKey() -> String? {
        let base = NSHomeDirectory() + "/.tart/ssh"
        for name in ["id_ed25519", "id_rsa"] {
            let candidate = "\(base)/\(name)"
            if FileManager.default.fileExists(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }
}
