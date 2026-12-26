import Foundation

public struct TartVM: Sendable, Equatable {
    public let name: String
    public let source: String
    public let status: String  // "running" | "suspended" | "stopped" | ...
    public let cpu: Int?
    let memoryMB: Int?
    /// The VM's virtual disk size (`Disk` in `tart list`).
    public let diskGB: Int?
    /// What the VM occupies on the host's disk, in whole GB (`SizeOnDisk`, else `Size`, in `tart list`); nil when tart omits it.
    public let sizeGB: Int?

    public init(
        name: String, source: String, status: String, cpu: Int? = nil, memoryMB: Int? = nil, diskGB: Int? = nil,
        sizeGB: Int? = nil
    ) {
        self.name = name
        self.source = source
        self.status = status
        self.cpu = cpu
        self.memoryMB = memoryMB
        self.diskGB = diskGB
        self.sizeGB = sizeGB
    }
}

public enum TartError: LocalizedError {
    case missingBinary(path: String)
    case commandFailed(what: String, stderr: String)
    case ipNotFound(vm: String)
    /// A VM must boot with `--net-softnet` (`isolation: strict`, or a Relay run with the local network off) and `softnet` isn't installed.
    case softnetMissing
    /// The VM's SSH host key was never verified, and this connection is only made to a verified one.
    case hostKeyNotPinned(vm: String)
    /// An instance whose runner stays on this Mac (`OutsideRunner`) cannot start, or was asked what only a guest can do.
    case outsideRunnerUnavailable(vm: String, reason: String)
    /// An Apple-container outside runner cannot start because the host CLI is missing.
    case outsideRunnerContainerCLIMissing(vm: String, path: String)

    public var errorDescription: String? {
        switch self {
        case .missingBinary(let path):
            return
                "tart not found at '\(path)'. Install it with: \(TartHealthProbe.installCommand)"
        case .commandFailed(let what, let stderr):
            return "tart \(what) failed: \(LogRedactor.head(stderr, limit: 400))"
        case .ipNotFound(let vm):
            return "could not resolve IP address for VM '\(vm)'"
        case .softnetMissing:
            return
                "softnet isn't installed, and this VM must not reach the local network (isolation: strict, or a Kinhin Relay job). Run `kinhin setup repair softnet`. For a Relay job you can instead allow the local network in the relay's settings."
        case .hostKeyNotPinned(let vm):
            return "no pinned SSH host key for VM '\(vm)'; not connecting to a VM that cannot be verified"
        case .outsideRunnerUnavailable(let vm, let reason):
            return "\(vm) keeps its runner outside the VM: \(reason)"
        case .outsideRunnerContainerCLIMissing(let vm, let path):
            return "\(vm) keeps its runner outside the container: \(LiveOutsideRunners.missingContainerCLI(path: path))"
        }
    }
}

