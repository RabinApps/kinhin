import Foundation

/// Decode target mirroring KinhinConfig but with all fields optional so we
/// can produce precise validation errors instead of opaque decode failures.
/// Public because the toolchains validation entry (`parseToolchains`) takes
/// a `PartialToolchains` — the CLI's flag overrides reuse the same rules.
public struct PartialConfig: Decodable {
    /// Removed keys: decoded only so the loader can reject them with a
    /// pointer to the accounts: replacement instead of a silent ignore.
    /// Schema version of the file (absent = 1). See `ConfigLoader.currentVersion`.
    var version: Int?
    var repo: String?
    var gitea: PartialGitea?
    var forgejo: PartialGitea?
    var labels: [String]?
    var minRunners: Int?
    var maxRunners: Int?
    var warmPool: Int?
    var warmMaxAgeMinutes: Int?
    var runnersPerVM: Int?
    var isolation: String?
    var pollInterval: Int?
    var autoResume: Bool?
    var tokenTTL: Int?
    var vm: PartialVM?
    var image: String?
    /// Base VM image a prepare starts from (curated tart reference or a
    /// local VM name); nil = the default macOS base.
    var baseImage: String?
    var images: [PartialImage]?
    var imageLabels: [String]?
    var imageMinIdle: Int?
    var vmBootTimeout: Int?
    var diskGB: Int?
    var tartPath: String?
    var tartSoftnet: Bool?
    var runnerUserSudo: Bool?
    var reserve: PartialReserve?
    var container: PartialContainer?
    var docker: PartialDocker?
    var runtimes: PartialRuntimes?
    var provisionScript: String?
    /// What `image prepare` installs into the default `image:`.
    var toolchains: PartialToolchains?
    var toolchainCache: PartialCachePolicy?
    /// Bound on Tart's own OCI pull cache (`tart_cache:`); nil keeps Tart's cache as it is.
    var tartCache: PartialTartCache?
    var maxProjectImages: Int?
    var projects: [PartialProject]?
    var accounts: [PartialAccount]?
    var healing: PartialHealing?
    var telemetry: PartialTelemetry?
    var alerts: PartialAlerts?
    var imageUpdates: PartialImageUpdates?
    var tasks: [PartialTask]?
    var placement: PartialPlacement?
    var tartHome: String?
    var containerAppRoot: String?
    var registryCachePath: String?
    var toolchainCachePath: String?

