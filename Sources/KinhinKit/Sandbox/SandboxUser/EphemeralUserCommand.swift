import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// The root helper's ephemeral-user operations: `kinhin sandbox ephemeral create|probe|remove <slot>|run <slot>`.
///
/// Run by `kinhin` itself, as the helper copy `sandbox install` made, through the sudoers rule `ephemeralRule`, which
/// allows only those words: a slot is a number of `EphemeralUser.slots`, and the record it stands for is read by root
/// from the slot's file (`EphemeralUserRoot`). It is dispatched before anything else in `main` (like `SandboxDetach`),
/// reads no config and changes nothing unless it is root and the caller is the installing user. `run` replaces the
/// process with the shell it starts, so its script comes on stdin and nothing of this program stays in the way.
public enum EphemeralUserCommand {
    /// `kinhin sandbox ephemeral`: the words before each operation.
    public static let arguments = ["sandbox", "ephemeral"]

    /// A slot operand, written exactly as the sudoers rule writes it: `"1"`, never `"01"` or `"+1"`.
    static func slot(_ text: String) throws -> Int {
        guard let slot = Int(text), String(slot) == text, EphemeralUser.slots.contains(slot) else {
            throw SandboxError.separateUser("'\(text)' is not an ephemeral user slot")
        }
        return slot
    }

    /// What the command printed and how it ended. `stdout` is for the caller to read, `stderr` for the person.
    public struct Output: Equatable, Sendable {
        public var exitCode: Int32
        public var stdout: String
        public var stderr: String
    }

    /// Runs one operation. `args` are the words after `sandbox ephemeral`. `exec` replaces this process with the argv
    /// given and returns only when that fails, with the reason.
    static func run(_ args: [String], root: EphemeralUserRoot, exec: ([String]) -> String) -> Output {
        do {
            let operands = Array(args.dropFirst())
            switch (args.first ?? "", operands.count) {
            case ("create", 0):
                let user = try root.create()
                return Output(
                    exitCode: 0, stdout: "\(user.slot) \(user.name) \(user.uid) \(user.gid) \(user.home)\n",
                    stderr: "")
            case ("probe", 0):
                try root.probe()
                return Output(exitCode: 0, stdout: "", stderr: "")
            case ("remove", 1):
                try root.remove(slot: try slot(operands[0]))
                return Output(exitCode: 0, stdout: "", stderr: "")
            case ("run", 1):
                let argv = try root.runArguments(slot: try slot(operands[0]))
                // Only on failure does this return.
                return Output(exitCode: 1, stdout: "", stderr: "kinhin: \(exec(argv))\n")
            default:
                return Output(
                    exitCode: 2, stdout: "",
                    stderr: "kinhin: usage: sandbox ephemeral create | probe | remove <slot> | run <slot>\n")
            }
        } catch {
            return Output(exitCode: 1, stdout: "", stderr: "kinhin: \(error.localizedDescription)\n")
        }
    }

    /// Replaces this process with `argv`, keeping its connection to `launchd`: `launchctl asuser` needs it to move the
    /// run into the user's domain. Returns only on failure, with the reason.
    static func replaceProcess(_ argv: [String]) -> String {
        #if canImport(Darwin)
            guard let program = argv.first, program.hasPrefix("/") else { return "the program must have a full path" }
            let cArguments = argv.map { strdup($0) } + [nil]
            execv(program, cArguments)
            return "cannot run \(program): \(String(cString: strerror(errno)))"
        #else
            return "ephemeral users are only for macOS"
        #endif
    }

    /// The live command: this process's identity and the live system.
    public static func live(_ args: [String]) -> Output {
        #if canImport(Darwin)
            let environment = ProcessInfo.processInfo.environment
            let root = EphemeralUserRoot(
                layout: .standard, system: LiveSandboxUserSystem(), effectiveUID: geteuid(),
                callerUID: environment["SUDO_UID"].flatMap { UInt32($0) },
                randomHex: { String(format: "%08x", UInt32.random(in: UInt32.min...UInt32.max)) })
            return run(args, root: root) { argv in replaceProcess(argv) }
        #else
            return Output(exitCode: 1, stdout: "", stderr: "kinhin: ephemeral users are only for macOS\n")
        #endif
    }
}