public protocol TartControlling: Sendable {
    /// Whether this controller boots every VM behind Softnet (`tart_softnet: true`). The default is false.
    var bootsWithSoftnet: Bool { get }
    func list() async throws -> [TartVM]
    func clone(source: String, to name: String) async throws
    /// Configure a cloned VM before its first boot. Tart's memory value is MB.
    /// The default is a no-op for stand-ins that do not model VM resources.
    func set(name: String, cpu: Int, memoryMB: Int) async throws
    /// Grows the VM's virtual disk to `diskGB` (`tart set --disk-size`). Tart cannot shrink a disk, so callers
    /// grow only. The default is a no-op for stand-ins that do not model disks.
    func grow(name: String, diskGB: Int) async throws
    /// Boots the VM, optionally sharing host directories into the guest
    /// (`--dir name:hostpath` specs; macOS guests auto-mount under "/Volumes/My Shared Files").
    func run(name: String, mounts: [String]) async throws
    /// `run`, with what this VM's network must keep it away from whatever the controller's own setting. Throws when
    /// Softnet is required but not installed: a strict VM never boots on the shared network. The default only
    /// forwards, for stand-ins that have no network to isolate.
    func run(name: String, mounts: [String], network: TartNetwork) async throws
    /// Convenience for callers that never mount host directories.
    func run(name: String) async throws
    func ip(of name: String, timeout: TimeInterval) async throws -> String
    func stop(name: String) async throws
    /// `stop` for a guest that must not get the time to shut down. The default only forwards, for stand-ins.
    func forceStop(name: String) async throws
    func delete(name: String) async throws
    func pull(image: String) async throws
    /// Prunes Tart's OCI and IPSW caches (`tart prune --entries caches`): least recently used entries beyond
    /// `spaceBudgetGB`, and entries unused for `olderThanDays`. Local VMs are never touched. The default is a no-op.
    func pruneCaches(spaceBudgetGB: Int?, olderThanDays: Int?) async throws
    /// Trusts kinhin's guest SSH key for `user` in the booted VM, through the
    /// guest agent (`tart exec`), so the first SSH call can authenticate. The
    /// default does nothing (fakes, stand-ins).
    func installGuestSSHKey(vm: String, user: String) async throws
    /// Turns off SSH password / keyboard-interactive login in the booted VM
    /// through the guest agent (`tart exec`), so the curated images' default
    /// password is never usable over the network. The default does nothing.
    func hardenGuestSSH(vm: String) async throws
    /// Replaces the booted VM's sshd host keys with freshly generated ones
    /// through the guest agent and returns the new ed25519 public key
    /// (`ssh-ed25519 AAAA...`). Every runner VM is a clone of one image, so
    /// without this they all share one host key; the agent channel is host-VM
    /// only, so the returned key cannot be spoofed on the network. nil means
    /// this controller cannot do it (fakes, stand-ins).
    func rotateGuestHostKey(vm: String) async throws -> String?
    /// Creates an empty Linux VM (`tart create --linux name`) with no OS —
    /// the starting point of the "Linux VM from scratch" flow.
    func createLinux(name: String) async throws
    /// Boots the VM with `isoPath` attached as a second disk
    /// (`tart run --disk <iso>`), for one-time OS installs.
    func runWithDisk(name: String, isoPath: String) async throws
    /// Host-side resource use of each named VM's `tart run` process: resident
    /// memory and cumulative CPU time. Names with no live process are absent.
    /// The default reports nothing (fakes, stand-ins).
    func processSamples(of names: [String]) async throws -> [String: ProcessSample]
    /// Memory the guest itself is using (MB), read over the guest agent. The
    /// host process maps the whole guest RAM, so its RSS cannot show this.
    /// Nil when the guest cannot answer. The default reports nothing.
    func guestMemoryUsedMB(of name: String) async -> Int?
}

public extension TartControlling {
    var bootsWithSoftnet: Bool { false }

    func set(name: String, cpu: Int, memoryMB: Int) async throws {}

    func grow(name: String, diskGB: Int) async throws {}

    func forceStop(name: String) async throws { try await stop(name: name) }

    /// Stand-ins and fakes keep their caches; only the real controller prunes them.
    func pruneCaches(spaceBudgetGB: Int?, olderThanDays: Int?) async throws {}

    func run(name: String) async throws {
        try await run(name: name, mounts: [])
    }

    func run(name: String, mounts: [String], network: TartNetwork) async throws {
        try await run(name: name, mounts: mounts)
    }

    func installGuestSSHKey(vm: String, user: String) async throws {}
    func hardenGuestSSH(vm: String) async throws {}
    func rotateGuestHostKey(vm: String) async throws -> String? { nil }
    func processSamples(of names: [String]) async throws -> [String: ProcessSample] { [:] }
    func guestMemoryUsedMB(of name: String) async -> Int? { nil }
}

