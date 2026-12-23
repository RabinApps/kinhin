import Foundation

/// A lane whose kinhin runs inside a `LinuxHostVM`, as on a Linux host: the forge is real, the daemon, the runner's
/// helper and each step's Docker container are in the VM, and the suite on this Mac drives them over SSH.
///
/// It mirrors `Lane` (its `Sandbox` is a support directory in the VM, its runtime is Docker) and is Bitbucket-only for
/// now: the other forges this suite starts run in containers on this Mac, which the VM's `strict` firewall cannot
/// reach. Use `LinuxHostLane.with`, which always tears the lane down and deletes the VM.
///
/// Secrets follow the `Sandbox` rule: the forge token reaches kinhin as `KINHIN_TOKEN_<ACCOUNT>` (a debug-build feature),
/// written to the remote shell's stdin and read into its environment there, so it is never in an argument, a script,
/// a log or a file.
public final class LinuxHostLane: @unchecked Sendable {
    public let fixture: any ForgeFixture
    public let vm: LinuxHostVM
    /// The step image in the VM's Docker.
    public let image: String
    /// The lane's `KINHIN_SUPPORT_DIR` in the VM.
    public let supportDirectory: String
    /// Where the steps run, for their labels.
    public let runtime = RuntimeKind.docker
    public let options: Options
    private let binDirectory: String
    private var daemonStarted = false
    private var tornDown = false

    public struct Options: Sendable {
        public var minRunners = 1
        public var maxRunners = 1
        /// Disk (GB) for the folders a step shares with the runner (`docker.disk_gb`).
        public var diskGB = 2
        /// `reserve.disk_gb`: the free space the helper keeps on the VM's disk.
        public var reserveDiskGB = 10
        public var extraConfig = "isolation: strict"
        /// Skip starting the daemon (the scenario starts it itself, after `kinhin setup repair host-agent`).
        public var startDaemon = false
        /// Extra variables for every kinhin the lane runs. The trial switch is on until a live run passes.
        public var environment: [String: String] = ["KINHIN_TRIAL_BITBUCKET_DOCKER": "1"]
        public init() {}
    }

    /// The step image the setup script bakes; the lane bakes it again only when it is missing.
    public static var stepImage: String { E2E.flag("KINHIN_E2E_LINUX_HOST_IMAGE") ?? "kinhin-e2e-bitbucket" }

    init(fixture: any ForgeFixture, vm: LinuxHostVM, image: String, id: String, options: Options) {
        self.fixture = fixture
        self.vm = vm
        self.image = image
        self.options = options
        supportDirectory = "\(vm.home)/\(E2E.namePrefix)-\(id)"
        binDirectory = "\(vm.home)/\(E2E.namePrefix)-bin"
    }

    /// Boots a VM, installs this checkout's Linux kinhin in it, writes the config and (by default) starts the daemon.
    public static func start(forge: ForgeKind, options: Options = Options()) async throws -> LinuxHostLane {
        guard LinuxHostVM.isAvailable else { throw E2EError.unavailable(LinuxHostVM.unavailableReason) }
        guard forge == .bitbucket else {
            throw E2EError.unavailable("the Linux host lane runs Bitbucket only; \(forge) is not wired in")
        }
        let fixture = try BitbucketFixture()
        try await fixture.start()
        var vm: LinuxHostVM?
        do {
            let id = E2E.randomID()
            let booted = try await LinuxHostVM(id: id)
            vm = booted
            let lane = LinuxHostLane(fixture: fixture, vm: booted, image: stepImage, id: id, options: options)
            try await lane.install()
            if options.startDaemon { try await lane.startDaemon() }
            return lane
        } catch {
            await vm?.stop()
            do {
                try await fixture.stop()
            } catch let cleanup {
                throw E2EError.failed("\(error)\n--- cleanup failed ---\n\(cleanup)")
            }
            throw error
        }
    }

    /// Runs `body` in a fresh lane and always tears it down. A failure carries the tail of kinhin's own log.
    public static func with<T>(
        forge: ForgeKind, options: Options = Options(), _ body: (LinuxHostLane) async throws -> T
    ) async throws -> T {
        let lane = try await start(forge: forge, options: options)
        let value: T
        do {
            value = try await body(lane)
        } catch {
            var message = "\(error)\n--- kinhin log in \(lane.vm.name) (tail) ---\n\(await lane.logTail())"
            do {
                try await lane.tearDown()
            } catch let cleanup {
                message += "\n--- cleanup failed ---\n\(cleanup)"
            }
            throw E2EError.failed(message)
        }
        try await lane.tearDown()
        return value
    }

