import Foundation

/// Runs a task in a fresh Tart VM (macOS or Linux, `runtime: tart`, the default) or Apple container
/// (`runtime: container`), destroyed afterwards. Instances are built by the same runtime layer as CI runners:
/// `TartRuntime` (clone, boot, pinned SSH host key; Softnet required under `isolation: strict`) and
/// `AppleContainerRuntime` (hardened, on a network of its own, under `strict`).
///
/// A VM cannot enforce a host allow-list, so a task with `network:` is refused. Everything the task is given
/// (command, variables, secrets) reaches the guest on stdin, never in an argv. No host directory is shared with it.
public struct VMTaskExecutor: TaskExecutor {
    /// What the executor reaches outside itself; tests replace each with a fake.
    struct Environment: Sendable {
        var shell: any ShellRunning
        var config: @Sendable () throws -> KinhinConfig
        var tart: @Sendable (KinhinConfig) throws -> any TartControlling
        var ssh: any SSHExecuting
        var host: @Sendable () -> HostResources
        var isMacOS: @Sendable (_ vm: String, _ config: KinhinConfig) async -> Bool
        var slots: TaskInstanceSlots
        var slotPollInterval: Duration
        /// Nil finds the `container` CLI.
        var containerPath: String?

        static func live(shell: any ShellRunning) -> Environment {
            Environment(
                shell: shell, config: { try ConfigLoader.load() }, tart: { try $0.makeTartControlling() },
                ssh: SSHExecutor(shell: shell), host: { ResourceProbe().snapshot() },
                isMacOS: { name, config in
                    await TartGuestKind.isMacOS(name, tartPath: config.tartPath, shell: shell)
                },
                slots: .shared, slotPollInterval: .seconds(5), containerPath: nil)
        }
    }

    /// Task instances must not start with `InstanceNaming.prefix`: the fleet would adopt them as runners.
    static let namePrefix = "kinhintask-"

    let environment: Environment

    public init(shell: any ShellRunning = Shell()) {
        self.init(environment: .live(shell: shell))
    }

    init(environment: Environment) {
        self.environment = environment
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        let task = request.task
        guard task.network.isEmpty else {
            throw TaskError.runtime(.networkUnsupported(runtime: task.runtime))
        }
        let config: KinhinConfig
        do {
            config = try environment.config()
        } catch {
            throw TaskError.runtime(.configUnreadable(detail: error.localizedDescription))
        }
        // What a killed process left behind is removed before this run asks for room.
        await sweepLeftovers()
        let name = "\(Self.namePrefix)\(ToolchainCacheLayers.safeName(request.runID))-\(request.attempt)"
        let guest =
            task.runtime == .container
            ? try containerGuest(task, name: name, config: config)
            : try await tartGuest(task, name: name, config: config)
        return try await boot(guest, request: request)
    }

    /// How long the record of a dead run is kept when its instance is not listed: a clone or pull that the dead
    /// process started may still be creating it.
    static let unlistedRecordAge: TimeInterval = 24 * 60 * 60

    /// Deletes the instances of task runs whose process died. Only names this executor created (it recorded each
    /// before creating it) and only those whose owner is gone: a live run, of this process or another, holds its
    /// record locked.
    func sweepLeftovers() async {
        let ledger = environment.slots.ledger
        let dead: [InstanceLedger.Entry]
        do {
            dead = try ledger.takeOverDead { $0.name.hasPrefix(Self.namePrefix) }
        } catch {
            Log.warn("tasks", "looking for leftover task instances failed: \(error.localizedDescription)")
            return
        }
        for entry in dead {
            var keep = true
            do {
                let runtime = try leftoverRuntime(entry.runtime)
                if try await runtime.existingInstanceIDs().contains(entry.name) {
                    Log.info("tasks", "removing \(entry.name), left behind by a run whose process ended")
                    try await runtime.teardown(id: entry.name)
                    keep = false
                } else {
                    // Its container removed itself, or never started; its private network is still there.
                    try await (runtime as? AppleContainerRuntime)?.networks.remove(for: entry.name)
                    keep = Date().timeIntervalSince(entry.since) < Self.unlistedRecordAge
                }
            } catch {
                Log.warn("tasks", "removing leftover \(entry.name) failed: \(error.localizedDescription)")
            }
            ledger.release(entry.name, keepRecord: keep)
        }
    }

    private func leftoverRuntime(_ id: RuntimeID) throws -> any Runtime {
        if id == .appleContainer {
            return AppleContainerRuntime(
                shell: environment.shell, image: "", cpus: 1, memoryGB: 1, platform: .arm64,
                binPath: environment.containerPath)
        }
        let config = try environment.config()
        return TartRuntime(
            tart: try environment.tart(config), bootTimeout: { 0 }, tartPath: config.tartPath,
            healthShell: environment.shell, ssh: environment.ssh)
    }

    private func boot(_ guest: TaskGuest, request: TaskExecutionRequest) async throws -> any TaskExecution {
        let slots = environment.slots
        try await slots.acquire(
            guest.name, runtime: guest.runtime.id, limits: guest.limits, timeout: request.task.timeout,
            pollInterval: environment.slotPollInterval, running: guest.running)
        do {
            try await guest.runtime.provision(id: guest.name, route: guest.route)
            let address = try await guest.runtime.awaitReady(id: guest.name, timeout: guest.bootTimeout)
            let ready = try await guest.runtime.execRegistration(
                guest.name, ip: address, TaskGuest.prepareScript, timeout: guest.bootTimeout)
            guard ready.succeeded else {
                throw TaskError.runtime(
                    .guestUnreachable(image: guest.route.image, detail: ready.failureExcerpt))
            }
            try Task.checkCancellation()
            return VMTaskExecution.start(guest: guest, address: address, request: request, slots: slots)
        } catch {
            await VMTaskExecution.destroy(guest, slots: slots)
            throw error
        }
    }