/// Real implementation that shells out to the tart binary.
public struct TartController: TartControlling {
    let binary: String
    let shell: ShellRunning
    /// Boot VMs with `--net-softnet` (isolated from each other and the LAN).
    let softnet: Bool
    public var bootsWithSoftnet: Bool { softnet }
    /// Where the guest SSH key lives; overridden by tests.
    var guestKeyDirectory = GuestSSHKey.defaultDirectory
    /// Shares `tart list` answers between callers (see `TartListCache`): one per tart binary for the
    /// real shell, none for injected shells, so tests see every call unless they set one.
    var listCache: TartListCache?
    /// How long a start is watched for a refused network. A VM needs longer than this to boot.
    var networkWindow: Duration = .seconds(3)

    /// - Parameters:
    ///   - configuredPath: The tart binary to run — almost always the
    ///   config's `tart_path:`, so the controller and every health probe
    ///   answer for the same binary the fleet runs. Explicit `nil` only
    ///   when no config was read (PATH is then the honest answer). Never
    ///   defaulted: a bare init would silently search PATH.
    ///   - shell: How to launch tart (tests inject fakes).
    ///   - softnet: Boot VMs with `--net-softnet`.
    public init(configuredPath: String?, shell: ShellRunning = Shell(), softnet: Bool = false) throws {
        guard let found = Paths.findExecutable(named: "tart", override: configuredPath) else {
            throw TartError.missingBinary(path: configuredPath ?? "PATH")
        }
        self.binary = found
        self.shell = shell
        self.softnet = softnet
        self.listCache = shell is Shell ? TartListCache.shared(forBinary: found) : nil
    }

    /// A bare controller cannot be constructed — see the designated init.
    @available(
        *, unavailable, message: "pass configuredPath: the config's tart_path (nil only when no config was read)"
    )
    public init(shell: ShellRunning = Shell(), softnet: Bool = false) throws {
        try self.init(configuredPath: nil, shell: shell, softnet: softnet)
    }

    /// The `tart run` argument list; separate from `run` so it can be tested
    /// without launching a VM.
    static func runArguments(
        name: String, mounts: [String], softnet: Bool, sealedFrom hostAddresses: [String]? = nil,
        hostDevices: [String] = TartHostDevices.refusals
    ) -> [String] {
        // `--dir name:hostpath` shares: macOS guests auto-mount them under
        // "/Volumes/My Shared Files/<name>" (tart's documented directory-sharing flag).
        let mountArgs = mounts.flatMap { ["--dir", $0] }
        let rules = hostAddresses.map { TartSoftnetRules.arguments(hostAddresses: $0) } ?? []
        return ["run", "--no-graphics"] + hostDevices + (softnet ? ["--net-softnet"] : []) + rules + mountArgs + [name]
    }

    /// `tart run --net-softnet` looks `softnet` up on PATH, and a GUI-launched
    /// app has only /usr/bin:/bin:..., so without Homebrew's bin directories the
    /// VM never boots ("softnet not found in PATH") and no IP ever appears.
    static func runEnvironment(base: [String: String], softnet: Bool) -> [String: String] {
        guard softnet else { return base }
        var env = base
        var dirs = (base["PATH"] ?? "").split(separator: ":").map(String.init)
        var extra = ["/opt/homebrew/bin", "/usr/local/bin"]
        if let found = Paths.findExecutable(named: "softnet") {
            extra.insert((found as NSString).deletingLastPathComponent, at: 0)
        }
        for dir in extra where !dirs.contains(dir) { dirs.append(dir) }
        env["PATH"] = dirs.joined(separator: ":")
        return env
    }

    /// - Parameter configuredPath: The config's `tart_path:`; explicit
    ///   `nil` only to check PATH deliberately (an environment gate with no
    ///   config in scope). Never defaulted: a bare check would silently
    ///   answer for a binary the fleet may not run.
    public static func isInstalled(configuredPath: String?) -> Bool {
        Paths.findExecutable(named: "tart", override: configuredPath) != nil
    }

    /// A bare check cannot be constructed — see `isInstalled(configuredPath:)`.
    @available(*, unavailable, message: "pass configuredPath: the config's tart_path (nil to check PATH deliberately)")
    public static func isInstalled() -> Bool {
        isInstalled(configuredPath: nil)
    }

