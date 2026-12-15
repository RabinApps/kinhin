import Foundation

// RelayListener — the socket: version check, connect, the Connect stream, heartbeat, backoff.
extension RelayListener {
    static let minBackoff: Duration = .seconds(1)
    static let maxBackoff: Duration = .seconds(30)
    /// After a socket that was up drops, machines reconnect spread over this window, not in step.
    static let reconnectSpread: Duration = .seconds(10)

    /// The backoff before attempt `attempt` (from 1) after failed connects: doubling from 1 s to 30 s, ±25%.
    static func backoff(attempt: Int, jitter: Double = Double.random(in: 0...1)) -> Duration {
        let exponent = min(max(0, attempt - 1), 20)
        let base = min(
            Double(maxBackoff.components.seconds), Double(minBackoff.components.seconds) * pow(2, Double(exponent)))
        return .milliseconds(Int((base * 1000 * (0.75 + jitter * 0.5)).rounded()))
    }

    // MARK: - Loop

    func stayConnected() async {
        var attempt = 0
        while isRunning, !Task.isCancelled {
            attempt += 1
            if let range = await clientRange(), range.needsUpdate(kinhinVersion), let minimum = range.min {
                return giveUp(.updateRequired(minimum: minimum))
            }
            guard isRunning, !Task.isCancelled else { return }
            let (opened, close) = await session()
            guard isRunning, !Task.isCancelled else { return }
            connected = false
            connectID = nil
            heartbeatTask?.cancel()
            heartbeatTask = nil
            if opened { attempt = 1 }
            if let error = Self.terminalError(for: close, protocolError: protocolError, minimum: requiredMinimum) {
                return giveUp(error)
            }
            let wait =
                opened
                ? Duration.milliseconds(Int.random(in: 0...Int(Self.reconnectSpread.components.seconds * 1000)))
                : Self.backoff(attempt: attempt)
            Log.warn(
                "relay",
                "disconnected (\(close.code)\(close.reason.isEmpty ? "" : " \(close.reason)")); retrying in \(wait)")
            do { try await sleep(wait) } catch { return }
        }
    }

    /// The error a close ends the connection with for good, or nil to reconnect.
    /// 4001 (revoked) and 4002 (replaced) are shown to the person, never retried;
    /// 4003 and 1008 need a different kinhin; 4000 (timeout) and drops reconnect.
    static func terminalError(
        for close: RelaySocketClose, protocolError: RelayProtocolError?, minimum: String?
    ) -> RelayError? {
        if close.unauthorized { return .revoked }
        switch close.code {
        case RelaySocketClose.revoked: return .revoked
        case RelaySocketClose.replaced: return .replaced
        case RelaySocketClose.upgrade: return .updateRequired(minimum: minimum ?? "a newer version")
        case RelaySocketClose.policy:
            if protocolError?.code == "upgrade_required" {
                return .updateRequired(minimum: minimum ?? "a newer version")
            }
            return .rejected(protocolError?.message ?? (close.reason.isEmpty ? "protocol error" : close.reason))
        default: return nil
        }
    }

    /// Stops reconnecting, and says why.
    private func giveUp(_ error: RelayError) {
        lastError = error
        isRunning = false
        Log.error("relay", "account '\(account)': \(error.localizedDescription)")
    }

