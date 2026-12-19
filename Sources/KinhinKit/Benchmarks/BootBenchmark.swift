import Foundation

/// The Boot suite: how long each runtime takes from nothing to a guest that
/// runs a command, so one report answers "which runtime boots fastest here".
/// Tart is timed phase by phase exactly as `FleetLifecycle` walks them.
enum BootBenchmark {
    /// One row per runtime. `unavailable` holds the reason a runtime cannot run on this Mac.
    static func run(_ ctx: BenchmarkContext, runtime id: RuntimeID, unavailable: String?) async throws
        -> [BenchmarkSuiteResult]
    {
        if let unavailable { return [.skipped("boot", runtime: id, reason: unavailable)] }
        switch id {
        case .tart: return [try await bootTart(ctx)]
        case .appleContainer: return [try await bootContainer(ctx, id, platform: nil)]
        case .docker:
            var results = [try await bootContainer(ctx, id, platform: nil)]
            if ctx.options.intensity == .thorough { results.append(try await bootDockerEmulated(ctx)) }
            return results
        case .host: return [try await bootHost(ctx)]
        }
    }

    // MARK: - Tart

    private static func bootTart(_ ctx: BenchmarkContext) async throws -> BenchmarkSuiteResult {
        let env = ctx.env
        guard let runtime = env.makeRuntime(.tart, nil) else {
            return .skipped("boot", runtime: .tart, reason: "tart is not supported on this build")
        }
        var clone: [Double] = [], bootToIP: [Double] = [], sshReady: [Double] = [], total: [Double] = []
        var warmStop: [Double] = [], warmBoot: [Double] = []
        return try await ctx.suite("boot", runtime: .tart, platform: nil) { steps in
            for iteration in 1...ctx.profile.iterations {
                let name = BenchmarkNaming.instanceName(runShort: ctx.runShort, index: ctx.tracker.nextIndex())
                ctx.tracker.track(name: name, runtime: runtime)
                ctx.sink.set(step: "iteration \(iteration)/\(ctx.profile.iterations)")

                try Task.checkCancellation()
                let cloned = try await BenchmarkContext.measure {
                    try await env.tart.clone(source: env.config.image, to: name)
                }
                let booted = try await BenchmarkContext.measure { () -> String in
                    try await env.tart.run(name: name)
                    return try await env.tart.ip(of: name, timeout: ctx.bootTimeout)
                }
                let ip = booted.value
                let ready = try await BenchmarkContext.measure {
                    try await GuestHostKeyPinning.pin(
                        vm: name, tart: env.tart, ssh: env.ssh, softnet: env.tart.bootsWithSoftnet,
                        window: min(GuestHostKeyPinning.defaultWindow, ctx.bootTimeout), interval: .seconds(2))
                    try await awaitSSH(ctx, vm: name, ip: ip)
                }
                try Task.checkCancellation()
                clone.append(cloned.ms)
                bootToIP.append(booted.ms)
                sshReady.append(ready.ms)
                total.append(cloned.ms + booted.ms + ready.ms)

                // Warm boot: the same VM, stopped and started again (its host key is already pinned).
                ctx.sink.set(step: "warm boot \(iteration)/\(ctx.profile.iterations)")
                let stopped = try await BenchmarkContext.measure { try await env.tart.stop(name: name) }
                let restarted = try await BenchmarkContext.measure {
                    try await env.tart.run(name: name)
                    let address = try await env.tart.ip(of: name, timeout: ctx.bootTimeout)
                    try await awaitSSH(ctx, vm: name, ip: address)
                }
                warmStop.append(stopped.ms)
                warmBoot.append(restarted.ms)
                await ctx.tracker.release(name: name)
            }
            steps = [
                .summarizing("clone", milliseconds: clone),
                .summarizing("boot-to-IP", milliseconds: bootToIP),
                .summarizing("IP-to-SSH-ready", milliseconds: sshReady),
                .summarizing("cold-boot-total", milliseconds: total),
                .summarizing("warm-stop", milliseconds: warmStop),
                .summarizing("warm-boot", milliseconds: warmBoot, note: "stop → start → SSH-ready"),
            ]
        }
    }

    /// Waits for sshd to accept connections, then for one command to exit 0.
    private static func awaitSSH(_ ctx: BenchmarkContext, vm: String, ip: String) async throws {
        let started = Date()
        let deadline = started.addingTimeInterval(max(ctx.bootTimeout, 30))
        // As in registration, a probe that has never seen the port open (blocked by Local
        // Network privacy) must not gate ssh past a short grace; one that has keeps gating.
        let probeDeadline = min(deadline, started.addingTimeInterval(TartRuntime.defaultSSHProbeGrace))
        var probeSawOpen = false
        while true {
            try Task.checkCancellation()
            let portOpen = await ctx.env.ssh.isSSHPortOpen(ip: ip)
            if portOpen { probeSawOpen = true }
            if !portOpen, Date() < (probeSawOpen ? deadline : probeDeadline) {
                try await Task.sleep(for: ctx.env.probeInterval)
                continue
            }
            let result = try await ctx.env.ssh.exec(vm: vm, user: "admin", ip: ip, script: "true", timeout: 60)
            if result.succeeded { return }
            guard TartRuntime.sshNotListeningYet(result.stderr), Date() < deadline else {
                throw BenchmarkError.stepFailed(step: "IP-to-SSH-ready", detail: result.failureExcerpt)
            }
            try await Task.sleep(for: ctx.env.probeInterval)
        }
    }

