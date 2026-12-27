import Foundation

// MARK: - Tart implementation

/// The original runtime: Tart macOS VMs. Wraps the exact calls the engine
/// made directly before the refactor — behavior-preserving by construction.
struct TartRuntime: Runtime {
    let id: RuntimeID = .tart
    let tart: TartControlling
    /// The configured tart binary (`tart_path:`; nil = search PATH). The
    /// health probe must ask the same binary the runtime runs through
    /// `tart` — a configured-but-broken path reads as missing even when
    /// another tart sits on PATH, and an unconfigured one reads PATH.
    let tartPath: String?
    /// Runs the health probe's `tart --version`. Injectable so tests can
    /// answer without launching a real binary or reading the unified log.
    let healthShell: ShellRunning
    let ssh: SSHExecuting
    let bootTimeout: @Sendable () -> Int
    let cpuCount: @Sendable () -> Int
    let memoryMB: @Sendable () -> Int
    /// The configured virtual disk size (`vm.disk_gb`), or nil to keep the image's size.
    let diskGB: @Sendable () -> Int?
    /// `reserve.disk_gb`, for the steps of an outside runner.
    let reserveDiskGB: @Sendable () -> Int
    /// How long registration keeps retrying while the guest's sshd is still
    /// coming up, and the pause between attempts. `tart ip` answers as soon
    /// as the VM has a lease — often 20+ seconds before SSH listens (seen
    /// live under softnet).
    let sshReadyWindow: TimeInterval
    let sshRetryInterval: Duration
    /// Pause between TCP probes of the guest's port 22 before ssh is tried.
    let sshProbeInterval: Duration
    /// How long the TCP probe may gate ssh before one is tried regardless (a
    /// probe blocked by macOS Local Network privacy never turns true).
    let sshProbeGrace: TimeInterval
    static let defaultSSHProbeGrace: TimeInterval = 15
    /// How long to keep asking the guest agent for a fresh SSH host key before
    /// connecting without host key verification, and the pause between asks.
    let hostKeyWindow: TimeInterval
    let hostKeyInterval: Duration
    /// The VMs booted behind Softnet because their route requires it, for the
    /// unverified-host-key warning.
    private let softnetRequired = Locked<Set<String>>([])
    /// Private copies of the shared toolchain cache, one per instance (`ToolchainCacheLayers`).
    var cacheLayers = ToolchainCacheLayers()
    /// Instances provisioned under `isolation: strict`, whose SSH host key must be pinned.
    private let strictInstances = Locked<Set<String>>([])
    /// The instances whose runner stays on this Mac (`TartRuntime+OutsideRunner`).
    let outside: any OutsideRunning

    /// Cache envs to export in registration scripts when the route mounts
    /// the shared cache, from the toolchains baked into the route's image.
    func cachedToolchainSelection(for route: RepoRoute) -> ManagedToolchainSelection? {
        route.toolchains.map { ToolchainCatalog.selection(from: $0) }
    }

    init(
        tart: TartControlling, bootTimeout: @escaping @Sendable () -> Int, tartPath: String? = nil,
        healthShell: ShellRunning = Shell(),
        ssh: SSHExecuting = SSHExecutor(),
        cpuCount: @escaping @Sendable () -> Int = { KinhinConfig.VM.default.cpuCount },
        memoryMB: @escaping @Sendable () -> Int = { KinhinConfig.VM.default.memoryGB * 1024 },
        diskGB: @escaping @Sendable () -> Int? = { nil },
        reserveDiskGB: @escaping @Sendable () -> Int = { KinhinConfig.Reserve.default.diskGB },
        sshReadyWindow: TimeInterval = 120,
        sshRetryInterval: Duration = .seconds(1), sshProbeInterval: Duration = .milliseconds(500),
        sshProbeGrace: TimeInterval = TartRuntime.defaultSSHProbeGrace,
        hostKeyWindow: TimeInterval = GuestHostKeyPinning.defaultWindow, hostKeyInterval: Duration = .seconds(2),
        cacheLayers: ToolchainCacheLayers = ToolchainCacheLayers(),
        outside: any OutsideRunning = LiveOutsideRunners()
    ) {
        self.outside = outside
        self.cacheLayers = cacheLayers
        self.tart = tart
        self.bootTimeout = bootTimeout
        self.tartPath = tartPath
        self.healthShell = healthShell
        self.ssh = ssh
        self.cpuCount = cpuCount
        self.memoryMB = memoryMB
        self.diskGB = diskGB
        self.reserveDiskGB = reserveDiskGB
        self.sshReadyWindow = sshReadyWindow
        self.sshRetryInterval = sshRetryInterval
        self.sshProbeInterval = sshProbeInterval
        self.sshProbeGrace = sshProbeGrace
        self.hostKeyWindow = hostKeyWindow
        self.hostKeyInterval = hostKeyInterval
    }

