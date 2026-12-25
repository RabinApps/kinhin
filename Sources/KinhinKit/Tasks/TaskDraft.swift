import Foundation

/// A task as typed on a command line (`kinhin task add`): plain strings, validated by the same rules as a `tasks:`
/// entry in the config file, so the two can never disagree.
public struct TaskDraft: Sendable, Equatable {
    public var name = ""
    public var run = ""
    public var cron: String?
    public var timezone: String?
    public var every: String?
    public var runtime: String?
    public var image: String?
    public var isolation: String?
    public var profile: String?
    public var timeout: String?
    public var retries: Int?
    public var concurrency: String?
    public var missed: String?
    public var env: [String: String] = [:]
    public var secrets: [String: TaskSecret] = [:]
    public var network: [String] = []
    public var inspectTLS: Bool?
    public var artifacts: [String] = []
    public var notify: Bool?

    public init() {}

    /// The validated task; throws `ConfigError.invalid` naming the offending setting.
    public func definition() throws -> TaskDefinition {
        var partial = PartialConfig.PartialTask()
        partial.name = name
        partial.run = run
        if cron != nil || every != nil || timezone != nil {
            var schedule = PartialConfig.PartialTaskSchedule()
            schedule.cron = cron
            schedule.timezone = timezone
            schedule.every = every.map { PartialConfig.PartialDuration(text: $0) }
            partial.schedule = schedule
        }
        partial.runtime = runtime
        partial.image = image
        partial.isolation = isolation
        partial.profile = profile
        partial.timeout = timeout.map { PartialConfig.PartialDuration(text: $0) }
        partial.retries = retries
        partial.concurrency = concurrency
        partial.missed = missed
        partial.env = env.isEmpty ? nil : env
        partial.secrets = secrets.isEmpty ? nil : secrets
        partial.network = network.isEmpty ? nil : network
        partial.inspectTLS = inspectTLS
        partial.artifacts = artifacts.isEmpty ? nil : artifacts
        partial.notify = notify
        return try ConfigLoader.parseTask(partial, key: "task")
    }
}
