import Foundation
import Synchronization

/// Per-instance SSH host-key pinning for Tart guests.
///
/// Every runner VM is a clone of one image, so by default they all present the
/// same sshd host key, and on a shared virtual network a hostile VM could answer
/// on another VM's address and receive the registration script (runner tokens).
/// kinhin therefore regenerates the guest's host keys through the guest agent
/// (`tart exec`, a host-to-VM channel no other VM can reach), reads the new
/// public key back over the same channel, and has `SSHExecutor` verify it
/// strictly. When the guest agent cannot do this, connections fall back to the
/// old unverified behaviour, with a logged warning for every such instance and a
/// marker `kinhin doctor` reports.
enum GuestHostKeyPinning {
    /// Runs in the guest through `tart exec`: new host keys, sshd restarted on
    /// Linux (macOS starts a fresh sshd per connection), new ed25519 key printed.
    static let rotateScript = """
        set -e
        sudo rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub
        sudo ssh-keygen -A >/dev/null 2>&1
        sudo systemctl restart ssh >/dev/null 2>&1 || sudo systemctl restart sshd >/dev/null 2>&1 || true
        cat /etc/ssh/ssh_host_ed25519_key.pub
        """

    /// How long to keep asking a booting guest agent before connecting unverified.
    /// `tart ip` can answer long before the agent does: at 30 s, ordinary slow
    /// boots fell back (#258).
    static let defaultWindow: TimeInterval = 90

    /// The `ssh-ed25519 <base64>` part of the guest's output, or nil when no
    /// well-formed key line is there. The trailing comment is dropped.
    static func parseHostKey(_ output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline).reversed() {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count >= 2, fields[0] == "ssh-ed25519" else { continue }
            let key = String(fields[1])
            if key.range(of: #"^[A-Za-z0-9+/]+={0,2}\z"#, options: .regularExpression) != nil {
                return "ssh-ed25519 \(key)"
            }
        }
        return nil
    }

    /// Where an unverified connection is recorded so `kinhin doctor` (a separate
    /// process from the daemon) can warn about it.
    static var markerURL: URL { Paths.stateDirectory.appendingPathComponent("ssh-hostkey-unpinned") }

    /// The reason recorded by the last unverified connection, or nil when the
    /// last pin attempt succeeded (or none was ever recorded).
    static func recordedFallback(marker: URL = markerURL) -> String? {
        // A missing marker is not an error: nothing was ever unverified.
        guard let text = try? String(contentsOf: marker, encoding: .utf8) else { return nil }
        let reason = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return reason.isEmpty ? nil : reason
    }

    /// Rotates the guest's host key and pins it in `ssh`. Retries while the
    /// guest agent comes up (it starts after the VM has an IP). On failure or
    /// when `tart` cannot do it, throws if the pin is `required` (`isolation: strict`: nothing is sent to a VM that
    /// cannot be told from another), else tells `ssh` the VM stays unverified. `softnet` says whether the VM booted
    /// behind Softnet; it only shapes that warning.
    ///
    /// A VM that is pinned already keeps its pin when the agent does not answer. A daemon that restarts while a shared
    /// guest is registering finds the agent stopped (`RunnerBootstrap.stopGuestAgentScript`), and ssh still refuses the
    /// VM unless it shows that very key.
    static func pin(
        vm: String, tart: TartControlling, ssh: SSHExecuting, softnet: Bool, window: TimeInterval,
        interval: Duration, required: Bool = false
    ) async throws {
        func unpinned(_ reason: String) async throws {
            guard !required else {
                throw TartError.commandFailed(
                    what: "pin host key of \(vm)",
                    stderr: "\(reason); isolation: strict never connects without host key verification. "
                        + "Re-run `kinhin image prepare` to refresh the image's guest agent")
            }
            await ssh.noteHostKeyUnpinned(vm: vm, reason: reason, softnet: softnet)
        }
        let deadline = Date().addingTimeInterval(window)
        var reason = "the guest agent did not answer"
        while true {
            do {
                guard let key = try await tart.rotateGuestHostKey(vm: vm) else {
                    try await unpinned("this tart controller cannot reach the guest agent")
                    return
                }
                try await ssh.pinHostKey(vm: vm, publicKey: key)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                reason = error.localizedDescription
            }
            if await ssh.isHostKeyPinned(vm: vm) {
                Log.info(vm, "could not renew the guest's SSH host key (\(reason)); keeping the pinned one")
                return
            }
            if Date() >= deadline { break }
            try await Task.sleep(for: interval)
        }
        try await unpinned(reason)
    }

    /// The log line for an unverified connection. Advice to turn on Softnet
    /// only makes sense for a VM that booted without it.
    static func unpinnedWarning(reason: String, softnet: Bool) -> String {
        let risk =
            softnet
            ? "This VM runs behind Softnet, which keeps other runner VMs off its network, but its identity "
                + "is not verified (docs/security.md)"
            : "A hostile VM on a shared network could impersonate this one: set tart_softnet: true (docs/security.md)"
        return "could not pin the guest's SSH host key (\(reason)); connecting without host key verification. \(risk)"
    }
}

