import Foundation
import Synchronization

@testable import KinhinKit

/// `OutsideRunner` without processes: directories are the keys of `specs`.
final class FakeOutsideRunners: OutsideRunning, Sendable {
    private struct State: Sendable {
        var specs: [String: OutsideRunner.Spec] = [:]
        var running: Set<String> = []
        var logs: [String: String] = [:]
        var missing: String?
        var failListing = false
        /// Ordered "prepare:id", "start:id:runner", "stop:id" and "remove:id".
        var events: [String] = []
        var bundles: [String] = []
    }
    private let state = Mutex(State())

    var specs: [String: OutsideRunner.Spec] { state.withLock { $0.specs } }
    var events: [String] { state.withLock { $0.events } }
    var bundles: [String] { state.withLock { $0.bundles } }
    var missing: String? {
        get { state.withLock { $0.missing } }
        set { state.withLock { $0.missing = newValue } }
    }
    var failListing: Bool {
        get { state.withLock { $0.failListing } }
        set { state.withLock { $0.failListing = newValue } }
    }

    /// An instance a previous daemon made.
    func seed(
        _ id: String, running: Bool = true, log: String? = nil, environment: StepEnvironmentKind? = nil
    ) {
        let spec = OutsideRunner.Spec(
            id: id, image: "tahoe-base", cpu: 4, memoryMB: 8192, diskGB: nil, tartPath: nil, bootTimeout: 30,
            program: "/agent/bitbucket-runner", environment: environment)
        state.withLock {
            $0.specs[id] = spec
            if running { $0.running.insert(id) }
            $0.logs[id] = log
        }
    }

    func setLog(_ log: String, of id: String) { state.withLock { $0.logs[id] = log } }
    /// The helper ends behind the fleet's back.
    func crash(_ id: String) { state.withLock { _ = $0.running.remove(id) } }

    func missingPrerequisite(tartPath: String?) -> String? { missing }
    func missingContainerPrerequisite() -> String? { missing }
    func missingDockerPrerequisite() -> String? { missing }
    func prepare(_ spec: OutsideRunner.Spec) throws {
        state.withLock {
            $0.specs[spec.id] = spec
            $0.events.append("prepare:\(spec.id)")
        }
    }
    func start(id: String, runner: String, bundle: String) async throws {
        state.withLock {
            $0.running.insert(id)
            $0.bundles.append(bundle)
            $0.events.append("start:\(id):\(runner)")
        }
    }
    func isRunning(id: String) -> Bool { state.withLock { $0.running.contains(id) } }
    func stop(id: String) async {
        state.withLock {
            $0.running.remove(id)
            $0.events.append("stop:\(id)")
        }
    }
    func existingIDs() throws -> [String] {
        try state.withLock {
            if $0.failListing { throw CocoaError(.fileReadNoPermission) }
            return $0.specs.keys.sorted()
        }
    }
    func owns(_ id: String) -> Bool { state.withLock { $0.specs[id] != nil } }
    func spec(of id: String) -> OutsideRunner.Spec? { state.withLock { $0.specs[id] } }
    func log(id: String, runner: String) throws -> Data? { state.withLock { $0.logs[id].map { Data($0.utf8) } } }
    func removeDirectory(id: String) throws {
        state.withLock {
            $0.specs[id] = nil
            $0.events.append("remove:\(id)")
        }
    }
}
