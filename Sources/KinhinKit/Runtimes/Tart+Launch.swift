import Foundation
import Synchronization

// TartController — starting `tart run` and watching how it ends.
extension TartController {
    /// Softnet picks a random range for each VM and does not look whether another vmnet network, such as one of Apple
    /// container, holds it. It then ends within a second, so another start means another range.
    static let networkAttempts = 6

    /// A started `tart run`, watched for as long as Softnet needs to get its network.
    final class Launched: Sendable {
        private struct State {
            var tail = Data()
            /// Nothing more comes: every process that could print has closed its end.
            var drained = false
            var failed: Bool?
        }
        private let state = Mutex(State())
        /// Held until it is read to its end: the ended process lets go of it, and what is unread would go with it.
        let errors = Pipe()

        func append(_ chunk: Data) {
            state.withLock {
                $0.tail.append(chunk)
                if $0.tail.count > TartController.runTailBytes { $0.tail = $0.tail.suffix(TartController.runTailBytes) }
            }
        }
        func drained() { state.withLock { $0.drained = true } }
        func end(failed: Bool) { state.withLock { $0.failed = failed } }
        var tail: String {
            state.withLock { String(decoding: $0.tail, as: UTF8.self) }.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        /// Whether it ended because macOS refused its network. What it printed can arrive after its end, so a failure is
        /// judged once that is complete.
        func lostItsNetwork(within window: Duration) async throws -> Bool {
            var deadline = ContinuousClock.now.advanced(by: window)
            var sawEnd = false
            while ContinuousClock.now < deadline {
                let now = state.withLock { $0 }
                if let failed = now.failed {
                    guard failed else { return false }
                    let text = String(decoding: now.tail, as: UTF8.self)
                    if text.contains("failed to create vmnet network") { return true }
                    if now.drained { return false }
                    // A process it left behind may hold the output open.
                    if !sawEnd { deadline = .now.advanced(by: .seconds(10)) }
                    sawEnd = true
                }
                try await Task.sleep(for: .milliseconds(50))
            }
            return false
        }
    }

    /// Starts `tart run`, which blocks while the VM runs, detached and returns.
    func launch(_ name: String, _ arguments: [String], softnet: Bool) throws -> Launched {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments
        process.environment = Self.runEnvironment(base: ProcessInfo.processInfo.environment, softnet: softnet)
        process.standardOutput = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        // stderr is drained into a short tail so an exit can be explained
        // (a boot failure otherwise surfaces only as an IP timeout minutes later).
        let launched = Launched()
        let errors = launched.errors
        errors.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                launched.drained()
                return
            }
            launched.append(chunk)
        }
        process.standardError = errors
        process.terminationHandler = { finished in
            Self.logRunExit(
                vm: name, status: finished.terminationStatus, reason: finished.terminationReason, tail: launched.tail)
            launched.end(failed: finished.terminationStatus != 0 || finished.terminationReason != .exit)
        }
        do {
            try process.runWithClearSignalMask()
        } catch {
            errors.fileHandleForReading.readabilityHandler = nil
            throw TartError.commandFailed(what: "run \(name)", stderr: error.localizedDescription)
        }
        // Do not wait — the VM keeps running in its own process.
        return launched
    }

    /// How much of `tart run`'s stderr an exit report keeps.
    static let runTailBytes = 2048

    /// Reports that a VM's `tart run` process ended. A clean exit is the
    /// normal end of a VM (`tart stop`); anything else is a crash, so the
    /// reason and stderr tail are logged where the VM's log lines are.
    static func logRunExit(vm: String, status: Int32, reason: Process.TerminationReason, tail: String) {
        if status == 0, reason == .exit {
            Log.info(vm, "tart run exited")
        } else {
            let how = reason == .uncaughtSignal ? "killed by signal \(status)" : "exited with status \(status)"
            Log.warn(vm, "tart run \(how)" + (tail.isEmpty ? "" : ": \(tail)"))
        }
    }
}
