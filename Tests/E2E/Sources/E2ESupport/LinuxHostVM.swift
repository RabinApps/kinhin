import Foundation

/// A Linux Tart VM that stands in for a Linux host: kinhin runs inside it, with Docker, bubblewrap and fuse2fs, and the
/// suite on this Mac drives it over SSH.
///
/// Each lane clones the base VM that `scripts/e2e-linux-host-setup.sh provision` made (`KINHIN_E2E_LINUX_HOST_VM`,
/// default name `linux-host-e2e`), boots the clone and deletes it at the end, so nothing a step did outlives the lane.
/// The clone is named `ke2e-lh-<id>`, which `scripts/e2e-sweep.sh` removes after a killed run. The base VM's name has
/// neither the suite's prefix nor a fleet's (`kinhin-`), so neither the sweep nor a real fleet ever touches it.
///
/// SSH uses a key of its own (`KINHIN_E2E_LINUX_HOST_KEY`), never the user's SSH settings or agent. Scripts travel as
/// the remote command; a secret travels only on stdin.
public final class LinuxHostVM: @unchecked Sendable {
    /// The local Tart VM the setup script provisioned. Setting it turns the lane on.
    public static var baseImage: String? { E2E.flag("KINHIN_E2E_LINUX_HOST_VM") }
    /// The VM's login user, whom kinhin runs as (the cirruslabs Ubuntu images' `admin`).
    public static var user: String { E2E.flag("KINHIN_E2E_LINUX_HOST_USER") ?? "admin" }
    /// The private key the setup script installed for `user`.
    public static var keyPath: String {
        E2E.flag("KINHIN_E2E_LINUX_HOST_KEY")
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/kinhin-e2e/linux-host/id_ed25519").path
    }
    /// A debug Linux build of kinhin for the VM's architecture (`scripts/e2e-linux-host-setup.sh build`). Debug, because
    /// only a debug build reads tokens from the environment and honours `KINHIN_TRIAL_*` switches.
    public static var binary: String {
        E2E.flag("KINHIN_E2E_LINUX_HOST_BIN")
            ?? E2E.repoRoot.appendingPathComponent(".build/linux-host-e2e/kinhin").path
    }

    /// Tart is here and the lane is switched on. A missing key, binary or base VM then fails the lane loudly instead of
    /// skipping it.
    public static var isAvailable: Bool { E2E.tartAvailable && baseImage != nil }

    public static var unavailableReason: String {
        "set KINHIN_E2E_LINUX_HOST_VM to the VM scripts/e2e-linux-host-setup.sh provisioned (default linux-host-e2e)"
    }

    public let name: String
    public private(set) var address = ""
    /// `/home/<user>` in the VM.
    public let home: String
    private var process: Process?

    public init(id: String) async throws {
        guard let base = Self.baseImage, E2E.tartAvailable else { throw E2EError.unavailable(Self.unavailableReason) }
        guard FileManager.default.fileExists(atPath: Self.keyPath) else {
            throw E2EError.unavailable("no SSH key at \(Self.keyPath): run scripts/e2e-linux-host-setup.sh provision")
        }
        guard FileManager.default.isExecutableFile(atPath: Self.binary) else {
            throw E2EError.unavailable("no Linux kinhin at \(Self.binary): run scripts/e2e-linux-host-setup.sh build")
        }
        // A missing base would be pulled from a registry, or not found at all: neither is this lane's VM.
        let local = try await Shell.run("tart", ["list", "--source", "local", "--quiet"], timeout: 30).trimmedStdout
        guard local.split(separator: "\n").contains(Substring(base)) else {
            throw E2EError.unavailable("\(base) is not a local Tart VM: run scripts/e2e-linux-host-setup.sh provision")
        }
        name = "\(E2E.namePrefix)-lh-\(id)"
        home = "/home/\(Self.user)"
        let cloned = try await Shell.run("tart", ["clone", base, name], timeout: 600)
        guard cloned.ok else { throw E2EError.failed("tart clone \(base) failed: \(cloned.output)") }
        do {
            try await boot()
        } catch {
            await stop()
            throw error
        }
    }

    private func boot() async throws {
        let run = Process()
        run.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        run.arguments = ["tart", "run", "--no-graphics", name]
        run.environment = Shell.baseEnvironment()
        run.standardOutput = FileHandle.nullDevice
        run.standardError = FileHandle.nullDevice
        try run.run()
        process = run
        address = try await eventually("\(name) to get an address", timeout: 300, interval: 3) {
            let ip = try await Shell.run("tart", ["ip", self.name], timeout: 30)
            return ip.ok && !ip.trimmedStdout.isEmpty ? ip.trimmedStdout : nil
        }
        try await eventually("SSH into \(name)", timeout: 300, interval: 3) {
            try await self.run("true", timeout: 20).ok ? true : nil
        }
    }

