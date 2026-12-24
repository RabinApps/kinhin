import Foundation

extension KinhinConfig {
    /// Docker runtime settings. `max_slots` bounds the container slots this
    /// fleet may run (capacity is also bounded by the host budget partition
    /// like every other runtime).
    public struct DockerForgeConfig: Sendable, Equatable {
        /// Defaults for omitted `docker.cpus` / `memory_gb` / `max_slots` (shared by the initializer and the loader).
        public static let defaultCPUs = 2
        public static let defaultMemoryGB = 4
        public static let defaultMaxSlots = 8

        /// Linux OCI image baked with the runner agents (kinhin image
        /// prepare --docker).
        public var image: String
        /// vCPUs per runner container.
        public var cpus: Int
        /// RAM (GB) per runner container.
        public var memoryGB: Int
        /// Hard upper bound on concurrent container slots.
        public var maxSlots: Int
        /// Image `kinhin image prepare --docker` bakes on top of; nil uses
        /// `LinuxBaseImage.defaultReference`. Debian/Ubuntu-based images only.
        public var baseImage: String?
        /// Host path of a script `kinhin image prepare --docker` runs as root in the image after the agents install
        /// (`docker.provision_script`); nil = none. Separate from the top-level `provision_script` (macOS VM).
        public var provisionScript: String?
        /// What is baked into the Docker image (`docker.toolchains`); nil = none.
        public var toolchains: KinhinConfig.ToolchainsConfig?
        /// Container architecture. `linux/amd64` runs under emulation on
        /// Apple Silicon (see `LinuxPlatform.emulationNotice`).
        public var platform: LinuxPlatform
        /// `docker.runtime_sandbox`: the user-space kernel a `strict` container runs under; nil = the host kernel.
        public var runtimeSandbox: ContainerSandbox?

        public init(
            image: String, cpus: Int = defaultCPUs, memoryGB: Int = defaultMemoryGB, maxSlots: Int = defaultMaxSlots,
            baseImage: String? = nil,
            platform: LinuxPlatform = .native, fleetLabels: Bool? = nil, minIdle: Int = 0, enabled: Bool = true,
            provisionScript: String? = nil, toolchains: KinhinConfig.ToolchainsConfig? = nil,
            runtimeSandbox: ContainerSandbox? = nil, diskGB: Int? = nil
        ) {
            self.runtimeSandbox = runtimeSandbox
            self.diskGB = diskGB
            self.provisionScript = provisionScript
            self.toolchains = toolchains
            self.enabled = enabled
            self.image = image
            self.cpus = cpus
            self.memoryGB = memoryGB
            self.maxSlots = maxSlots
            self.baseImage = baseImage
            self.platform = platform
            self.fleetLabels = fleetLabels
            self.minIdle = minIdle
        }

        /// How the pool builds its base labels. nil/true (default): inherit the fleet `labels:`,
        /// with the `macos` OS label stripped (these guests run Linux). false: replace — the pool's
        /// labels come from the "kinhin-docker" marker (and the platform's arm64/x64) alone.
        public var fleetLabels: Bool?

        /// Registered, idle runners this pool keeps at all times (`docker.min_idle`); a busy runner does not
        /// count. 0 = off.
        public var minIdle: Int

        /// What the steps of a `strict` Bitbucket runner kept outside its containers may write to their folders on
        /// this Linux host (`docker.disk_gb`); nil = the default per-instance disk. Sizes nothing else.
        public var diskGB: Int?

        /// `docker.enabled` (default true). false keeps the settings but takes the Docker pool out of routing,
        /// scheduling and the Fleet page; running instances drain.
        public var enabled: Bool

        enum CodingKeys: String, CodingKey {
            case enabled, image, cpus, platform, toolchains
            case memoryGB = "memory_gb"
            case maxSlots = "max_slots"
            case baseImage = "base_image"
            case fleetLabels = "fleet_labels"
            case minIdle = "min_idle"
            case runtimeSandbox = "runtime_sandbox"
            case diskGB = "disk_gb"
        }
    }
}