/// The known-hosts files `SSHExecutor` writes, one per instance, in a private
/// directory below kinhin's state, removed entry by entry at teardown. A pin
/// another process wrote (the daemon, before a restart or for the CLI) counts too.
final class GuestHostKeyPins: Sendable {
    private struct State {
        var files: [String: URL] = [:]
        var directory: URL?
        /// VMs whose stored pin was refused and logged: usage sampling asks again every few seconds.
        var refused: Set<String> = []
        /// VMs that are never connected to without a pin. Kept after `forget`: a log stream that reconnects while its
        /// VM is being torn down must not fall back to an unverified connection. Ids are not used twice.
        var required: Set<String> = []
    }
    private let state = Mutex(State())
    private let marker: URL

    init(directory: URL?, marker: URL) {
        self.marker = marker
        state.withLock { $0.directory = directory }
    }

    /// ssh options for `vm`: strict checking against its pinned key when there
    /// is one, otherwise the previous unverified behaviour.
    func hostKeyOptions(vm: String) -> [String] {
        pinnedOptions(vm: vm) ?? ["-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null"]
    }

    /// `hostKeyOptions`, except that a VM whose pin is required and missing throws instead of going unverified.
    func connectionOptions(vm: String) throws -> [String] {
        if let pinned = pinnedOptions(vm: vm) { return pinned }
        guard !state.withLock({ $0.required.contains(vm) }) else { throw TartError.hostKeyNotPinned(vm: vm) }
        return hostKeyOptions(vm: vm)
    }

    func require(vm: String) { state.withLock { _ = $0.required.insert(vm) } }

    /// ssh options that check `vm` strictly against its pinned key; nil when it has no usable pin.
    func pinnedOptions(vm: String) -> [String]? {
        guard let file = state.withLock({ $0.files[vm] }) ?? pinOnDisk(vm: vm) else { return nil }
        return [
            "-o", "StrictHostKeyChecking=yes",
            "-o", "HostKeyAlias=\(vm)",
            "-o", "UserKnownHostsFile=\(Self.optionValue(file.path))",
            "-o", "GlobalKnownHostsFile=/dev/null",
            "-o", "HostKeyAlgorithms=ssh-ed25519",
            "-o", "UpdateHostKeys=no",
        ]
    }

    // MARK: - Pins on disk

    /// Longer than any line `pin` writes.
    private static let maxPinBytes = 4096

