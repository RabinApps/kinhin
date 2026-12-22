import Foundation

/// A step's environment as a Tart VM: cloned from the instance's image, sized, booted behind Softnet's sealed network,
/// reached over SSH with a host key learnt through the guest agent, deleted afterwards. macOS or Linux, as the image is.
struct TartStepEnvironment: StepEnvironment {
    /// The one virtiofs tag Tart gives all of a VM's shares; each is a folder below it.
    static let shareTag = "com.apple.virtio-fs.automount"
    /// Where macOS mounts Tart's shares by itself. A Linux guest mounts them there too (`mountCommands`), so a Tart VM
    /// can place mounts only directly below it.
    static let shareRoot = "/Volumes/My Shared Files"

    let id: String
    let image: String
    let cpu: Int
    let memoryMB: Int
    let diskGB: Int?
    let bootTimeout: Int
    var tart: any TartControlling
    /// An executor for one command; what the command prints goes to `output` as it comes.
    var ssh: @Sendable (_ output: (any StepOutput)?) -> any SSHExecuting
    /// How long an image may be away: the daemon replaces one by deleting and cloning, in another process than this.
    var imageWindow: Duration = .seconds(120)
    var sshWindow: Duration = .seconds(120)
    var interval: Duration = .seconds(1)

    var kind: StepEnvironmentKind { .tartVM }

    init(
        id: String, image: String, cpu: Int, memoryMB: Int, diskGB: Int?, bootTimeout: Int, tart: any TartControlling,
        ssh: @escaping @Sendable ((any StepOutput)?) -> any SSHExecuting
    ) {
        self.id = id
        self.image = image
        self.cpu = cpu
        self.memoryMB = memoryMB
        self.diskGB = diskGB
        self.bootTimeout = bootTimeout
        self.tart = tart
        self.ssh = ssh
        ssh(nil).requireHostKeyPin(vm: id)
    }

    func prepare() async throws {
        try await waitForImage()
        try Task.checkCancellation()
        Log.info(id, "cloning from \(image)")
        try await tart.clone(source: image, to: id)
        try await tart.set(name: id, cpu: cpu, memoryMB: memoryMB)
        let (bootTimeout, diskGB) = (bootTimeout, diskGB)
        try await TartRuntime(tart: tart, bootTimeout: { bootTimeout }, diskGB: { diskGB }).growDiskIfNeeded(id: id)
    }

    func start(mounts: [StepMount], admit: @Sendable (StepSystem) throws -> Void) async throws -> StepEnvironmentHandle
    {
        let specs = try mounts.map { mount in
            guard mount.guestPath == "\(Self.shareRoot)/\(mount.name)" else {
                throw OutsideRunnerRequest.Refused(what: "a Tart share at '\(mount.guestPath.prefix(200))'")
            }
            return "\(mount.name):\(mount.hostPath)"
        }
        try await tart.run(name: id, mounts: specs, network: .sealed)
        let timeout = TimeInterval(bootTimeout)
        let ip = try await tart.ip(of: id, timeout: timeout)
        let ssh = ssh(nil)
        try await GuestHostKeyPinning.pin(
            vm: id, tart: tart, ssh: ssh, softnet: true, window: min(GuestHostKeyPinning.defaultWindow, timeout),
            interval: interval, required: true)
        let system = StepSystem(uname: try await waitForSSH(ssh, ip: ip)) ?? .macOS
        try admit(system)
        return StepEnvironmentHandle(address: ip, system: system)
    }

    func mountCommands(for system: StepSystem, root: String) -> String {
        guard system == .linux else { return "" }
        return """
            sudo -n mkdir -p \(root) </dev/null \\
              && sudo -n mount -t virtiofs \(Self.shareTag) \(root) </dev/null \\
              || failed "mounting the step's folders in the VM failed"

            """
    }

    func exec(
        _ script: String, in environment: StepEnvironmentHandle, output: (any StepOutput)?, timeout: TimeInterval
    ) async throws -> ShellResult {
        try await ssh(output).execPinned(
            vm: id, user: "admin", ip: environment.address, script: script, shell: .plain, timeout: timeout)
    }

    func destroy(force: Bool) async throws {
        await ssh(nil).forgetHostKey(vm: id)
        try await TartRuntime.removeVM(id, tart: tart, force: force)
    }

    /// A registry reference is pulled by the clone.
    private func waitForImage() async throws {
        guard !image.contains("/") else { return }
        try await ImageSwapGate.shared.waitUntilClear(image)
        let deadline = ContinuousClock.now.advanced(by: imageWindow)
        while try await !tart.list().contains(where: { $0.name == image }) {
            guard ContinuousClock.now < deadline else {
                throw TartError.outsideRunnerUnavailable(vm: id, reason: "there is no image '\(image)'")
            }
            try await Task.sleep(for: interval)
        }
    }

    /// An address is known well before sshd answers. The result is what the guest says its system is.
    private func waitForSSH(_ ssh: any SSHExecuting, ip: String) async throws -> String {
        let deadline = ContinuousClock.now.advanced(by: sshWindow)
        while true {
            let result = try await ssh.execPinned(
                vm: id, user: "admin", ip: ip, script: "uname -s\n", shell: .plain, timeout: 20)
            if result.succeeded { return result.stdout }
            guard ContinuousClock.now < deadline else {
                throw TartError.commandFailed(what: "ssh to \(id)", stderr: result.failureExcerpt)
            }
            try await Task.sleep(for: interval)
        }
    }
}