    func health() async -> RuntimeHealth {
        let probe = TartHealthProbe(shell: healthShell, configuredPath: tartPath)
        let health = await probe.check()
        switch health {
        case .healthy:
            return .ready
        case .missing:
            return .missing(
                tool: "tart", fix: TartHealthProbe.installCommand)
        case .killedOnLaunch:
            return .missing(tool: "tart (notarization rollback)", fix: "reinstall from the OpenAI tap")
        case .timedOut:
            return .broken(TartHealthProbe.timedOutDetail)
        case .broken(let why):
            return .broken(why)
        }
    }

    func requireVerifiedConnections(to id: String) {
        strictInstances.withLock { _ = $0.insert(id) }
        ssh.requireHostKeyPin(vm: id)
    }

    func provision(id: String, route: RepoRoute) async throws {
        if route.outsideRunner { return try await provisionOutside(id: id, route: route) }
        if route.isolation.mode == .strict { requireVerifiedConnections(to: id) }
        // A failed list must not read as "no VMs": cloning over an existing
        // one would fail later with a far less useful error.
        let existing = try await tart.list()
        if let match = existing.first(where: { $0.name == id }) {
            Log.info(id, "VM already exists; reusing (recovery)")
            guard match.status != "running" else {
                return  // already booting or serving a recovery: nothing to start
            }
            // Recovery for a clone that died before its first boot: apply the
            // sizing (a stopped clone may predate `vm.cpu`/`vm.memory_gb` or a
            // failed `tart set`) and start it, like a fresh clone would have.
            try await tart.set(name: id, cpu: cpuCount(), memoryMB: memoryMB())
            try await growDiskIfNeeded(id: id)
            // Teardown only cancels this task without waiting for it, so a VM
            // whose stop lands in this window must not be started again.
            try Task.checkCancellation()
            try await boot(id: id, route: route)
            return
        }
        // A rebuild of this image may be between deleting the old one and cloning the new one.
        try await ImageSwapGate.shared.waitUntilClear(route.image)
        Log.info(id, "cloning from \(route.image)")
        try await tart.clone(source: route.image, to: id)
        try await tart.set(name: id, cpu: cpuCount(), memoryMB: memoryMB())
        try await growDiskIfNeeded(id: id)
        // Same window as the recovery path: cancelled between `tart.set` and
        // `tart.run`, the fresh clone stays a stopped VM for teardown's stop
        // instead of outliving it.
        try Task.checkCancellation()
        try await boot(id: id, route: route)
    }

    /// Starts VM `id` with the route's shares (the toolchain cache, and a Relay run's cache directory). A Relay run
    /// chooses its own network (`RelayRunPlan.softnet`), but never loosens what `isolation:` requires.
    private func boot(id: String, route: RepoRoute) async throws {
        let required = route.isolation.requiresSoftnet
        var mounts = try await cacheMounts(id: id, route: route)
        if let run = route.relay?.cacheRun { mounts.append(RelayCacheMount.tartDirectorySpec(host: run)) }
        var network = TartNetwork(route.isolation)
        if let relay = route.relay, relay.softnet, network == .configured { network = .softnet }
        try await tart.run(name: id, mounts: mounts, network: network)
        // Only after a boot that succeeded: a VM kinhin did not start is not known to be isolated.
        if required || route.relay?.softnet == true { softnetRequired.withLock { _ = $0.insert(id) } }
    }

    /// The `--dir` shares for the VM: none, the private clone of the cache (the shared cache is only a seed that guests
    /// never see), or the shared cache itself under `isolation: none`.
    private func cacheMounts(id: String, route: RepoRoute) async throws -> [String] {
        switch route.cacheAccess {
        case .off:
            return []
        case .writable:
            return [ToolchainCacheMount.tartDirectorySpec(scope: route.cacheScope)]
        case .seeded:
            let layer = try await cacheLayers.prepare(id: id, scope: route.cacheScope, origin: route.isolation.origin)
            return [ToolchainCacheMount.tartDirectorySpec(host: layer)]
        }
    }

    /// Grows a stopped VM's disk to `vm.disk_gb` when it is smaller. Tart cannot shrink, so a larger disk
    /// (from a bigger image or an earlier setting) is left alone.
    func growDiskIfNeeded(id: String) async throws {
        guard let target = diskGB() else { return }
        guard let current = try await tart.list().first(where: { $0.name == id })?.diskGB, target > current else {
            return
        }
        try await tart.grow(name: id, diskGB: target)
    }