    /// Options that keep the user's SSH configuration, agent and known hosts out of it. Every clone has the base's host
    /// keys, so a throwaway known-hosts file is enough.
    static func sshOptions(key: String) -> [String] {
        [
            "-F", "/dev/null", "-i", key, "-o", "IdentitiesOnly=yes", "-o", "IdentityAgent=none", "-o",
            "BatchMode=yes", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null", "-o",
            "LogLevel=ERROR", "-o", "ConnectTimeout=10", "-o", "ServerAliveInterval=15",
        ]
    }

    /// Runs `script` with bash as the VM's user. `stdin` is the only way a secret may travel: the script itself is
    /// visible in `ps` on both sides.
    @discardableResult
    public func run(_ script: String, stdin: String? = nil, timeout: TimeInterval = 120) async throws -> ProcessResult {
        try await Shell.run(
            "/usr/bin/ssh",
            Self.sshOptions(key: Self.keyPath) + ["\(Self.user)@\(address)", "--", "bash -c " + Self.quote(script)],
            stdin: stdin, timeout: timeout)
    }

    /// Copies a file from this Mac into the VM.
    public func copy(_ local: String, to remote: String) async throws {
        let copied = try await Shell.run(
            "/usr/bin/scp", Self.sshOptions(key: Self.keyPath) + ["-q", local, "\(Self.user)@\(address):\(remote)"],
            timeout: 300)
        guard copied.ok else { throw E2EError.failed("copying \(local) into \(name) failed: \(copied.output)") }
    }

    /// The VM's own address on the Tart network, its Docker bridge's address and its default gateway (this Mac).
    public func addresses() async throws -> (vm: String, docker: String?, gateway: String?) {
        let docker = try await run("ip -4 -o addr show docker0 | awk '{split($4, a, \"/\"); print a[1]}'").trimmedStdout
        let gateway = try await run("ip route | awk '/^default/ {print $3; exit}'").trimmedStdout
        return (address, docker.isEmpty ? nil : docker, gateway.isEmpty ? nil : gateway)
    }

    /// Every TCP port something listens on in the VM, whatever its address.
    public func listeningPorts() async throws -> [Int] {
        let listed = try await run("ss -Hltn | awk '{print $4}'").trimmedStdout
        let ports = listed.split(separator: "\n").compactMap { Int($0.split(separator: ":").last ?? "") }
        return Array(Set(ports)).sorted()
    }

    /// Whether the VM itself can open `host:port`: the positive control for what a step must not reach.
    public func canConnect(_ host: String, _ port: Int) async -> Bool {
        let probe = "timeout 3 bash -c " + Self.quote("exec 3<>/dev/tcp/\(host)/\(port)")
        return (try? await run(probe, timeout: 30).ok) ?? false
    }

    /// Bytes free on the file system that holds `path` in the VM.
    public func freeBytes(at path: String) async throws -> Int64? {
        Int64(try await run("df -B1 --output=avail \(Self.quote(path)) | tail -1").trimmedStdout)
    }

    /// Containers (running or not) whose name starts with `prefix`.
    public func containers(prefix: String) async -> [String] {
        let listed = (try? await run("docker ps -a --format '{{.Names}}'", timeout: 60))?.trimmedStdout ?? ""
        return listed.split(separator: "\n").map(String.init).filter { $0.hasPrefix(prefix) }
    }

    /// Docker networks whose name starts with `prefix`.
    public func networks(prefix: String) async -> [String] {
        let listed = (try? await run("docker network ls --format '{{.Name}}'", timeout: 60))?.trimmedStdout ?? ""
        return listed.split(separator: "\n").map(String.init).filter { $0.hasPrefix(prefix) }
    }

    /// FUSE mounts below `path` (the instances' disks).
    public func fuseMounts(below path: String) async -> [String] {
        let listed = (try? await run("findmnt -rn -o TARGET,FSTYPE", timeout: 30))?.trimmedStdout ?? ""
        return listed.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: " ")
            guard fields.count == 2, fields[1].hasPrefix("fuse"), fields[0].hasPrefix(path) else { return nil }
            return String(fields[0])
        }
    }

    /// Stops and deletes the clone. Idempotent.
    public func stop() async {
        _ = try? await Shell.run("tart", ["stop", name, "--timeout", "30"], timeout: 90)
        if let process, process.isRunning { process.terminate() }
        _ = try? await Shell.run("tart", ["delete", name], timeout: 120)
        process = nil
    }

    /// `'…'` for a POSIX shell, with every `'` written as `'\''`.
    public static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