    /// One socket's life: whether it opened, and how it closed.
    private func session() async -> (opened: Bool, close: RelaySocketClose) {
        guard let url = RelayCredentials(server: server, machineID: machineID, token: token).connectURL else {
            return (
                false, RelaySocketClose(code: RelaySocketClose.policy, reason: "bad server URL", unauthorized: false)
            )
        }
        let fleet = facts()
        guard let connect = RelayPoolMap.connect(machineID: machineID, facts: fleet, kinhinVersion: kinhinVersion)
        else {
            lastError = .failed("the fleet has no pool Relay jobs can run in")
            return (false, .dropped("no pools"))
        }
        let socket: any RelaySocket
        do {
            socket = try await connector.connect(url: url, token: token)
        } catch let close as RelaySocketClose {
            return (false, close)
        } catch {
            Log.warn("relay", "couldn't connect: \(error.localizedDescription)")
            return (false, .dropped(error.localizedDescription))
        }
        guard isRunning else {
            await socket.close(code: 1000, reason: "machine going offline")
            return (true, RelaySocketClose(code: 1000, reason: "machine going offline", unauthorized: false))
        }
        self.socket = socket
        nextRequestID = 0
        protocolError = nil
        requiredMinimum = nil
        let id = requestID()
        connectID = id
        saidRunnerVersion = fleet.runnerVersion
        var first: [RelayClientFrame] = []
        do {
            first.append(try .request(id: id, tag: RelayProtocol.Tag.connect, connect))
            first.append(
                try .request(id: requestID(), tag: RelayProtocol.Tag.status, status(fleet: fleet, sayVersion: false)))
            for update in outbox {
                first.append(try .request(id: requestID(), tag: RelayProtocol.Tag.jobUpdate, update))
            }
        } catch {
            Log.error("relay", "couldn't encode a request: \(error.localizedDescription)")
        }
        let held = outbox
        outbox = []
        for frame in first {
            do {
                try await socket.send(frame.encoded())
            } catch {
                outbox = held
                self.socket = nil
                return (true, error as? RelaySocketClose ?? .dropped())
            }
        }
        connected = true
        lastError = nil
        Log.info("relay", "account '\(account)' online; waiting for jobs")
        startHeartbeat()
        while isRunning, !Task.isCancelled {
            let text: String
            do {
                text = try await socket.receive()
            } catch {
                self.socket = nil
                return (true, error as? RelaySocketClose ?? .dropped(error.localizedDescription))
            }
            await handle(text)
        }
        self.socket = nil
        return (true, RelaySocketClose(code: 1000, reason: "machine going offline", unauthorized: false))
    }