    func exec(_ args: [String], timeout: TimeInterval = 120) async throws -> ShellResult {
        try await shell.run([binary] + args, cwd: nil, timeout: timeout)
    }

    public func clone(source: String, to name: String) async throws {
        // A configured TART_HOME on a volume that is away: stop before tart writes a VM anywhere else.
        try StoragePreflight.live.requireReady(.tartHome)
        defer { listCache?.invalidate() }
        let res = try await exec(["clone", source, name], timeout: 300)
        guard res.succeeded else { throw TartError.commandFailed(what: "clone \(source) \(name)", stderr: res.stderr) }
    }

    public func set(name: String, cpu: Int, memoryMB: Int) async throws {
        defer { listCache?.invalidate() }
        let res = try await exec(["set", name, "--cpu", "\(cpu)", "--memory", "\(memoryMB)"])
        guard res.succeeded else {
            throw TartError.commandFailed(what: "set \(name)", stderr: res.stderr)
        }
    }

    public func grow(name: String, diskGB: Int) async throws {
        defer { listCache?.invalidate() }
        let res = try await exec(["set", name, "--disk-size", "\(diskGB)"])
        guard res.succeeded else {
            throw TartError.commandFailed(what: "set \(name) --disk-size \(diskGB)", stderr: res.stderr)
        }
    }

    public func run(name: String, mounts: [String]) async throws {
        try await run(name: name, mounts: mounts, network: .configured)
    }

    public func run(name: String, mounts: [String], network: TartNetwork) async throws {
        let requireSoftnet = network != .configured
        let softnet = self.softnet || requireSoftnet
        if softnet, requireSoftnet, !self.softnet, Paths.findExecutable(named: "softnet", override: nil) == nil {
            throw TartError.softnetMissing
        }
        try StoragePreflight.live.requireReady(.tartHome)
        let hostDevices = try await hostDeviceRefusals(required: network == .sealed)
        defer { listCache?.invalidate() }
        let arguments = Self.runArguments(
            name: name, mounts: mounts, softnet: softnet,
            sealedFrom: network == .sealed ? TartSoftnetRules.hostIPv4Addresses() : nil, hostDevices: hostDevices)
        guard softnet else {
            _ = try launch(name, arguments, softnet: false)
            return
        }
        for attempt in 1...Self.networkAttempts {
            let launched = try launch(name, arguments, softnet: true)
            guard try await launched.lostItsNetwork(within: networkWindow) else { return }
            if attempt < Self.networkAttempts {
                let next = "\(attempt + 1)/\(Self.networkAttempts)"
                Log.info(name, "macOS refused the VM's network; trying another (\(next))")
            }
        }
        throw TartError.commandFailed(
            what: "run \(name)",
            stderr: "macOS refused \(Self.networkAttempts) networks for the VM. Other VM or container networks may "
                + "hold the addresses: `container network list` shows those of Apple container")
    }

    public func ip(of name: String, timeout: TimeInterval = 120) async throws -> String {
        let deadline = Date().addingTimeInterval(timeout)
        var lastError: Error = TartError.ipNotFound(vm: name)
        while Date() < deadline {
            let attemptStart = ContinuousClock.now
            let res = try await exec(["ip", "--wait", "5", name], timeout: 30)
            if res.succeeded {
                let candidate = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                if Self.isValidIPv4(candidate) { return candidate }
            }
            lastError = TartError.ipNotFound(vm: name)
            // `--wait 5` already blocked for its own timeout; only a command
            // that failed instantly (VM not up yet) needs a pause to avoid a spin.
            if ContinuousClock.now - attemptStart < .seconds(1) { try await Task.sleep(for: .milliseconds(500)) }
        }
        throw lastError
    }

    static func vmIsGone(stderr: String) -> Bool {
        let text = stderr.lowercased()
        return text.contains("does not exist") || text.contains("not found") || text.contains("no such")
    }

    static func isValidIPv4(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { p in
            guard let v = UInt(p), v <= 255 else { return false }
            return String(p) == p  // no leading zeros / empty
        }
    }

