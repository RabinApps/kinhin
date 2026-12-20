import Foundation

/// What a restart carries to the next daemon. Read once, so only that restart is affected.
struct RestartHandoff: Codable, Equatable, Sendable {
    var paused: Bool
    var stopped: Bool
    var writtenAt = Date()

    /// Older than this, the restart it was written for never happened.
    static let lifetime: TimeInterval = 300

    static var url: URL { Paths.appSupport.appendingPathComponent("restart-handoff.json") }

    func write(to url: URL = Self.url) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }

    static func take(from url: URL = Self.url, now: Date = Date()) -> RestartHandoff? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        defer { remove(at: url) }
        do {
            let handoff = try JSONDecoder().decode(RestartHandoff.self, from: Data(contentsOf: url))
            return now.timeIntervalSince(handoff.writtenAt) < lifetime ? handoff : nil
        } catch {
            Log.warn("daemon", "ignoring an unreadable restart handoff: \(error.localizedDescription)")
            return nil
        }
    }

    static func remove(at url: URL = Self.url) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Log.warn("daemon", "could not remove the restart handoff: \(error.localizedDescription)")
        }
    }
}

extension Daemon {
    /// The last error the daemon logged, to say why one that did not come up exited.
    public static func lastLoggedError() -> String? { RestartLink.rpc.lastError() }

    /// The calls a restart makes on the running daemon; tests supply their own.
    struct RestartLink: Sendable {
        var status: @Sendable () async throws -> FleetStatus
        var send: @Sendable (RPCMethod) async throws -> Void
        /// Asks the daemon that answers on the socket its version: the proof the new one came up.
        var ping: @Sendable () async throws -> PingReply
        /// The newest error line in the daemon log, to say why a daemon that did not come up exited.
        var lastError: @Sendable () -> String?

        static let rpc = RestartLink(
            status: { try await RPCClient().perform { try $0.status() } },
            send: { method in _ = try await RPCClient().perform { try $0.command(method) } },
            ping: { try await RPCClient().perform { try $0.ping() } },
            lastError: {
                // A log that is missing or unreadable only means there is no error to quote.
                let log = try? String(contentsOf: logFile, encoding: .utf8)
                return lastErrorLine(inLog: log.map { String($0.suffix(65536)) } ?? "")
            })
    }

    private static var logFile: URL { Paths.logsDirectory.appendingPathComponent("kinhin.log") }

    /// The message of the last `[error]` line of a daemon log (its timestamp cut off), redacted; nil when there is none.
    static func lastErrorLine(inLog log: String) -> String? {
        let marker = " [error] "
        guard let line = log.split(separator: "\n").last(where: { $0.contains(marker) }),
            let range = line.range(of: marker)
        else { return nil }
        return Log.redact(String(line[range.upperBound...]))
    }

    /// Instances a restart would interrupt half-made. Running jobs are not among them: VM processes have their own
    /// process group and outlive the daemon, which picks them up again.
    static func isStillStarting(_ status: FleetStatus) -> Bool {
        status.records.contains { [.cloning, .booting, .registering].contains($0.phase) }
    }

    /// Restarts the installed agent or unit. Unless `drainTimeout` is nil, it first holds back new instances and task
    /// runs and waits that long for the instances starting up and the tasks running. A task still running then fails
    /// the restart, which would lose it; a restart without a drain cancels the runs first. Pause and stop survive the restart.
    /// Then it waits for the new daemon to answer over RPC and returns the version it reports, or throws
    /// `notAnswering` when none does in time (a daemon that exits at startup, such as on an unreadable token, is
    /// respawned by launchd and never answers).
    @discardableResult
    public static func restart(drainTimeout: Duration?, shell: ShellRunning = Shell()) async throws -> String? {
        try await restart(drainTimeout: drainTimeout, shell: shell, link: .rpc, handoffURL: RestartHandoff.url)
    }

