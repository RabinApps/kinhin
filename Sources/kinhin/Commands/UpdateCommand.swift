import Foundation
import KinhinKit

/// `kinhin update`: updates this copy of kinhin the way it was installed.
enum UpdateCommand {
    /// Exits 0 when updated or current, 1 when `--check` found another version or nothing could be changed (an
    /// unmanaged copy), 2 for a malformed `--version`.
    static func run(_ args: [String]) async throws {
        let options = SelfUpdate.Options(
            checkOnly: args.contains("--check"), force: args.contains("--force"),
            version: flag("--version", in: args))
        let outcome: SelfUpdate.Outcome
        do {
            let context = try SelfUpdate.Context.live(say: { line in
                print(line)
                // A child writes to the same terminal next; a buffered line would land after its output.
                fflush(nil)
            })
            outcome = try await SelfUpdate().update(options, in: context)
        } catch let error as SelfUpdate.UpdateError {
            if case .notAVersion = error { fail(error.localizedDescription, exit: .usage) }
            fail(error.localizedDescription, exit: .runtime)
        } catch {
            fail(error)
        }
        ExitRule.finish(healthy: outcome == .updated || outcome == .upToDate)
    }
}