    private func install() async throws {
        let made = try await vm.run(
            "umask 077 && mkdir -p \(LinuxHostVM.quote(binDirectory)) \(LinuxHostVM.quote(supportDirectory))")
        guard made.ok else { throw E2EError.failed("making the lane's folders failed: \(made.output)") }
        let binary = "\(binDirectory)/kinhin"
        try await vm.copy(LinuxHostVM.binary, to: binary)
        let version = try await vm.run("chmod 700 \(LinuxHostVM.quote(binary)) && \(LinuxHostVM.quote(binary)) version")
        guard version.ok else { throw E2EError.failed("the Linux kinhin does not start in the VM: \(version.output)") }
        print("[linux-host] \(vm.name) at \(vm.address): \(version.trimmedStdout)")
        try await ensureImage()
        let account = await fixture.account
        try await writeFile("config.yaml", Self.configYAML(account: account, image: image, options: options))
    }

    /// Bakes the step image when the base VM has none (or an older setup named it differently).
    private func ensureImage() async throws {
        if try await vm.run("docker image inspect \(LinuxHostVM.quote(image)) >/dev/null 2>&1").ok { return }
        print("[linux-host] baking \(image) in \(vm.name)")
        let account = await fixture.account
        let bake = "\(supportDirectory)/bake"
        let made = try await vm.run("umask 077 && mkdir -p \(LinuxHostVM.quote(bake))")
        guard made.ok else { throw E2EError.failed("\(made.output)") }
        var config = FleetConfig(accounts: [account], runtime: .docker, image: image)
        config.minRunners = 0
        try await writeFile("bake/config.yaml", config.yaml())
        // `image prepare` installs a forge's agent only when a token is stored; a placeholder is enough to download it.
        let baked = try await vm.run(
            Self.environmentScript(
                supportDirectory: bake, binDirectory: binDirectory, tokenVariable: tokenVariable(account),
                environment: [:])
                + "\n\"$KINHIN_BIN\" image prepare --docker --target \(LinuxHostVM.quote(image))\nstatus=$?\n"
                + "rm -rf \(LinuxHostVM.quote(bake))\nexit $status",
            stdin: "e2e-placeholder-token\n", timeout: 2400)
        guard baked.ok else { throw E2EError.failed("image prepare --docker failed:\n\(baked.output.suffix(2000))") }
    }

    private func tokenVariable(_ account: FleetConfig.Account) -> String { Sandbox.tokenVariable(for: account.name) }

    /// Writes `content` to `name` under the support directory, owner-only. The content travels on stdin.
    public func writeFile(_ name: String, _ content: String) async throws {
        let path = LinuxHostVM.quote("\(supportDirectory)/\(name)")
        let written = try await vm.run("umask 077 && cat > \(path)", stdin: content)
        guard written.ok else { throw E2EError.failed("writing \(name) in the VM failed: \(written.output)") }
    }

    /// Runs the CLI in the VM with the lane's environment.
    @discardableResult
    public func kinhin(_ arguments: [String], timeout: TimeInterval = 120) async throws -> ProcessResult {
        let account = await fixture.account
        let script =
            Self.environmentScript(
                supportDirectory: supportDirectory, binDirectory: binDirectory,
                tokenVariable: tokenVariable(account), environment: options.environment)
            + "\nexec \"$KINHIN_BIN\" " + arguments.map(LinuxHostVM.quote).joined(separator: " ")
        return try await vm.run(script, stdin: await fixture.token + "\n", timeout: timeout)
    }

    /// Starts `kinhin daemon` in the VM, detached from the SSH session, and waits until it answers.
    public func startDaemon() async throws {
        let account = await fixture.account
        let support = LinuxHostVM.quote(supportDirectory)
        let script =
            Self.environmentScript(
                supportDirectory: supportDirectory, binDirectory: binDirectory,
                tokenVariable: tokenVariable(account), environment: options.environment)
            + "\nsetsid nohup \"$KINHIN_BIN\" daemon > \(support)/daemon.out 2>&1 < /dev/null &\n"
            + "echo $! > \(support)/daemon.pid"
        let started = try await vm.run(script, stdin: await fixture.token + "\n", timeout: 60)
        guard started.ok else { throw E2EError.failed("the daemon did not start: \(started.output)") }
        daemonStarted = true
        try await eventually("the daemon in \(vm.name) to answer", timeout: 90, interval: 2) {
            try await self.kinhin(["status", "--json"], timeout: 20).ok ? true : nil
        }
    }

    public var daemonIsRunning: Bool {
        get async {
            let pid = LinuxHostVM.quote("\(supportDirectory)/daemon.pid")
            return (try? await vm.run("kill -0 \"$(cat \(pid))\"", timeout: 30).ok) ?? false
        }
    }

    /// Everything kinhin logged in the VM.
    public func log() async -> String {
        let path = LinuxHostVM.quote("\(supportDirectory)/logs/kinhin.log")
        return (try? await vm.run("cat \(path) 2>/dev/null", timeout: 60))?.stdout ?? ""
    }

    public func logTail(_ lines: Int = 40) async -> String {
        await log().split(separator: "\n").suffix(lines).joined(separator: "\n")
    }

