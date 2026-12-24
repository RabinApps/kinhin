import Foundation
import KinhinKit

/// `kinhin setup repair docker` on Linux. It needs sudo, so it shows every command and runs none without a yes.
extension SetupRepairCommand {
    static func repairLinuxDocker(
        _ plan: LinuxDockerPlan, confirmed: Bool,
        interactive: Bool = isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1,
        terminal: TerminalCommandRunning = TerminalCommand(),
        find: (String) -> String? = { Paths.findExecutable(named: $0) },
        answer: () -> String? = { readLine() }, output: (String) -> Void = { print($0) }
    ) throws {
        let steps: LinuxDockerPlan.Steps
        switch plan {
        case .ready:
            output("Docker is already installed, and you can use it")
            return
        case .stop(let why): throw CLIError(why, exit: .runtime)
        case .run(let found): steps = found
        }
        output("To \(steps.title), kinhin would run:\n")
        for command in steps.commands { output("  \(command.joined(separator: " "))") }
        output("")
        for note in steps.notes { output(note) }
        if !confirmed {
            guard interactive else {
                throw CLIError(
                    "nothing was changed: run this in a terminal to be asked, or add --yes to run the commands",
                    exit: .usage)
            }
            output("Run these commands? [y/N]")
            guard let reply = answer()?.trimmingCharacters(in: .whitespaces).lowercased(), ["y", "yes"].contains(reply)
            else {
                output("nothing was changed")
                return
            }
        }
        // Into a pipe or a file, print() holds text back, and the commands' own output would come first.
        fflush(nil)
        try steps.run(interactive: interactive, terminal: terminal, find: find)
        output("\nDone. \(steps.afterwards)")
    }
}
