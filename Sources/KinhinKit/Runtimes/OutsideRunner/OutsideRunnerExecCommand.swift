import Foundation

/// `kinhin __outside-runner-exec [--exec P] [--write P] [--read P] [--tcp PORT] -- program [arguments…]`, the first
/// thing bubblewrap runs for an outside runner on a Linux host: it confines itself with Landlock
/// (`OutsideRunnerLandlock`) and becomes `program`. Without Landlock it refuses, and nothing runs.
public enum OutsideRunnerExecCommand {
    public static let command = "__outside-runner-exec"

    /// Returns only when it could not become the program: the exit status.
    public static func run(_ arguments: [String]) -> Int32 {
        do {
            let (rules, command) = try OutsideRunnerLandlock.parse(arguments)
            try rules.enforce()
            let cArguments = command.map { strdup($0) } + [nil]
            execv(command[0], cArguments)
            return fail("cannot run \(command[0]): \(String(cString: strerror(errno)))", status: 127)
        } catch {
            return fail(error.localizedDescription, status: 1)
        }
    }

    private static func fail(_ why: String, status: Int32) -> Int32 {
        _ = OutsideRunnerFrame.writeAll(Data("kinhin: \(why)\n".utf8), to: 2)
        return status
    }
}
