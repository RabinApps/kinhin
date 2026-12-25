import Darwin

/// Gives up this process's connection to `launchd`, then becomes another program.
///
/// `launchd` starts loaded jobs for whoever asks and asks no sandbox about it, so no rule of the sandbox can forbid it.
/// Every such request travels over the bootstrap port that a process inherits, and nothing gets one back that has none.
/// `SandboxDetach.swift` in KinhinKit does the same for the Swift engine.
enum Detach {
    /// Returns only when it fails, with the reason.
    static func exec(_ arguments: [String]) -> String {
        guard let program = arguments.first, program.hasPrefix("/") else {
            return "detach takes the full path of a program"
        }
        // The registered ports are inherited too, and can hold the same right.
        guard task_set_special_port(mach_task_self_, TASK_BOOTSTRAP_PORT, mach_port_t(MACH_PORT_NULL)) == KERN_SUCCESS,
            mach_ports_register(mach_task_self_, nil, 0) == KERN_SUCCESS
        else { return "cannot give up the connection to launchd" }
        execv(program, arguments.map { strdup($0) } + [nil])
        return "cannot run \(program): \(String(cString: strerror(errno)))"
    }
}