    static func isSafeInstanceID(_ vm: String) -> Bool {
        vm.range(of: #"^[A-Za-z0-9._-]+\z"#, options: .regularExpression) != nil
    }

    /// Where `vm`'s pin is or would be; nil for an id that must not become a file name. Creates nothing.
    private func pinLocation(vm: String) -> URL? {
        guard Self.isSafeInstanceID(vm) else { return nil }
        let directory = state.withLock { $0.directory } ?? Self.defaultDirectory
        return directory.appendingPathComponent("\(vm).known_hosts")
    }

    /// The pin another process left for `vm`. Looked up every time: that process may replace or remove it.
    private func pinOnDisk(vm: String) -> URL? {
        guard let file = pinLocation(vm: vm) else { return nil }
        do {
            return try Self.holdsPin(file, vm: vm) ? file : nil
        } catch {
            if state.withLock({ $0.refused.insert(vm).inserted }) {
                Log.warn(vm, "ignoring the stored SSH host key pin: \(error.localizedDescription)")
            }
            return nil
        }
    }

    /// Whether `file` is there. Throws when it is, but is not exactly what `pin` writes: this user's own private
    /// regular file (a symlink is not followed) with one line naming `vm` and an ed25519 key.
    private static func holdsPin(_ file: URL, vm: String) throws -> Bool {
        // O_NONBLOCK: opening a planted FIFO must not wait for a writer.
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else {
            if errno == ENOENT { return false }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }  // read-only descriptor: nothing can act on a failed close
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        guard (info.st_mode & S_IFMT) == S_IFREG, info.st_uid == geteuid(), info.st_mode & 0o077 == 0 else {
            throw StateFile.Unreadable(reason: "not a private file of this user")
        }
        try Paths.requireTrustedOwner(of: file.deletingLastPathComponent())
        let data = try handle.read(upToCount: maxPinBytes + 1) ?? Data()
        let text = String(decoding: data, as: UTF8.self)
        guard data.count <= maxPinBytes, text.hasPrefix("\(vm) "),
            let key = GuestHostKeyPinning.parseHostKey(String(text.dropFirst(vm.count + 1))), text == "\(vm) \(key)\n"
        else { throw StateFile.Unreadable(reason: "not a known-hosts line kinhin wrote") }
        return true
    }

    /// ssh splits this option's value on spaces, and the support directory has one.
    private static func optionValue(_ path: String) -> String {
        path.contains(" ") ? "\"\(path)\"" : path
    }

    func pin(vm: String, publicKey: String) throws {
        guard let key = GuestHostKeyPinning.parseHostKey(publicKey) else {
            throw TartError.commandFailed(what: "pin host key of \(vm)", stderr: "not an ssh-ed25519 public key")
        }
        guard Self.isSafeInstanceID(vm) else {
            throw TartError.commandFailed(what: "pin host key of \(vm)", stderr: "unsafe instance id")
        }
        let directory = try knownHostsDirectory()
        let file = directory.appendingPathComponent("\(vm).known_hosts")
        // Created 0600 from the first byte, like every other private file.
        try Paths.writePrivateFile(Data("\(vm) \(key)\n".utf8), to: file)
        state.withLock { $0.files[vm] = file }
        // A later success means the latest connection is verified again.
        bestEffort("ssh", "clearing the unpinned-host-key marker") {
            if FileManager.default.fileExists(atPath: marker.path) { try FileManager.default.removeItem(at: marker) }
        }
    }

    func forget(vm: String) {
        let pinned = state.withLock { state in
            state.refused.remove(vm)
            return state.files.removeValue(forKey: vm)
        }
        guard let file = pinned ?? pinLocation(vm: vm) else { return }
        // `lstat`: a planted symlink is removed itself, never what it points at.
        var entry = stat()
        guard lstat(file.path, &entry) == 0 else { return }
        bestEffort(vm, "removing the pinned host key") { try FileManager.default.removeItem(at: file) }
    }

    func noteUnpinned(vm: String, reason: String, softnet: Bool) {
        // Every unverified instance is logged: how often this happens is what tells a
        // slow guest agent from a broken image.
        Log.warn(vm, GuestHostKeyPinning.unpinnedWarning(reason: reason, softnet: softnet))
        bestEffort("ssh", "recording the unpinned-host-key marker") {
            try Paths.createPrivateDirectory(marker.deletingLastPathComponent())
            try Paths.writePrivateFile(Data("\(vm): \(reason)\n".utf8), to: marker)
        }
    }

    private static var defaultDirectory: URL {
        Paths.stateDirectory.appendingPathComponent("known-hosts", isDirectory: true)
    }

    private func knownHostsDirectory() throws -> URL {
        try state.withLock { state -> URL in
            // Not the temporary directory: sandboxed tasks of some profiles can write it.
            let made = state.directory ?? Self.defaultDirectory
            try Paths.createPrivateDirectory(made)
            state.directory = made
            return made
        }
    }
}
