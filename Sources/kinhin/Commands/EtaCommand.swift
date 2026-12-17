import Foundation
import KinhinKit

// MARK: - CLI ETA command

enum EtaCommand {
    static func run(_ args: [String]) async throws {
        let json = args.contains("--json")
        let quiet = args.contains("-q") || args.contains("--quiet")
        let action = subcommand(args)

        switch action {
        case "status":
            try await status(json: json, quiet: quiet)
        case "clear":
            try await clear(json: json, quiet: quiet, confirmed: hasFlag("--yes", in: args))
        case "rebuild":
            try await rebuild(json: json, quiet: quiet, confirmed: hasFlag("--yes", in: args))
        default:
            fail("usage: kinhin eta <status|clear|rebuild> [--json] [--quiet] [--yes]", exit: .usage)
        }
    }

    // MARK: - status

    private static func status(json: Bool, quiet: Bool) async throws {
        guard RPCClient.isDaemonAlive() else {
            if !quiet {
                if json {
                    try emitJSON(
                        ETAStatusPayload(enabled: false, storeBuilt: false, queueClear: nil, error: "no daemon running")
                    )
                } else {
                    print("no daemon running; kinhin eta works while a daemon is active")
                }
            }
            ExitRule.finish(healthy: false)
            return
        }
        do {
            let status = try RPCClient().etaStatus()
            let payload = ETAStatusPayload(
                enabled: status.enabled,
                storeBuilt: status.storeBuilt,
                queueClear: status.queueClear.map(queueClearPayload),
                samples: status.samples,
                minSamples: status.minSamples,
                lookbackDays: status.lookbackDays,
                error: nil
            )
            if !quiet {
                if json { try emitJSON(payload) } else { print(etaStatusLine(payload)) }
            }
            ExitRule.finish(healthy: true)
        } catch let error as RPCError {
            fail(error.localizedDescription, exit: .runtime)
        } catch {
            fail(error.localizedDescription, exit: .runtime)
        }
    }

    // MARK: - clear

    private static func clear(json: Bool, quiet: Bool, confirmed: Bool) async throws {
        guard confirmed else {
            if json {
                try emitJSON(ETAActionPayload(action: "clear", result: .would, message: "use --yes to confirm"))
            } else {
                print("would clear the ETA store's history (use --yes to confirm)")
            }
            return
        }
        guard RPCClient.isDaemonAlive() else {
            fail("no daemon running; kinhin eta works while a daemon is active", exit: .runtime)
        }
        do {
            try RPCClient().etaClear()
            if quiet { return }
            if json {
                try emitJSON(ETAActionPayload(action: "clear", result: .ok, message: "ETA store history cleared"))
            } else {
                print("ETA store history cleared")
            }
        } catch let error as RPCError {
            fail(error.localizedDescription, exit: .runtime)
        } catch {
            fail(error.localizedDescription, exit: .runtime)
        }
    }

    // MARK: - rebuild

    private static func rebuild(json: Bool, quiet: Bool, confirmed: Bool) async throws {
        guard confirmed else {
            if json {
                try emitJSON(ETAActionPayload(action: "rebuild", result: .would, message: "use --yes to confirm"))
            } else {
                print("would rebuild the ETA store's history from finished-job timings (use --yes to confirm)")
            }
            return
        }
        guard RPCClient.isDaemonAlive() else {
            fail("no daemon running; kinhin eta works while a daemon is active", exit: .runtime)
        }
        do {
            let reply = try RPCClient().etaRebuild()
            if quiet { return }
            let message: String
            let result: ETAActionResult
            if reply.rebuilt {
                message = "ETA store history rebuilt"
                result = .ok
            } else if !reply.enabled {
                message =
                    "nothing to rebuild: ETA is off; set eta.enabled: true in config.yaml to record finished-job timings"
                result = .nothing
            } else {
                message =
                    "nothing to rebuild: the daemon has captured no finished-job timings since it started; stored history is unchanged"
                result = .nothing
            }
            if json {
                try emitJSON(ETAActionPayload(action: "rebuild", result: result, message: message))
            } else {
                print(message)
            }
        } catch let error as RPCError {
            fail(error.localizedDescription, exit: .runtime)
        } catch {
            fail(error.localizedDescription, exit: .runtime)
        }
    }

    static func queueClearPayload(_ clear: QueueClearETA) -> QueueClearPayload {
        QueueClearPayload(
            samples: clear.samples,
            typicalDurationSeconds: clear.typicalDurationSeconds,
            medianDurationSeconds: clear.medianDurationSeconds,
            queueDepth: clear.queueDepth,
            effectiveJobCapacity: clear.effectiveJobCapacity,
            estimatedClearSeconds: clear.estimatedClearSeconds.map(roundedClearSeconds),
            confidence: clear.confidence
        )
    }

    /// Round an estimate to the nearest quarter second for CLI output.
    static func roundedClearSeconds(_ value: Double) -> Double {
        (value * 4).rounded() / 4
    }

    // MARK: - line output

    static func etaStatusLine(_ payload: ETAStatusPayload) -> String {
        if !payload.enabled {
            return "ETA: off"
        }
        if let clear = payload.queueClear {
            let samples = "\(clear.samples) samples"
            let typical = clear.typicalDurationSeconds.map { v in "\(v) s typical" } ?? "no typical"
            let median = clear.medianDurationSeconds.map { v in "\(v) s median" } ?? "no median"
            let queue = "queue: \(clear.queueDepth) jobs"
            let capacity = "capacity: \(clear.effectiveJobCapacity) jobs"
            let estimate =
                clear.estimatedClearSeconds.map { v in
                    "\(roundedClearSeconds(v)) s to clear"
                } ?? "not enough samples to estimate"
            let confidence = clear.confidence.map { " (confidence: \($0.rawValue))" } ?? ""
            return "ETA: \(samples), \(typical), \(median)"
                + " — \(queue), \(capacity), \(estimate)\(confidence)"
        } else {
            let built = payload.storeBuilt ? "built" : "not built"
            var progress = ""
            if let samples = payload.samples {
                if let minSamples = payload.minSamples, minSamples > 0 {
                    progress = ", \(samples) of \(minSamples) finished jobs recorded"
                } else {
                    progress = ", \(samples) finished jobs recorded"
                }
            }
            return "ETA: enabled, store \(built)\(progress), not enough samples for an estimate"
        }
    }

    // MARK: - routing

    private static func subcommand(_ args: [String]) -> String {
        // First non-flag, non-option token after `eta`.
        for arg in args {
            if arg.hasPrefix("--") || arg.hasPrefix("-") { continue }
            if arg == "eta" { continue }
            return arg.lowercased()
        }
        return "status"
    }
}
