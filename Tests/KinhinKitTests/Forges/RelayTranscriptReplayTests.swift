import Synchronization
import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Replays every socket transcript in Tests/RelayContract/transcripts through
/// a real `RelayListener` over `FakeRelayGateway`: the gateway's frames go in,
/// and kinhin's frames, engine calls and state must match step by step.
final class RelayTranscriptReplayTests: XCTestCase {
    private final class Probe: Sendable {
        let saved = Mutex<[String]>([])
    }

    func testEveryTranscriptReplays() async throws {
        let transcripts = try RelayTranscript.all()
        XCTAssertFalse(transcripts.isEmpty, "no transcripts in Tests/RelayContract/transcripts")
        for transcript in transcripts {
            try await replay(transcript)
        }
    }

    private func replay(_ transcript: RelayTranscript) async throws {
        let setup = transcript.setup
        var pools: [RuntimeID: RelayPoolFacts] = [:]
        for (id, value) in setup["pools"] as? [String: [String: Int]] ?? ["tart": [:]] {
            guard let runtime = RuntimeID(rawValue: id) else { throw failure(transcript, 0, "unknown pool \(id)") }
            pools[runtime] = RelayPoolFacts(
                slots: value["slots"] ?? 1, cpus: value["cpus"] ?? 4, memoryMB: value["memoryMB"] ?? 8192)
        }
        let facts = RelayFleetFacts(pools: pools, runnerVersion: setup["runnerVersion"] as? String ?? "2.330.0")
        let clients = (setup["clients"] as? [String: String]).map { RelayClientRange(min: $0["min"], max: $0["max"]) }
        let failSave = setup["failSave"] as? Bool ?? false
        let probe = Probe()
        let gateway = FakeRelayGateway()
        if setup["refuseToken"] as? Bool == true { gateway.refuse(token: "tok-1") }
        let listener = RelayListener(
            account: "relay",
            credentials: RelayCredentials(
                server: URL(string: "https://relay.example.com")!, machineID: "m-1", token: "tok-1"),
            connector: gateway, facts: { facts },
            saveToken: { token in
                if failSave { throw RelayError.failed("keychain locked") }
                probe.saved.withLock { $0.append(token) }
            },
            clientRange: { clients }, kinhinVersion: setup["kinhinVersion"] as? String ?? "0.2.0",
            claimTimeout: .milliseconds(setup["claimTimeoutMs"] as? Int ?? 600_000),
            sleep: { _ in try await Task.sleep(for: .milliseconds(2)) })

        await listener.start()
        var cursor = 0
        var handled = 0
        for (index, step) in transcript.steps.enumerated() {
            if let frame = step["server"] as? [String: Any] {
                gateway.push(frame)
                handled += 1
                let target = handled
                try await until(transcript, index, "the listener to handle the frame") {
                    await listener.framesHandled >= target
                }
            } else if let expected = step["client"] {
                var found: [String: Any]?
                try await until(transcript, index, "kinhin to send \(expected)") {
                    let frames = gateway.sent.filter { $0["_tag"] as? String != "Ping" }
                    guard cursor < frames.count else { return false }
                    found = frames[cursor]
                    return true
                }
                cursor += 1
                guard RelayTranscript.contains(found, expected) else {
                    throw failure(transcript, index, "kinhin sent \(found ?? [:]), expected \(expected)")
                }
            } else if let action = step["engine"] as? String {
                try await engine(action, step, listener: listener, transcript: transcript, index: index)
            } else if let code = step["close"] as? Int {
                gateway.close(code: code, reason: step["reason"] as? String ?? "")
            } else if let expected = step["expect"] as? [String: Any] {
                var last: [String: Any] = [:]
                do {
                    try await until(transcript, index, "state \(expected)") {
                        last = await self.state(listener, gateway: gateway, probe: probe)
                        return RelayTranscript.contains(last, expected)
                    }
                } catch {
                    throw failure(transcript, index, "state \(last), expected \(expected)")
                }
            } else {
                throw failure(transcript, index, "unknown step \(step)")
            }
        }
        await listener.stop()
        let leftover = gateway.sent.filter { $0["_tag"] as? String != "Ping" }.dropFirst(cursor)
        let unexpected = leftover.filter { !(($0["tag"] as? String) == "Status") }
        XCTAssertTrue(unexpected.isEmpty, "\(transcript.name): kinhin also sent \(Array(unexpected))")
    }