    func awaitReady(id: String, timeout: TimeInterval) async throws -> String? {
        if isOutsideInstance(id) { return nil }
        let ip = try await tart.ip(of: id, timeout: timeout)
        // Before any SSH: give this VM its own host key and learn it over the
        // guest agent, so the registration script (runner tokens) only reaches
        // the VM that booted here, not another VM answering on its address.
        try await GuestHostKeyPinning.pin(
            vm: id, tart: tart, ssh: ssh,
            softnet: tart.bootsWithSoftnet || softnetRequired.withLock { $0.contains(id) },
            window: min(hostKeyWindow, timeout), interval: hostKeyInterval,
            required: strictInstances.withLock { $0.contains(id) })
        return ip
    }

    func execRegistration(_ id: String, ip: String?, _ script: String, timeout: TimeInterval) async throws
        -> ShellResult
    {
        // Never a guest script on this Mac, nor in a VM that belongs to the helper.
        if isOutsideInstance(id) {
            throw TartError.outsideRunnerUnavailable(vm: id, reason: "no script can run in it")
        }
        guard let ip, !ip.isEmpty else {
            throw TartError.ipNotFound(vm: id)
        }
        // sshd can lag the DHCP lease; retry only "nothing is listening yet"
        // errors, so a real script failure still fails on the first attempt.
        // A cheap TCP probe of port 22 gates the real ssh: no process is
        // spawned until sshd accepts connections (or the window has run out,
        // when one real attempt produces the error to report).
        //
        // The bring-up window never goes below vm_boot_timeout: that config
        // key promises "seconds a freshly booted VM has to register", and a
        // big image's first boot can leave sshd slow to answer for minutes
        // (seen live: a fresh xcode-image clone timed out at 120s while its
        // replacement registered 2 seconds after boot).
        //
        // A probe that has never seen port 22 open stops gating ssh after
        // `sshProbeGrace`: macOS Local Network privacy can block this process's
        // in-process connect to the guest forever while the `/usr/bin/ssh`
        // subprocess (below) reaches it fine, and trusting such a probe would
        // burn the whole `vm_boot_timeout` on every cold start. A probe that
        // has worked keeps gating, so a slow sshd costs no process per retry.
        let started = Date()
        let deadline = started.addingTimeInterval(max(sshReadyWindow, TimeInterval(bootTimeout())))
        let probeDeadline = min(deadline, started.addingTimeInterval(sshProbeGrace))
        var probeBypassed = false
        var probeSawOpen = false
        while true {
            let portOpen = await ssh.isSSHPortOpen(ip: ip)
            if portOpen { probeSawOpen = true }
            if !portOpen, Date() < (probeSawOpen ? deadline : probeDeadline) {
                try await Task.sleep(for: sshProbeInterval)
                continue
            }
            if !portOpen, !probeSawOpen, !probeBypassed, Date() < deadline {
                probeBypassed = true
                Log.warn(
                    id,
                    "port 22 probe saw nothing for \(Int(sshProbeGrace))s; trying ssh anyway "
                        + "(macOS Local Network privacy can block the probe: see the troubleshooting guide)")
            }
            let result = try await ssh.exec(vm: id, user: "admin", ip: ip, script: script, timeout: timeout)
            if result.succeeded || !Self.sshNotListeningYet(result.stderr) || Date() >= deadline {
                return result
            }
            Log.info(id, "SSH not up yet; retrying")
            try await Task.sleep(for: sshRetryInterval)
        }
    }

    func streamExec(
        _ id: String, ip: String?, _ script: String, timeout: TimeInterval,
        onOutput: @escaping @Sendable (String) -> Void
    ) async throws {
        if isOutsideInstance(id) { throw StepLogStreamError.unsupported }
        guard let ip, !ip.isEmpty else { throw TartError.ipNotFound(vm: id) }
        _ = try await ssh.stream(vm: id, user: "admin", ip: ip, script: script, timeout: timeout, onOutput: onOutput)
    }

    static func sshNotListeningYet(_ stderr: String) -> Bool {
        // "Host is down" is the guest not answering ARP yet, common right after a softnet boot.
        ["Operation timed out", "Connection refused", "No route to host", "Host is down"].contains {
            stderr.contains($0)
        }
    }

    func existingInstanceIDs() async throws -> [String] {
        let outsideIDs = try outsideInstanceIDs()
        let listed = try await tart.list().map(\.name)
        return listed + Set(outsideIDs).subtracting(listed).sorted()
    }