    /// Whether `needle` is in any file of the support directory. It travels on stdin (`grep -f -`), never as an argument.
    public func supportDirectoryContains(_ needle: String) async throws -> Bool {
        let support = LinuxHostVM.quote(supportDirectory)
        let found = try await vm.run(
            "sudo -n grep -rlsF -f - \(support) | head -5", stdin: needle + "\n", timeout: 300)
        return !found.trimmedStdout.isEmpty
    }

    /// Runs a script as a job and returns the proof the job wrote to the forge.
    public func runJob(name: String = "e2e", extraStep: String = "", timeout: TimeInterval = 900) async throws -> (
        nonce: String, proof: String
    ) {
        let nonce = E2E.randomID() + E2E.randomID()
        try await fixture.pushWorkflow(
            name: name, runtime: runtime, nonce: nonce, script: fixture.proofScript(extra: extraStep))
        let proof = try await fixture.awaitProof(nonce: nonce, timeout: timeout)
        return (nonce, proof)
    }

    /// Stops the daemon and the helpers, deregisters what kinhin left on the forge and deletes the VM. Idempotent.
    /// `KINHIN_E2E_KEEP=1` keeps the VM running for a look; `scripts/e2e-sweep.sh` deletes it later.
    public func tearDown() async throws {
        guard !tornDown else { return }
        tornDown = true
        if daemonStarted { _ = try? await kinhin(["stop"], timeout: 90) }
        let pattern = LinuxHostVM.quote("__outside-runner .*/\(E2E.namePrefix)-")
        let pid = LinuxHostVM.quote("\(supportDirectory)/daemon.pid")
        _ = try? await vm.run(
            """
            kill "$(cat \(pid) 2>/dev/null)" 2>/dev/null
            pkill -f \(pattern)
            systemctl --user stop 'kinhin-outside-*' 2>/dev/null
            sleep 2
            pkill -9 -f \(pattern)
            true
            """, timeout: 120)
        let log = await log()
        var cleanup: Error?
        if let remote = fixture as? any RemoteFixture {
            // A daemon that was killed or timed out leaves its runners registered.
            for name in Instances.named(in: log) { await remote.adopt(remote.entry("runner", name)) }
        }
        do {
            try await fixture.stop()
        } catch {
            cleanup = error
        }
        if E2E.flag("KINHIN_E2E_KEEP") == nil {
            await vm.stop()
        } else {
            print("[linux-host] kept \(vm.name) at \(vm.address), support directory \(supportDirectory)")
        }
        if let cleanup { throw cleanup }
    }

    /// The shell lines that set up kinhin's environment in the VM. The token is read from stdin into the environment;
    /// it is never part of the script. `KINHIN_BIN` names the binary.
    public static func environmentScript(
        supportDirectory: String, binDirectory: String, tokenVariable: String, environment: [String: String]
    ) -> String {
        var lines = [
            "IFS= read -r ke2e_token || true",
            "export \(tokenVariable)=\"$ke2e_token\"",
            "unset ke2e_token",
            "export KINHIN_BIN=\(LinuxHostVM.quote("\(binDirectory)/kinhin"))",
            "export KINHIN_SUPPORT_DIR=\(LinuxHostVM.quote(supportDirectory))",
            "export KINHIN_TOKEN_STORE=env",
            // Mint and adopt only `ke2ed-*` instances, as on the Mac (`Sandbox.environment`).
            "export KINHIN_INSTANCE_PREFIX=\(LinuxHostVM.quote(Instances.ownPrefix))",
            "export PATH=\(LinuxHostVM.quote(binDirectory)):\"$PATH\"",
        ]
        for (key, value) in environment.sorted(by: { $0.key < $1.key }) {
            lines.append("export \(key)=\(LinuxHostVM.quote(value))")
        }
        return lines.joined(separator: "\n")
    }

    /// The fleet config: one account, Docker as the only runtime, `strict`, and a small disk for the step's folders so a
    /// test can fill it.
    public static func configYAML(account: FleetConfig.Account, image: String, options: Options) -> String {
        var lines = [
            "version: 1", "accounts:", "  - name: \(account.name)", "    forge: \(account.forge)",
            "    scope: \"\(account.scope)\"",
        ]
        if let instance = account.instance { lines.append("    instance: \"\(instance)\"") }
        lines += [
            "min_runners: \(options.minRunners)", "max_runners: \(options.maxRunners)", "poll_interval: 5",
            "labels: [\(RuntimeKind.docker.fleetLabels.map { "\"\($0)\"" }.joined(separator: ", "))]",
            "reserve:", "  cpu: 1", "  memory_gb: 1", "  disk_gb: \(options.reserveDiskGB)",
            "runtimes:", "  default: docker",
            "docker:", "  image: \"\(image)\"", "  base_image: \"ubuntu:24.04\"", "  cpus: 2", "  memory_gb: 2",
            "  max_slots: \(max(1, options.maxRunners))", "  disk_gb: \(options.diskGB)",
        ]
        if !options.extraConfig.isEmpty { lines.append(options.extraConfig) }
        return lines.joined(separator: "\n") + "\n"
    }
}