    private func engine(
        _ action: String, _ step: [String: Any], listener: RelayListener, transcript: RelayTranscript, index: Int
    ) async throws {
        let runner = step["runner"] as? String ?? "vm-1"
        switch action {
        case "claim":
            let pool = (step["pool"] as? String).flatMap(RuntimeID.init(rawValue:))
            let claim = await listener.claim(runnerName: runner, runtime: pool)
            let expected = step["expect"] as? String
            guard claim?.jitConfig == expected else {
                throw failure(
                    transcript, index, "claimed \(claim?.jitConfig ?? "nothing"), expected \(expected ?? "nothing")")
            }
            if let savesCache = step["savesCache"] as? Bool, claim?.savesCache != savesCache {
                throw failure(transcript, index, "savesCache \(claim?.savesCache as Any), expected \(savesCache)")
            }
        case "started":
            await listener.runnerStarted(
                runner, cpus: step["cpus"] as? Int ?? 4, memoryMB: step["memoryMB"] as? Int ?? 8192)
        case "usage":
            await listener.recordUsage(
                runner,
                ResourceUsage(cpuPercent: step["cpuPercent"] as? Double, memoryUsedMB: step["memoryMB"] as? Int),
                perInstanceCores: step["perInstanceCores"] as? Bool ?? true)
        case "ended":
            await listener.runnerEnded(
                runner, succeeded: step["succeeded"] as? Bool ?? true, message: step["message"] as? String)
        case "tick":
            await listener.tick()
        case "drain":
            await listener.setDraining(step["on"] as? Bool ?? true)
        default:
            throw failure(transcript, index, "unknown engine step \(action)")
        }
    }

    private func state(_ listener: RelayListener, gateway: FakeRelayGateway, probe: Probe) async -> [String: Any] {
        let snapshot = await listener.snapshot()
        var out: [String: Any] = [
            "connected": snapshot.connected, "paused": snapshot.paused, "queued": snapshot.queued,
            "running": snapshot.running, "connections": gateway.connections.count,
            "tokens": gateway.connections.map(\.token), "saved": probe.saved.withLock { $0 },
            "waiting": [
                "jobs": snapshot.waiting.jobs, "spilled": snapshot.waiting.spilled, "message": snapshot.waiting.message,
            ],
            "finished": snapshot.finished.map { ["routeId": $0.routeId, "conclusion": $0.conclusion] },
            "error": snapshot.lastError.map(Self.name) ?? "none",
        ]
        out["pausedBy"] = snapshot.pausedBy
        return out
    }

    private static func name(_ error: RelayError) -> String {
        switch error {
        case .revoked: "revoked"
        case .replaced: "replaced"
        case .updateRequired(let minimum): "updateRequired:\(minimum)"
        case .rejected(let why): "rejected:\(why)"
        default: "\(error)"
        }
    }

    private func until(
        _ transcript: RelayTranscript, _ index: Int, _ what: String, timeout: Duration = .seconds(5),
        _ condition: () async -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !(await condition()) {
            guard ContinuousClock.now < deadline else {
                throw failure(transcript, index, "timed out waiting for \(what)")
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private func failure(_ transcript: RelayTranscript, _ index: Int, _ message: String) -> Error {
        NSError(
            domain: "RelayTranscriptReplay", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "\(transcript.name), step \(index): \(message)"])
    }
}