    func state(id: String) async throws -> InstanceState {
        if isOutsideInstance(id) { return outsideState(id) }
        guard let vm = try await tart.list().first(where: { $0.name == id }) else { return .gone }
        return vm.status.lowercased() == "running" ? .running : .stopped
    }

    /// One `tart list` for every id, keeping the stopped/running distinction.
    func states(of ids: [String]) async throws -> [String: InstanceState] {
        let listed = Dictionary(try await tart.list().map { ($0.name, $0.status) }) { first, _ in first }
        return Dictionary(
            ids.map { id in
                if isOutsideInstance(id) { return (id, outsideState(id)) }
                guard let status = listed[id] else { return (id, InstanceState.gone) }
                return (id, status.lowercased() == "running" ? .running : .stopped)
            }
        ) { first, _ in first }
    }

    func registrationScript(
        forge: Forge, token: String, runnerTokens: [String: String], name: String,
        runnerCount: Int, route: RepoRoute, labels: [String]?
    ) async throws -> String {
        if route.outsideRunner {
            throw TartError.outsideRunnerUnavailable(vm: name, reason: "no script registers it")
        }
        // Opt-in shared cache: point the selected ecosystems' caches at the
        // mounted host share so per-job installs reuse warm downloads. The
        // env prefix is prepended to whichever registration script the forge
        // produces; exports are guarded no-ops when the share is absent.
        // The base VM may be macOS or Linux, so the guest picks its own cache root.
        let cachePrefix = RunnerBootstrap.tartCachePrefix(
            mounted: route.cacheAccess != .off, selection: cachedToolchainSelection(for: route))
        let request = RegistrationRequest(
            forge: forge, token: token, runnerTokens: runnerTokens, name: name, runnerCount: runnerCount,
            route: route, labels: labels)
        // Several runners in one guest are only as separate as their users, in every isolation mode: the guest's own
        // user, which has sudo, must not be one `su` away from them (stock Tart images give it a known password).
        // A single runner runs as that user, so there is nothing to protect and it is left alone. With
        // `runner_user_sudo` the runner users are root anyway; the lock is then moot but harmless.
        // Nor may they ask the guest agent to act as that user.
        var adminLock =
            runnerCount > 1
            ? RunnerBootstrap.lockGuestAdminScript() + "\n" + RunnerBootstrap.stopGuestAgentScript() + "\n" : ""
        // Under `strict` the users also get no Docker group and no network path to each other.
        if route.isolation.mode == .strict, runnerCount > 1 {
            adminLock += RunnerBootstrap.strictSharedGuestPrefix(runnerCount: runnerCount)
        }
        // The agents the script starts pass its PATH on to every job; see `guestLoginPathPrelude`.
        return RunnerBootstrap.guestLoginPathPrelude + "\n" + adminLock + cachePrefix
            + (try forge.credentials.forge.descriptor.registrationScript(for: .tartVM, request))
    }

    func teardown(id: String) async throws {
        await ssh.forgetHostKey(vm: id)
        softnetRequired.withLock { _ = $0.remove(id) }
        if isOutsideInstance(id) {
            try await outside.remove(id: id, tart: tart)
        } else {
            try await Self.removeVM(id, tart: tart)
        }
        // Only once the VM is gone: a layer a live guest still has mounted must not be pulled out from under it.
        await cacheLayers.discard(id: id)
    }

    static func removeVM(_ id: String, tart: any TartControlling, force: Bool = false) async throws {
        // Idempotent without a `tart list` round trip: stop then delete, and a
        // VM that is already gone (double deletes from racing lifecycle
        // paths) is success, not a warning. A failed stop is only logged (the
        // delete below usually still works); a failed delete throws so the
        // caller keeps the record instead of losing track of the disk; so does
        // cancellation, since the VM may still exist.
        do {
            if force { try await tart.forceStop(name: id) } else { try await tart.stop(name: id) }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if vmIsGone(error) { return }
            Log.warn(id, "stopping VM failed: \(error.localizedDescription)")
        }
        do {
            try await tart.delete(name: id)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if vmIsGone(error) { return }
            Log.warn(id, "deleting VM failed: \(error.localizedDescription)")
            throw error
        }
    }

    /// Whether a tart failure means the VM does not exist (nothing to tear down).
    static func vmIsGone(_ error: Error) -> Bool {
        guard case TartError.commandFailed(_, let stderr) = error else { return false }
        let text = stderr.lowercased()
        return text.contains("does not exist") || text.contains("not found") || text.contains("no such")
    }
}
