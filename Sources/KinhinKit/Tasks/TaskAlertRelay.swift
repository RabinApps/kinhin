import Foundation

/// Sends the scheduler's failing and missed tasks through the `alerts:` webhooks, with the same machinery as the
/// fleet's own alerts: one `AlertDispatcher` per webhook, so each keeps its cooldown, its `min_severity` and its
/// firing/resolved bookkeeping. A task that keeps failing alerts once per cooldown; the first success after it sends
/// "resolved".
///
/// The sources are `task:<name>`, which the webhook `events:` catalog does not list, so a webhook that filters by
/// `events:` does not receive them; a webhook without a filter does.
actor TaskAlertRelay {
    private let alertsConfig: @Sendable () -> KinhinConfig.AlertsConfig
    private let makeSink: @Sendable (KinhinConfig.AlertsConfig.Webhook) throws -> any AlertSink
    private let host: String
    private var built: KinhinConfig.AlertsConfig?
    private var dispatchers: [AlertDispatcher] = []
    private var lastAttempt = Date.distantPast
    private var lastProblem: String?

    /// How long to wait before trying again to build a webhook that could not be (a token stored since then is
    /// picked up without restarting the daemon).
    static let retryAfter: TimeInterval = 60

    init(
        alerts: @escaping @Sendable () -> KinhinConfig.AlertsConfig,
        makeSink: @escaping @Sendable (KinhinConfig.AlertsConfig.Webhook) throws -> any AlertSink = {
            try FleetEngine.makeAlertSink($0)
        },
        host: String = ProcessInfo.processInfo.hostName
    ) {
        alertsConfig = alerts
        self.makeSink = makeSink
        self.host = host
    }

    /// Compares `alerts` (every task problem active now) with what was last sent, per webhook.
    func observe(_ alerts: [FleetStatusAlert], now: Date = Date()) async {
        rebuildIfNeeded(now: now)
        for dispatcher in dispatchers { await dispatcher.observe(alerts, now: now) }
    }

    private func rebuildIfNeeded(now: Date) {
        let config = alertsConfig()
        let changed = config != built
        let retrying = lastProblem != nil && now.timeIntervalSince(lastAttempt) >= Self.retryAfter
        guard changed || retrying else { return }
        lastAttempt = now
        built = config
        guard config.enabled else {
            dispatchers = []
            return
        }
        var problem: String?
        var fresh: [AlertDispatcher] = []
        for webhook in config.webhooks {
            do {
                fresh.append(
                    AlertDispatcher(
                        sinks: [try makeSink(webhook)], policy: FleetEngine.alertPolicy(webhook, in: config), host: host
                    ))
            } catch {
                problem = "alert webhook '\(webhook.name)' is not usable for task alerts: \(error.localizedDescription)"
            }
        }
        if let problem, problem != lastProblem { Log.warn("tasks", problem) }
        lastProblem = problem
        dispatchers = fresh
    }
}