    @discardableResult
    static func restart(
        drainTimeout: Duration?, shell: ShellRunning, link: RestartLink, handoffURL: URL,
        pollInterval: Duration = .seconds(2), verifyTimeout: Duration = .seconds(90)
    ) async throws -> String? {
        var before: FleetStatus?
        do {
            before = try await link.status()
        } catch {
            Log.info("daemon", "no daemon answers; restarting without a drain (\(error.localizedDescription))")
        }
        var release: RPCMethod?
        do {
            if let before {
                if let drainTimeout {
                    release = await holdNewInstances(link: link, wasPaused: before.paused)
                    try await waitForDrain(
                        link: link, renewing: release == .undrain, timeout: drainTimeout, pollInterval: pollInterval)
                } else if (before.runningTasks ?? 0) > 0 {
                    // Forced: the runs are lost either way. Cancelling records that and stops their processes.
                    release = await holdNewInstances(link: link, wasPaused: before.paused)
                    await bestEffortAsync("daemon", "cancel the running tasks") { try await link.send(.cancelTasks) }
                }
                // The wait can be long and the user may stop or pause meanwhile, so hand over what is set now.
                var latest = before
                await bestEffortAsync("daemon", "re-read the fleet before the restart") {
                    latest = try await link.status()
                }
                // A fleet that could not start is not one the user stopped: the new daemon tries again.
                let failedToStart = latest.alerts?.contains { $0.source == "startup" } ?? false
                // A pause this restart applied itself, to a daemon that cannot drain, is not the user's.
                try RestartHandoff(
                    paused: release == .resume ? false : latest.paused, stopped: !latest.running && !failedToStart
                ).write(to: handoffURL)
            }
            #if os(Linux)
                let command = systemctl + ["restart", systemdUnitName]
            #else
                let command = [launchctlPath, "kickstart", "-k", "gui/\(getuid())/\(label)"]
            #endif
            let result = try await shell.run(command, cwd: nil, timeout: 60)
            guard result.succeeded else {
                let why = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                throw DaemonError.restartFailed(why.isEmpty ? "exit \(result.exitCode)" : why)
            }
        } catch {
            // The old daemon keeps running, whether the restart failed or was cancelled: put the fleet back to work.
            RestartHandoff.remove(at: handoffURL)
            if let release {
                await bestEffortAsync("daemon", "release the drain") { try await link.send(release) }
            }
            throw error
        }
        return try await waitForNewDaemon(link: link, timeout: verifyTimeout, pollInterval: pollInterval)
    }

    /// Polls until a daemon answers a ping. The old one is gone by now (the restart killed it), so any answer is the
    /// new daemon's.
    private static func waitForNewDaemon(
        link: RestartLink, timeout: Duration, pollInterval: Duration
    ) async throws -> String? {
        let deadline = ContinuousClock.now + timeout
        while true {
            do {
                return try await link.ping().version
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Log.debug("daemon", "the restarted daemon does not answer yet: \(error.localizedDescription)")
            }
            guard ContinuousClock.now < deadline else { break }
            try await Task.sleep(for: pollInterval)
        }
        throw DaemonError.notAnswering(lastError: link.lastError())
    }

    /// Returns the call that undoes the hold, or nil when nothing was changed. A daemon from before `drain` is
    /// paused instead.
    private static func holdNewInstances(link: RestartLink, wasPaused: Bool) async -> RPCMethod? {
        do {
            try await link.send(.drain)
            return .undrain
        } catch {
            Log.info("daemon", "this daemon cannot drain (\(error.localizedDescription)); pausing it instead")
        }
        guard !wasPaused else { return nil }
        do {
            try await link.send(.pause)
            return .resume
        } catch {
            Log.warn("daemon", "could not pause before the restart: \(error.localizedDescription)")
            return nil
        }
    }

    private static func waitForDrain(
        link: RestartLink, renewing: Bool, timeout: Duration, pollInterval: Duration
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        var tasks = 0
        while ContinuousClock.now < deadline {
            let status: FleetStatus
            do {
                status = try await link.status()
            } catch {
                Log.warn("daemon", "lost the daemon while draining: \(error.localizedDescription)")
                return
            }
            let running = status.runningTasks ?? 0
            if running != tasks, running > 0 {
                Log.info("daemon", "waiting for \(running) running task(s); --force restarts without waiting")
            }
            tasks = running
            guard tasks > 0 || isStillStarting(status) else { return }
            try await Task.sleep(for: pollInterval)
            // The daemon drops a drain nobody renews.
            if renewing {
                await bestEffortAsync("daemon", "renew the drain") { try await link.send(.drain) }
            }
        }
        guard tasks == 0 else { throw DaemonError.tasksStillRunning(tasks) }
        Log.warn("daemon", "instances are still starting after \(timeout); restarting anyway")
    }
}
