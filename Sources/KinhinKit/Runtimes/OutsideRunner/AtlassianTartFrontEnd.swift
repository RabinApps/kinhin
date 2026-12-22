import Foundation

/// The runner front end for Atlassian's runner in its `macos-tart` mode: it answers the runner's `tart` and `sshpass`
/// calls (`OutsideRunnerRequest`) with the one environment of an outside runner (`StepEnvironment`), under the
/// instance's own name whatever the runner calls it. Everything Atlassian-specific about a step is here; what the
/// environment is, a Tart VM or an Apple container, is not.
///
/// Atlassian's runner names two VMs per step, one for the clone and one for the build, and asks for both before it starts
/// the first. So `clone` only remembers a name, and the environment is made when the runner starts it. Creating and
/// deleting are done strictly one after another.
actor AtlassianTartFrontEnd {
    struct Tools: Sendable {
        /// What a step may use of this Mac's disk, and the watch over it.
        var disk: OutsideRunnerDiskLimit
        /// Empties what one step could leave for the next outside the shared folders.
        var sweep: @Sendable () async throws -> Void = {}
        var interval: Duration = .seconds(1)
        /// Which pairings `strict` serves (`StepPairings.serves`); a test's own.
        var serves: @Sendable (StepPairing) -> Bool = { StepPairings.serves($0) }
    }

    /// Longer than any step: Bitbucket ends those itself.
    static let commandTimeout: TimeInterval = 30 * 24 * 3600

    private struct Boot {
        let name: String
        let task: Task<Booted, any Error>
    }

    private typealias Booted = StepEnvironmentHandle

    /// A step that was ended for its use of this Mac's disk.
    private struct Ended {
        let error: TartError
        /// Deletes the VM and the step's files.
        let cleanup: Task<Void, any Error>
    }

    let spec: OutsideRunner.Spec
    let shares: OutsideRunnerShares
    private let environment: any StepEnvironment
    private let tools: Tools
    /// The runner's names for VMs it has not deleted yet.
    private(set) var names: [String] = []
    private var live: Boot?
    /// The name whose VM clones the repository. Only that one's script lists before it asks for its VM.
    private var cloning: String?
    private var listed = false
    /// The folders given to a guest in the step so far, by inode: the next step must not have the same ones.
    private var sharedInodes: [String: UInt64] = [:]
    private var last: Task<Void, Never>?
    /// Looks after this Mac's disk from before a VM starts until it is deleted.
    private var watch: (id: UUID, task: Task<Void, Never>)?
    /// Until the next step begins.
    private var ended: Ended?
    private var commands: [UUID: Task<ShellResult, any Error>] = [:]
    private var closed = false

    init(spec: OutsideRunner.Spec, shares: OutsideRunnerShares, environment: any StepEnvironment, tools: Tools) {
        self.spec = spec
        self.shares = shares
        self.environment = environment
        self.tools = tools
    }

    /// Answers one request; the result is the shim's exit status.
    func perform(_ request: OutsideRunnerRequest, output: StepOutput) async throws -> Int32 {
        guard !closed else { throw CancellationError() }
        // The runner makes the next step's folders once this one's calls have returned, so nothing may be deleted then.
        _ = await ended?.cleanup.result
        do {
            return try await answer(request, output: output)
        } catch {
            // The end of the VM shows as a lost connection or a cancelled start; this is why.
            guard let ended else { throw error }
            _ = await ended.cleanup.result
            throw ended.error
        }
    }

    private func answer(_ request: OutsideRunnerRequest, output: StepOutput) async throws -> Int32 {
        switch request {
        case .list:
            // The script deletes what it is told of, so an empty answer leaves it nothing to do.
            try await forgetStep()
            listed = true
        case .pull: break
        case .clone(let name):
            try await register(name)
            if listed { cloning = name }
            listed = false
        case .set(let name): try require(name)
        case .run(let name, let wanted):
            try require(name)
            if let ended { throw ended.error }
            start(name, wanted)
        case .ip(let name): output.write(Data((try await address(of: name) + "\n").utf8), to: .stdout)
        case .stop(let name): try await remove(name)
        case .delete(let deleted):
            for name in deleted {
                try await remove(name)
                names.removeAll { $0 == name }
            }
        case .ssh(let ip, let command): return try await run(command, at: ip, output: output)
        }
        return 0
    }

    /// Ends the boot or command in progress and allows no other. The VM itself stays, for the caller to power off.
    func close() async {
        closed = true
        live?.task.cancel()
        endWatch()
        ended?.cleanup.cancel()
        await last?.value
    }

    /// Deletes the VM, for a runner that ended by itself.
    func removeEverything() async {
        do {
            try await forgetStep()
        } catch {
            Log.warn(spec.id, "removing the VM of an ended runner failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Steps

    /// A step has the VM that clones and the one that builds, or without a clone only the latter. Any other name begins
    /// the next step, also when the runner never deleted the VM of the one before.
    private func register(_ name: String) async throws {
        if !names.contains(name), names.isEmpty || names.count >= 2 || cloning == nil {
            try await forgetStep()
            try await requireFreshFolders()
        }
        if !names.contains(name) { names.append(name) }
    }

    private func forgetStep() async throws {
        names = []
        cloning = nil
        live?.task.cancel()
        live = nil
        try await enqueue { [self] in try await deleteVM() }.value
        ended = nil
    }

    /// Atlassian's runner deletes and makes its folders at both ends of a step. This is the check that it did: the same
    /// folder as before holds files of the previous guest.
    private func requireFreshFolders() async throws {
        for (name, inode) in sharedInodes where shares.inode(of: name) == inode {
            throw OutsideRunnerRequest.Refused(what: "a step that would find the '\(name)' folder of the one before")
        }
        try await tools.sweep()
        sharedInodes = [:]
    }

    private func require(_ name: String) throws {
        guard names.contains(name) else { throw OutsideRunnerRequest.Refused(what: "the unknown VM '\(name)'") }
    }

    // MARK: - The VM

    /// The runner starts `tart run` in the background and drops its output, so a failure shows up in `address`.
    private func start(_ name: String, _ wanted: [OutsideRunnerRequest.Share]) {
        live?.task.cancel()
        live = Boot(name: name, task: enqueue { [self] in try await boot(wanted) })
    }

    private func boot(_ wanted: [OutsideRunnerRequest.Share]) async throws -> Booted {
        try await deleteVM()
        try requireServed()
        try await environment.prepare()
        let mounts = try shares.mounts(wanted)
        sharedInodes.merge(mounts.inodes) { _, new in new }
        if let excess = await tools.disk.excess() {
            try Task.checkCancellation()
            throw endStep(excess)
        }
        // `close` and a newer `run` cancel this task; an environment must not start after either.
        try Task.checkCancellation()
        watchDisk()
        let (id, kind, serves) = (spec.id, environment.kind, tools.serves)
        let booted = try await environment.start(
            mounts: mounts.folders.map {
                StepMount(name: $0.name, hostPath: $0.path, guestPath: OutsideRunnerLinuxGuest.guestPath(of: $0.name))
            },
            admit: { system in try Self.admit(StepPairing(.atlassianTart, kind, system), id: id, serves: serves) })
        if booted.system == .linux { try await prepareLinux(booted) }
        return booted
    }

    /// Refuses before anything is made when no system of this environment is served.
    private func requireServed() throws {
        guard !StepSystem.allCases.contains(where: { tools.serves(StepPairing(.atlassianTart, environment.kind, $0)) })
        else { return }
        throw Self.notServed(StepPairing(.atlassianTart, environment.kind, .linux), id: spec.id)
    }

    private static func admit(_ pairing: StepPairing, id: String, serves: (StepPairing) -> Bool) throws {
        guard !serves(pairing) else { return }
        throw notServed(pairing, id: id)
    }

    /// Why a step that `strict` does not serve yet goes no further.
    static func notServed(_ pairing: StepPairing, id: String) -> TartError {
        let what =
            pairing.environment == .tartVM
            ? "the step's VM is \(pairing.system == .linux ? "Linux" : "macOS"), and kinhin runs strict Bitbucket steps in "
                + "\(pairing.system == .linux ? "Linux" : "macOS") VMs"
            : "kinhin runs strict Bitbucket steps in \(pairing.environment.displayName)s"
        return TartError.outsideRunnerUnavailable(
            vm: id, reason: "\(what) only once that has passed a live run against Bitbucket")
    }

    /// Before anything of the step runs in it, so the guest's answers are still the image's.
    private func prepareLinux(_ booted: Booted) async throws {
        let script = OutsideRunnerLinuxGuest.script(
            mounting: environment.mountCommands(for: .linux, root: "\"$shares\""))
        let result = try await environment.exec(script, in: booted, output: nil, timeout: 120)
        guard result.succeeded else {
            throw TartError.outsideRunnerUnavailable(
                vm: spec.id, reason: "preparing the Linux VM failed: \(result.failureExcerpt)")
        }
    }

    private func deleteVM(force: Bool = false) async throws {
        try await environment.destroy(force: force)
        endWatch()
        shares.returnLogs()
        try shares.discardTemporaryCopy()
    }

    private func remove(_ name: String) async throws {
        guard live?.name == name else { return }
        live?.task.cancel()
        live = nil
        try await enqueue { [self] in try await deleteVM() }.value
    }

    /// The address, once the VM can be used. `tart run` may reach this process after `tart ip`: the script starts it in
    /// the background.
    private func address(of name: String) async throws -> String {
        let deadline = ContinuousClock.now.advanced(by: .seconds(30))
        while live?.name != name {
            if let ended { throw ended.error }
            try require(name)
            guard ContinuousClock.now < deadline else {
                throw OutsideRunnerRequest.Refused(what: "the address of a VM that was not started")
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        guard let boot = live else { throw CancellationError() }
        return try await boot.task.value.address
    }

    private func run(_ command: String, at ip: String, output: StepOutput) async throws -> Int32 {
        let refused = OutsideRunnerRequest.Refused(what: "ssh to an address that is not this runner's VM")
        guard let boot = live else { throw refused }
        let booted = try await boot.task.value
        guard booted.address == ip else { throw refused }
        // As sshd would run it, in the user's login shell. The script itself comes over stdin, which the command must
        // not read. Only a macOS guest loses sight of the clone's files (`OutsideRunnerClone`).
        let script =
            booted.system == .macOS && boot.name == cloning && sharedInodes["build"] != nil
            ? OutsideRunnerClone.script(command: command)
            : "exec /bin/zsh -c \(RunnerBootstrap.shellQuote(command)) </dev/null\n"
        // Its own task, so that ending the step ends it too: a VM that is gone does not hang up.
        let environment = environment
        let id = UUID()
        let task = Task {
            try await environment.exec(script, in: booted, output: output, timeout: Self.commandTimeout)
        }
        commands[id] = task
        defer { commands[id] = nil }
        let result = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
        if let ended { throw ended.error }
        output.write(Data(result.stdout.utf8), to: .stdout)
        output.write(Data(result.stderr.utf8), to: .stderr)
        // The guest saw only "No space left on device".
        if result.exitCode != 0, let full = tools.disk.fullMessage() { output.write(Data(full.utf8), to: .stderr) }
        return result.exitCode
    }

    // MARK: - This Mac's disk

    private func watchDisk() {
        endWatch()
        let id = UUID()
        let disk = tools.disk
        let task = Task { [weak self] in
            guard let excess = await disk.firstExcess() else { return }
            await self?.endStep(excess, seenBy: id)
        }
        watch = (id, task)
    }

    private func endWatch() {
        watch?.task.cancel()
        watch = nil
    }

    /// A watch that was ended meanwhile speaks of a VM that is gone.
    private func endStep(_ excess: OutsideRunnerDiskLimit.Excess, seenBy id: UUID) {
        guard watch?.id == id, !closed else { return }
        guard live == nil else {
            _ = endStep(excess)
            return
        }
        // The step is over and its VM is being deleted. The runner has its files, and may be making the next step's.
        Log.warn(spec.id, "while the step's VM is deleted: \(excess.message)")
        endWatch()
        _ = enqueue { [self] in try await deleteVMStubbornly() }
    }

    /// Ends the step: its commands, its VM and its files. The result is what its calls fail with.
    private func endStep(_ excess: OutsideRunnerDiskLimit.Excess) -> TartError {
        Log.error(spec.id, "stopping the step: \(excess.message)")
        endWatch()
        live?.task.cancel()
        live = nil
        commands.values.forEach { $0.cancel() }
        let error = TartError.outsideRunnerUnavailable(vm: spec.id, reason: "stopped, because \(excess.message)")
        ended = Ended(error: error, cleanup: enqueue { [self] in try await discardStep() })
        return error
    }

    private func discardStep() async throws {
        do {
            try await deleteVMStubbornly()
            try shares.discardStepFolders()
        } catch {
            if !closed { Log.error(spec.id, "cleaning up the stopped step failed: \(error.localizedDescription)") }
            throw error
        }
    }

    /// Nothing watches this VM any more, so one failure must not leave it running. A guest that gets time to shut down
    /// can use it to go on writing.
    private func deleteVMStubbornly() async throws {
        for _ in 1..<5 {
            do { return try await deleteVM(force: true) } catch {
                try Task.checkCancellation()
                Log.warn(spec.id, "deleting the stopped step's VM failed; trying again: \(error.localizedDescription)")
            }
            try await Task.sleep(for: tools.interval)
        }
        try await deleteVM(force: true)
    }

    /// Runs `work` after everything queued before it has ended, cancelled or not.
    private func enqueue<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) -> Task<T, any Error> {
        let before = last
        let closed = self.closed
        let task = Task<T, any Error> {
            await before?.value
            try Task.checkCancellation()
            guard !closed else { throw CancellationError() }
            return try await work()
        }
        last = Task { _ = await task.result }
        return task
    }
}