    func requestID() -> String {
        defer { nextRequestID += 1 }
        return String(nextRequestID)
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        let interval = heartbeat
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: interval) } catch { return }
                await self?.tick()
            }
        }
    }

    /// The heartbeat: a ping, a status, and declining runs that waited too long for an instance.
    func tick() async {
        let now = clock.now
        let stale = pending.filter { now - $0.arrived > claimTimeout }
        pending.removeAll { now - $0.arrived > claimTimeout }
        for entry in stale {
            await send(
                RelayJobUpdate(
                    routeId: entry.run.routeId, state: .declined, message: "No instance could start for it in time."))
        }
        await sendFrame(.ping)
        await sendStatus()
    }

    // MARK: - Frames

    func handle(_ text: String) async {
        defer { framesHandled += 1 }
        switch RelayServerFrame.decode(text) {
        case .failure(let failure):
            Log.warn("relay", "unreadable frame from the gateway: \(failure)")
        case .success(.chunk(let requestId, let items, let dropped)):
            guard requestId == connectID else { return }
            if dropped > 0 { Log.warn("relay", "skipped \(dropped) stream item(s) kinhin couldn't read") }
            for item in items { await handle(item) }
            // Acked after the items are handled, so the gateway paces the stream to this machine.
            await sendFrame(.ack(requestId: requestId))
        case .success(.exit(let requestId, let failure)):
            guard let failure else {
                if requestId == connectID { Log.warn("relay", "the gateway ended the job stream") }
                return
            }
            if requestId == connectID {
                protocolError = failure
                Log.error("relay", "the gateway refused Connect: \(failure.code): \(failure.message)")
            } else {
                Log.warn("relay", "the gateway refused a request: \(failure.code): \(failure.message)")
            }
        case .success(.pong):
            break
        case .success(.unknown(let tag)):
            Log.info("relay", "ignoring a '\(tag)' frame this kinhin doesn't know")
        }
    }

    func handle(_ item: RelayAssignment) async {
        switch item {
        case .run(let run):
            await accept(run)
        case .waiting(let waiting):
            self.waiting = waiting
        case .paused(let paused, let by, let message):
            self.paused = paused
            pausedBy = by
            Log.info("relay", message.isEmpty ? (paused ? "paused: no new jobs" : "resumed") : message)
        case .token(let newToken):
            // Saved first, then acknowledged: after TokenSaved the old token stops working.
            do {
                try saveToken(newToken)
                token = newToken
                LogRedactor.registerSecret(newToken)
                await sendFrame(.request(id: requestID(), tag: RelayProtocol.Tag.tokenSaved))
            } catch {
                Log.warn(
                    "relay",
                    "couldn't save the machine's new token (\(error.localizedDescription)); keeping the old one")
            }
        case .jobFinished(let job):
            finished.append(job)
            if finished.count > 50 { finished.removeFirst(finished.count - 50) }
            Log.info("relay", "job \(job.routeId): \(job.conclusion)")
            await onJobFinished(job)
        case .upgradeRequired(let minimum, let message):
            requiredMinimum = minimum
            Log.error("relay", message.isEmpty ? "Kinhin Relay needs kinhin \(minimum) or later" : message)
        case .unknown(let type):
            Log.info("relay", "ignoring a '\(type)' item this kinhin doesn't know")
        }
    }

    /// A run: queued for an instance, or declined at once when the machine has no such pool or the pool is full.
    private func accept(_ run: RelayRun) async {
        LogRedactor.registerRegistrationSecret(run.jitConfig)
        if pending.contains(where: { $0.run.routeId == run.routeId })
            || bindings.values.contains(where: { $0.run.routeId == run.routeId })
        {
            return
        }
        if draining {
            await send(RelayJobUpdate(routeId: run.routeId, state: .declined, message: Self.drainingMessage))
            return
        }
        let fleet = facts()
        guard let runtime = RelayPoolMap.runtime(forPool: run.poolId, in: fleet) else {
            await send(
                RelayJobUpdate(routeId: run.routeId, state: .declined, message: "This Mac has no pool '\(run.poolId)'.")
            )
            return
        }
        let slots = RelayPoolMap.slots(of: runtime, in: fleet)
        let taken = pending.count { $0.runtime == runtime } + bindings.values.count { $0.runtime == runtime }
        guard taken < slots else {
            Log.warn("relay", "declined job \(run.routeId): \(runtime.rawValue) is already running \(taken)")
            let message =
                taken == 1 ? "The pool is already running a job." : "The pool is already running \(taken) jobs."
            await send(RelayJobUpdate(routeId: run.routeId, state: .declined, message: message))
            return
        }
        pending.append(Pending(run: run, runtime: runtime, arrived: clock.now))
        Log.info("relay", "job \(run.routeId) queued for \(runtime.rawValue)")
        await onDemandUpdate()
    }

    // MARK: - Sending

    func status(fleet: RelayFleetFacts, sayVersion: Bool) -> RelayStatus {
        let pools = RelayPoolMap.pools(fleet).map { pool in
            RelayStatus.PoolRunning(
                id: pool.id, running: bindings.values.count { RelayPoolMap.poolID(of: $0.runtime) == pool.id })
        }
        return RelayStatus(pools: pools, runnerVersion: sayVersion ? fleet.runnerVersion : nil, disk: fleet.disk)
    }

    func sendStatus() async {
        guard socket != nil else { return }
        let fleet = facts()
        let changed = fleet.runnerVersion != saidRunnerVersion
        if changed { saidRunnerVersion = fleet.runnerVersion }
        await sendRequest(RelayProtocol.Tag.status, status(fleet: fleet, sayVersion: changed))
    }

    /// Sends a job update now, or keeps it for the next connection.
    func send(_ update: RelayJobUpdate) async {
        guard socket != nil, await sendRequest(RelayProtocol.Tag.jobUpdate, update) else {
            outbox.append(update)
            return
        }
    }

    @discardableResult
    private func sendRequest(_ tag: String, _ payload: some Encodable) async -> Bool {
        do {
            return await sendFrame(try .request(id: requestID(), tag: tag, payload))
        } catch {
            Log.error("relay", "couldn't encode \(tag): \(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    func sendFrame(_ frame: RelayClientFrame) async -> Bool {
        guard let socket else { return false }
        do {
            try await socket.send(frame.encoded())
            return true
        } catch {
            return false
        }
    }
}
