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
            try RPCClient().etaRebuild()
            if quiet { return }
            if json {
                try emitJSON(ETAActionPayload(action: "rebuild", result: .ok, message: "ETA store history rebuilt"))
            } else {
                print("ETA store history rebuilt")
            }
        } catch let error as RPCError {
            fail(error.localizedDescription, exit: .runtime)
        } catch {
            fail(error.localizedDescription, exit: .runtime)
        }
    }

    private static func queueClearPayload(_ clear: QueueClearETA) -> QueueClearPayload {
        QueueClearPayload(
            samples: clear.samples,
            typicalDurationSeconds: clear.typicalDurationSeconds,
            medianDurationSeconds: clear.medianDurationSeconds,
            queueDepth: clear.queueDepth,
            effectiveJobCapacity: clear.effectiveJobCapacity,
            estimatedClearSeconds: clear.estimatedClearSeconds
        )
    }

    // MARK: - line output

    private static func etaStatusLine(_ payload: ETAStatusPayload) -> String {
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
                    "\(v) s to clear"
                } ?? "not enough samples to estimate"
            return "ETA: \(samples), \(typical), \(median)"
                + " — \(queue), \(capacity), \(estimate)"
        } else {
            let built = payload.storeBuilt ? "built" : "not built"
            return "ETA: enabled, store \(built), not enough samples for an estimate"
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