    public func stop(name: String) async throws { try await stop(["stop", name], name) }

    public func forceStop(name: String) async throws { try await stop(["stop", name, "--timeout", "1"], name) }

    private func stop(_ arguments: [String], _ name: String) async throws {
        defer { listCache?.invalidate() }
        let res = try await exec(arguments, timeout: 120)
        // Already-stopped VMs are fine.
        guard res.succeeded || res.stderr.contains("not running") else {
            throw TartError.commandFailed(what: "stop \(name)", stderr: res.stderr)
        }
    }

    public func delete(name: String) async throws {
        defer { listCache?.invalidate() }
        let res = try await exec(["delete", name], timeout: 120)
        guard res.succeeded || Self.vmIsGone(stderr: res.stderr) else {
            throw TartError.commandFailed(what: "delete \(name)", stderr: res.stderr)
        }
    }

    public func pull(image: String) async throws {
        // A configured TART_HOME on a volume that is away: stop before tart writes anywhere else.
        try StoragePreflight.live.requireReady(.tartHome)
        defer { listCache?.invalidate() }
        // Recorded after success and failure alike, so a cache prune waits out its grace window after any pull.
        defer { TartPullGuard.recordPullFinished() }
        let res = try await exec(["pull", image], timeout: 3600)
        guard res.succeeded else { throw TartError.commandFailed(what: "pull \(image)", stderr: res.stderr) }
    }
}

/// Stand-in used when tart is not installed but the fleet runs Linux jobs on
/// Docker or Apple container. Every call fails clearly; nothing routes macOS
/// work to it because the engine's primary runtime is the Linux one.
struct UnavailableTart: TartControlling {
    init() {}
    private var missing: TartError { .missingBinary(path: "PATH") }
    func list() async throws -> [TartVM] { [] }
    func clone(source: String, to name: String) async throws { throw missing }
    func run(name: String, mounts: [String]) async throws { throw missing }
    func ip(of name: String, timeout: TimeInterval) async throws -> String { throw missing }
    func stop(name: String) async throws { throw missing }
    func delete(name: String) async throws { throw missing }
    func pull(image: String) async throws { throw missing }
    func pruneCaches(spaceBudgetGB: Int?, olderThanDays: Int?) async throws { throw missing }
    func createLinux(name: String) async throws { throw missing }
    func runWithDisk(name: String, isoPath: String) async throws { throw missing }
}

extension KinhinConfig {
    /// True when a Linux runtime (Apple container or Docker) is configured, so
    /// the fleet can run without tart (macOS jobs are then unavailable).
    var hasLinuxRuntime: Bool { container != nil || docker != nil }

    /// True when the fleet can start on this host: tart is installed, or a
    /// Linux runtime is configured to run instead.
    public func canRunOnThisHost(host: HostFacts = .current()) -> Bool {
        guard RuntimeID.tart.isAvailable(on: host) else { return docker != nil }
        return TartController.isInstalled(configuredPath: tartPath) || hasLinuxRuntime
    }

    /// The tart handle for an engine: the real controller when tart is
    /// installed, an inert stand-in for Linux-only fleets, else the usual
    /// "tart not found" error.
    public func makeTartControlling(host: HostFacts = .current()) throws -> TartControlling {
        guard RuntimeID.tart.isAvailable(on: host) else { return UnavailableTart() }
        if TartController.isInstalled(configuredPath: tartPath) {
            let softnet = tartSoftnet == true
            // Fail at start-up rather than at the first job: with isolation
            // requested, booting without softnet would silently run VMs on the
            // shared network.
            if softnet, Paths.findExecutable(named: "softnet", override: nil) == nil {
                throw TartError.missingBinary(path: "softnet (tart_softnet: true; run `kinhin setup repair tart`)")
            }
            return try TartController(configuredPath: tartPath, softnet: softnet)
        }
        if hasLinuxRuntime { return UnavailableTart() }
        throw TartError.missingBinary(path: tartPath ?? "PATH")
    }
}