    struct PartialAccount: Decodable {
        var name: String?
        var forge: String?
        var scope: String?
        var instance: String?
        var labels: [String]?
        var allowInsecureHTTP: Bool?
        var scaleSet: [String: String]?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case name, forge, scope, instance, labels
            case allowInsecureHTTP = "allow_insecure_http"
            case scaleSet = "scale_set"
        }
    }

    /// Gitea-family sections are gone (accounts: entries replace them);
    /// the shape is kept only for the removed-key rejection message.
    struct PartialGitea: Decodable {
        var instance: String?
        var scope: String?
        var labels: [String]?
    }

    struct PartialVM: Decodable {
        var cpu: Int?
        var memoryGB: Int?
        var ephemeral: Bool?
        var diskGB: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case cpu
            case memoryGB = "memory_gb"
            case ephemeral
            case diskGB = "disk_gb"
        }
    }

    struct PartialContainer: Decodable {
        var image: String?
        var cpus: Int?
        var memoryGB: Int?
        var labels: [String]?
        var baseImage: String?
        var fleetLabels: Bool?
        var minIdle: Int?
        /// Disk (GB) each runner in this pool is expected to use, for planning and the disk guard (`disk_gb`).
        var diskGB: Int?
        /// `true` / `false`, or `{ cache: false }` (see `PartialDockerSetting`).
        var docker: PartialDockerSetting?
        var flags: [String]?
        /// `linux/arm64` (default) or `linux/amd64`, the architecture of the runner containers.
        var platform: String?
        /// Named pools, keyed by name; the keys above are their defaults.
        var pools: [String: PartialContainerPool]?
        /// `false` turns the Apple-container pool(s) off without dropping the section (default true).
        var enabled: Bool?
        /// The Docker Hub cache's proxy TTL in hours, shared by every pool (0 = nothing expires).
        var registryCacheTTLHours: Int?
        /// Host path of a script run as root in each container image after the agents install (every pool's image
        /// that does not name its own).
        var provisionScript: String?
        /// What the bake installs into the image.
        var toolchains: PartialToolchains?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled
            case image
            case cpus
            case memoryGB = "memory_gb"
            case labels
            case baseImage = "base_image"
            case fleetLabels = "fleet_labels"
            case minIdle = "min_idle"
            case diskGB = "disk_gb"
            case docker
            case flags
            case platform
            case pools
            case registryCacheTTLHours = "registry_cache_ttl_hours"
            case provisionScript = "provision_script"
            case toolchains
        }
    }

    /// One `container.pools:` entry: every key `container:` takes (each one optional, falling back to the section's
    /// own) plus `max`.
    struct PartialContainerPool: Decodable {
        var image: String?
        var cpus: Int?
        var memoryGB: Int?
        var labels: [String]?
        var baseImage: String?
        var fleetLabels: Bool?
        var minIdle: Int?
        /// Disk (GB) each runner in this pool is expected to use, for planning and the disk guard (`disk_gb`).
        var diskGB: Int?
        var docker: PartialDockerSetting?
        var flags: [String]?
        var max: Int?
        /// The pool's own `platform` (see `PartialContainer.platform`).
        var platform: String?
        /// `false` turns this pool off (default true).
        var enabled: Bool?
        /// Host path of a script run as root in this pool's image after the agents install; the section's own
        /// `provision_script` when the pool leaves it out.
        var provisionScript: String?
        /// What the bake installs into the image.
        var toolchains: PartialToolchains?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled
            case image
            case cpus
            case memoryGB = "memory_gb"
            case labels
            case baseImage = "base_image"
            case fleetLabels = "fleet_labels"
            case minIdle = "min_idle"
            case diskGB = "disk_gb"
            case docker
            case flags
            case max
            case platform
            case provisionScript = "provision_script"
            case toolchains
        }
    }

    struct PartialDocker: Decodable {
        var image: String?
        var cpus: Int?
        var memoryGB: Int?
        var maxSlots: Int?
        var baseImage: String?
        var platform: String?
        var fleetLabels: Bool?
        var minIdle: Int?
        /// `false` turns the Docker pool off without dropping the section (default true).
        var enabled: Bool?
        /// Host path of a script run as root in the Docker image after the agents install.
        var provisionScript: String?
        /// What the bake installs into the image.
        var toolchains: PartialToolchains?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled
            case image
            case cpus
            case memoryGB = "memory_gb"
            case maxSlots = "max_slots"
            case baseImage = "base_image"
            case platform
            case fleetLabels = "fleet_labels"
            case minIdle = "min_idle"
            case provisionScript = "provision_script"
            case toolchains
        }
    }

    struct PartialRuntimes: Decodable {
        var `default`: String?
        var budget: [String: Double]?
        var routes: [PartialRoute]?
        var tart: PartialRuntimeTart?
        var borrowIdle: Bool?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case `default`, budget, routes, tart
            case borrowIdle = "borrow_idle"
        }
    }

    /// `runtimes.tart:` — the Tart VM pool's on/off switch.
    struct PartialRuntimeTart: Decodable {
        var enabled: Bool?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled
        }
    }

    struct PartialProject: Decodable {
        var pattern: String?
        var repoFile: Bool?
        var toolchains: PartialToolchains?
        var shareCache: Bool?
        var isolation: String?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case pattern
            case repoFile = "repo_file"
            case toolchains
            case shareCache = "share_cache"
            case isolation
        }
    }

    struct PartialRoute: Decodable {
        var pattern: String?
        var runtime: String?
        var consent: Bool?
        var isolation: String?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case pattern, runtime, consent, isolation
        }
    }

    struct PartialHealing: Decodable {
        var enabled: Bool?
        var auto: String?
        var ai: String?
        var maxAttempts: Int?
        var ollama: PartialOllama?
        var idleReclaim: String?
        var idleGrace: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, auto, ai, ollama
            case maxAttempts = "max_attempts"
            case idleReclaim = "idle_reclaim"
            case idleGrace = "idle_grace"
        }

        struct PartialOllama: Decodable {
            var host: String?
            var model: String?
            var fastModel: String?
            var keepAlive: String?

            enum CodingKeys: String, CodingKey, CaseIterable {
                case host, model
                case fastModel = "fast_model"
                case keepAlive = "keep_alive"
            }
        }
    }

    struct PartialAlerts: Decodable {
        var enabled: Bool?
        /// The single-endpoint form from before `webhooks:`; read as one webhook named `default`.
        var webhook: PartialWebhook?
        var webhooks: [PartialWebhook]?
        var minSeverity: String?
        var cooldownSeconds: Int?
        var notifyOnResolve: Bool?

        struct PartialWebhook: Decodable {
            var name: String?
            var url: String?
            var format: String?
            var headersKeychain: String?
            var minSeverity: String?
            var events: [String]?
            var notifyOnResolve: Bool?

            enum CodingKeys: String, CodingKey, CaseIterable {
                case name, url, format, events
                case headersKeychain = "headers_keychain"
                case minSeverity = "min_severity"
                case notifyOnResolve = "notify_on_resolve"
            }
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, webhook, webhooks
            case minSeverity = "min_severity"
            case cooldownSeconds = "cooldown_seconds"
            case notifyOnResolve = "notify_on_resolve"
        }
    }

    struct PartialTelemetry: Decodable {
        var enabled: Bool?
        var endpoint: String?
        var otlpProtocol: String?
        var exportInterval: Int?
        var exportIntervalAlias: Int?
        var jobAttributes: [String]?
        var signals: [String]?
        var resourceAttributes: [String: String]?
        var prometheusListen: String?
        var logFormat: String?
        var samplingRatio: Double?
        var logLevel: String?
        var headersKeychain: String?
        var caFile: String?
        var persist: Bool?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, endpoint, signals, persist
            case otlpProtocol = "protocol"
            case exportInterval = "export_interval_seconds"
            case exportIntervalAlias = "export_interval"
            case jobAttributes = "job_attributes"
            case resourceAttributes = "resource_attributes"
            case prometheusListen = "prometheus_listen"
            case logFormat = "log_format"
            case samplingRatio = "sampling_ratio"
            case logLevel = "log_level"
            case headersKeychain = "headers_keychain"
            case caFile = "ca_file"
        }
    }

    struct PartialReserve: Decodable {
        var cpu: Int?
        var memoryGB: Int?
        var diskGB: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case cpu
            case memoryGB = "memory_gb"
            case diskGB = "disk_gb"
        }
    }

    public struct PartialTartCache: Decodable {
        public var maxGB: Int?
        public var maxAgeDays: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case maxGB = "max_gb"
            case maxAgeDays = "max_age_days"
        }
    }

    public struct PartialCachePolicy: Decodable {
        public var autoPrune: Bool?
        public var maxAgeDays: Int?
        public var maxGB: Int?

        public init(autoPrune: Bool? = nil, maxAgeDays: Int? = nil, maxGB: Int? = nil) {
            self.autoPrune = autoPrune
            self.maxAgeDays = maxAgeDays
            self.maxGB = maxGB
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case autoPrune = "auto_prune"
            case maxAgeDays = "max_age_days"
            case maxGB = "max_gb"
        }
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case version
        case repo
        case labels
        case minRunners = "min_runners"
        case maxRunners = "max_runners"
        case warmPool = "warm_pool"
        case warmMaxAgeMinutes = "warm_max_age_minutes"
        case runnersPerVM = "runners_per_vm"
        case isolation
        case pollInterval = "poll_interval"
        case autoResume = "auto_resume"
        case tokenTTL = "token_ttl"
        case vm
        case image
        case images
        case imageLabels = "image_labels"
        case imageMinIdle = "image_min_idle"
        case baseImage = "base_image"
        case vmBootTimeout = "vm_boot_timeout"
        case diskGB = "disk_gb"
        case tartPath = "tart_path"
        case tartSoftnet = "tart_softnet"
        case runnerUserSudo = "runner_user_sudo"
        case reserve
        case gitea
        case forgejo
        case container
        case docker
        case runtimes
        case provisionScript = "provision_script"
        case toolchains
        case toolchainCache = "toolchain_cache"
        case tartCache = "tart_cache"
        case maxProjectImages = "max_project_images"
        case projects
        case accounts
        case healing
        case telemetry
        case alerts
        case imageUpdates = "image_updates"
        case tasks
        case placement
        case tartHome = "tart_home"
        case containerAppRoot = "container_app_root"
        case registryCachePath = "registry_cache_path"
        case toolchainCachePath = "toolchain_cache_path"
    }

    /// forgejo is a stored property (decoded for the removed-key rejection);
    /// the enum case above covers gitea's key.
}