    // MARK: - Containers

    private static func bootContainer(_ ctx: BenchmarkContext, _ id: RuntimeID, platform: LinuxPlatform?)
        async throws -> BenchmarkSuiteResult
    {
        guard let runtime = ctx.env.makeRuntime(id, platform) else {
            return .skipped("boot", runtime: id, reason: "\(id.rawValue) is not supported on this build")
        }
        let resolved = platform ?? nativePass(ctx, id)
        var start: [Double] = [], execReady: [Double] = [], total: [Double] = []
        let notes = resolved.isEmulated ? ["emulated"] : []
        return try await ctx.suite("boot", runtime: id, platform: resolved.rawValue, notes: notes) { steps in
            for iteration in 1...ctx.profile.iterations {
                let name = BenchmarkNaming.instanceName(runShort: ctx.runShort, index: ctx.tracker.nextIndex())
                ctx.tracker.track(name: name, runtime: runtime)
                ctx.sink.set(step: "iteration \(iteration)/\(ctx.profile.iterations)")
                let started = try await BenchmarkContext.measure {
                    try await runtime.provision(id: name, route: ctx.route(for: id))
                }
                let ready = try await BenchmarkContext.measure {
                    let address = try await runtime.awaitReady(id: name, timeout: ctx.bootTimeout)
                    let first = try await runtime.execRegistration(name, ip: address, "true", timeout: 120)
                    guard first.succeeded else {
                        throw BenchmarkError.stepFailed(step: "exec-ready", detail: first.failureExcerpt)
                    }
                }
                start.append(started.ms)
                execReady.append(ready.ms)
                total.append(started.ms + ready.ms)
                await ctx.tracker.release(name: name)
            }
            steps = [
                .summarizing("start", milliseconds: start, note: "create + start"),
                .summarizing("exec-ready", milliseconds: execReady, note: "running → first exec exits 0"),
                .summarizing("boot-total", milliseconds: total),
            ]
        }
    }

    /// The platform a container runtime's native pass runs when it is not named: the platform production starts it
    /// with (Docker's section, Apple container's default pool), else the host's native one.
    private static func nativePass(_ ctx: BenchmarkContext, _ id: RuntimeID) -> LinuxPlatform {
        switch id {
        case .docker: return ctx.env.config.docker?.platform ?? .native
        case .appleContainer: return ctx.env.config.container?.defaultPool.platform ?? .native
        default: return .native
        }
    }

    /// The platform the emulation pass runs: the one this host does not run natively (`linux/amd64` on Apple
    /// Silicon, under Rosetta; `linux/arm64` on an amd64 host).
    static var emulatedPlatform: LinuxPlatform { LinuxPlatform.native == .amd64 ? .arm64 : .amd64 }

    /// The documented speed trap: the same image under emulation, when one is on this host.
    private static func bootDockerEmulated(_ ctx: BenchmarkContext) async throws -> BenchmarkSuiteResult {
        let image = ctx.env.image(for: .docker)
        let emulated = emulatedPlatform
        guard ctx.env.config.docker?.platform != emulated else {
            return .skipped("boot", runtime: .docker, reason: "the configured platform already is \(emulated.rawValue)")
        }
        guard await ctx.env.dockerImageArchitecture(image) == emulated.dockerArchitecture else {
            return BenchmarkSuiteResult(
                name: "boot", runtime: RuntimeID.docker.rawValue, platform: emulated.rawValue, status: .skipped,
                skipReason: "no \(emulated.rawValue) image '\(image)' on this \(HostPlatform.noun) (emulation pass)")
        }
        return try await bootContainer(ctx, .docker, platform: emulated)
    }

    // MARK: - Host

    private static func bootHost(_ ctx: BenchmarkContext) async throws -> BenchmarkSuiteResult {
        guard let runtime = ctx.env.makeRuntime(.host, nil) else {
            return .skipped("boot", runtime: .host, reason: "the host runtime is not supported on this build")
        }
        var spawn: [Double] = [], ready: [Double] = []
        return try await ctx.suite("boot", runtime: .host, platform: "macOS", notes: ["unisolated"]) { steps in
            for iteration in 1...ctx.profile.iterations {
                let name = BenchmarkNaming.instanceName(runShort: ctx.runShort, index: ctx.tracker.nextIndex())
                ctx.tracker.track(name: name, runtime: runtime)
                ctx.sink.set(step: "iteration \(iteration)/\(ctx.profile.iterations)")
                let spawned = try await BenchmarkContext.measure {
                    try await runtime.provision(id: name, route: ctx.route(for: .host))
                }
                let first = try await BenchmarkContext.measure { () -> ShellResult in
                    let address = try await runtime.awaitReady(id: name, timeout: ctx.bootTimeout)
                    return try await runtime.execRegistration(
                        name, ip: address,
                        "cd \(BenchmarkScripts.quote(Paths.appSupport.appendingPathComponent("host-instances/\(name)").path)) && true",
                        timeout: 120)
                }
                guard first.value.succeeded else {
                    throw BenchmarkError.stepFailed(step: "ready", detail: first.value.failureExcerpt)
                }
                spawn.append(spawned.ms)
                ready.append(first.ms)
                await ctx.tracker.release(name: name)
            }
            steps = [
                .summarizing("spawn", milliseconds: spawn, note: "work directory ready (no VM)"),
                .summarizing("ready", milliseconds: ready, note: "first exec in the scratch work directory"),
            ]
        }
    }
}
