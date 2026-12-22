import Foundation

/// What the config says about the image a task would run on: the prepared image, and the catalog tools baked there.
/// `bakedTools` is nil when the config could not be read. Unknown is not "none": the analyzer then adds no install
/// step of its own and says so.
public struct TaskImageFacts: Sendable, Equatable {
    public var runtime: TaskRuntimeKind
    /// The prepared image a task names (`image:`), or nil for the config's own default.
    public var image: String?
    /// Catalog tool ids the image bakes (`node@22` counts as `node`).
    public var bakedTools: Set<String>?

    public init(runtime: TaskRuntimeKind, image: String?, bakedTools: Set<String>?) {
        self.runtime = runtime
        self.image = image
        self.bakedTools = bakedTools
    }

    /// The catalog tool ids in a `toolchains:` block, by their root (`node@22` -> `node`).
    public static func bakedTools(in toolchains: KinhinConfig.ToolchainsConfig?) -> Set<String> {
        Set(
            (toolchains?.specs ?? []).map { spec in
                guard let at = spec.firstIndex(of: "@") else { return spec }
                return String(spec[..<at])
            })
    }

    /// The Docker image a task runs on. The image is nil without a `docker:` section, which leaves the task the default.
    public static func docker(config: KinhinConfig) -> TaskImageFacts {
        TaskImageFacts(
            runtime: .docker, image: config.docker?.image, bakedTools: bakedTools(in: config.docker?.toolchains))
    }

    /// The tart and container images a task can run on. nil container = the config has no Apple-container pool.
    public static func from(config: KinhinConfig) -> (container: TaskImageFacts?, tart: TaskImageFacts) {
        let tart = TaskImageFacts(
            runtime: .tart, image: config.image, bakedTools: bakedTools(in: config.toolchains))
        guard let container = config.container, container.enabled else { return (nil, tart) }
        let pools = container.effectivePools
        let pool = pools.first { $0.image == container.image } ?? pools.first
        return (
            TaskImageFacts(
                runtime: .container, image: pool?.image ?? container.image,
                bakedTools: bakedTools(in: pool?.toolchains ?? container.toolchains)),
            tart
        )
    }
}