    // MARK: - Guests

    private func tartGuest(_ task: TaskDefinition, name: String, config: KinhinConfig) async throws -> TaskGuest {
        let tart = try environment.tart(config)
        let image = task.image ?? config.image
        if let problem = TartBaseImage.problemKind(with: image) {
            throw TaskError.runtime(.invalidImage(image: image, problem: Self.imageProblem(problem)))
        }
        let isolation = Self.policy(for: task)
        let bootTimeout = config.vmBootTimeout
        let cpu = config.vm.cpuCount
        let memoryGB = config.vm.memoryGB
        let diskGB = config.vm.diskGB
        let runtime = TartRuntime(
            tart: tart, bootTimeout: { bootTimeout }, tartPath: config.tartPath, healthShell: environment.shell,
            ssh: environment.ssh, cpuCount: { cpu }, memoryMB: { memoryGB * 1_024 }, diskGB: { diskGB })
        let limits = TaskSlotLimits(
            total: try capacity(cpu: cpu, memoryGB: memoryGB, runtime: .tart, config: config),
            isMacOS: await environment.isMacOS(image, config))
        let isMacOS = environment.isMacOS
        let ssh = environment.ssh
        return TaskGuest(
            name: name, runtime: runtime,
            route: RepoRoute(
                repo: "", image: image, ephemeral: true, bootTimeout: bootTimeout, isolation: isolation),
            limits: limits,
            running: {
                var occupants: [TaskSlotOccupant] = []
                for vm in try await tart.list() where vm.status.lowercased() == "running" {
                    occupants.append(TaskSlotOccupant(name: vm.name, isMacOS: await isMacOS(vm.name, config)))
                }
                return occupants
            },
            stream: { address, script, onOutput in
                guard let address else { throw TartError.ipNotFound(vm: name) }
                return try await ssh.stream(
                    vm: name, user: "admin", ip: address, script: script, timeout: TimeInterval(Int32.max),
                    onOutput: onOutput)
            })
    }

    private func containerGuest(_ task: TaskDefinition, name: String, config: KinhinConfig) throws -> TaskGuest {
        let pool = config.container?.enabledPools.first
        let image = task.image ?? pool?.image ?? "kinhin-ci-linux"
        guard !image.hasPrefix("-"), !image.contains(where: \.isWhitespace) else {
            throw TaskError.runtime(.invalidImageReference(image: image))
        }
        let cpus = pool?.cpus ?? KinhinConfig.ContainerConfig.defaultCPUs
        let memoryGB = pool?.memoryGB ?? KinhinConfig.ContainerConfig.defaultMemoryGB
        let shell = environment.shell
        let runtime = AppleContainerRuntime(
            shell: shell, image: image, cpus: cpus, memoryGB: memoryGB, platform: pool?.platform ?? .arm64,
            binPath: environment.containerPath)
        let cli = runtime.cli
        return TaskGuest(
            name: name, runtime: runtime,
            route: RepoRoute(
                repo: "", image: image, ephemeral: true, bootTimeout: config.vmBootTimeout,
                isolation: Self.policy(for: task)),
            limits: TaskSlotLimits(
                total: try capacity(cpu: cpus, memoryGB: memoryGB, runtime: .appleContainer, config: config),
                isMacOS: false),
            running: {
                try await cli.containerIDs(all: false).map { TaskSlotOccupant(name: $0, isMacOS: false) }
            },
            stream: { _, script, onOutput in
                try await shell.run(
                    [cli.bin, "exec", "-i", name, "/bin/bash", "-ls"], input: Data(script.utf8), cwd: nil,
                    timeout: TimeInterval(Int32.max), onStdout: onOutput)
            })
    }

    /// How many instances of this shape the Mac fits, by the fleet's reserve and `max_runners`.
    private func capacity(cpu: Int, memoryGB: Int, runtime: RuntimeID, config: KinhinConfig) throws -> Int {
        let plan = Capacity.plan(
            host: environment.host(), vmCPU: cpu, vmMemoryGB: memoryGB, reservedCPU: config.reserve.cpu,
            reservedMemoryGB: config.reserve.memoryGB,
            diskPerVMGB: Capacity.diskPerVMGB(of: config, runtime: runtime), userMax: config.maxRunners)
        guard plan.maxConcurrent > 0 else {
            throw TaskError.runtime(.noRoom(bindingConstraint: plan.bindingConstraint))
        }
        return plan.maxConcurrent
    }

    static func policy(for task: TaskDefinition) -> IsolationPolicy {
        .make(task.isolation == .strict ? .strict : .shared, explicit: true)
    }

    private static func imageProblem(_ problem: TartBaseImage.Problem) -> TaskRuntimeProblem.ImageProblem {
        switch problem {
        case .empty: return .empty
        case .leadingDash: return .leadingDash
        case .containsWhitespace: return .containsWhitespace
        case .invalidDigest: return .invalidDigest
        }
    }
}
