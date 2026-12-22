import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// Gives up a process's connection to `launchd`, then becomes another program.
///
/// `launchd` lets every local user start another user's loaded job by its name, and asks no sandbox about it, so no
/// `srt` rule can forbid it. Every such request travels over the bootstrap port a process inherits from its parent.
/// Without one, a sandbox user's run cannot ask `launchd` anything, and nothing it starts can get one back: the
/// processes that still hold one are root's. See docs/isolation.md for what stops working with it.
public enum SandboxDetach {
    /// The arguments that make `kinhin` do this and nothing else: `kinhin sandbox detach <program> [arguments…]`.
    public static let arguments = ["sandbox", "detach"]

    /// This program, when it is one that answers `sandbox detach` (`kinhin` and the app both do, first thing in
    /// `main`): what a run under the person's own user starts through. Nil elsewhere, in a test runner for one, and
    /// then such runs keep their connection to `launchd`.
    public static func helper() -> String? {
        #if canImport(Darwin)
            // The image itself, not the stable path a LaunchAgent gets: that one can name another release.
            let image = (try? Daemon.executableImagePath()) ?? ""  // an unknown image is refused below
            let path = URL(fileURLWithPath: image).standardizedFileURL.resolvingSymlinksInPath().path
            guard !image.isEmpty, let helper = helper(executable: path) else {
                Log.warn(
                    "sandbox",
                    "this program (\(image)) cannot start a run without launchd; generic and node runs keep "
                        + "their connection to it")
                return nil
            }
            return helper
        #else
            return nil
        #endif
    }

    static func helper(executable path: String) -> String? {
        let name = URL(fileURLWithPath: path).lastPathComponent
        return path.hasPrefix("/") && (name == "kinhin" || name == "kinhin-app") ? path : nil
    }

    /// Replaces this process with `argv`, without a bootstrap port. Returns only on failure, with the reason.
    public static func exec(_ argv: [String]) -> String {
        #if canImport(Darwin)
            guard let program = argv.first, program.hasPrefix("/") else {
                return "detach takes the full path of a program"
            }
            // The registered ports are inherited too, and can hold the same right.
            guard
                task_set_special_port(mach_task_self_, TASK_BOOTSTRAP_PORT, mach_port_t(MACH_PORT_NULL))
                    == KERN_SUCCESS,
                mach_ports_register(mach_task_self_, nil, 0) == KERN_SUCCESS
            else { return "cannot give up the connection to launchd" }
            let cArguments = argv.map { strdup($0) } + [nil]
            execv(program, cArguments)
            return "cannot run \(program): \(String(cString: strerror(errno)))"
        #else
            return "detach is only for macOS"
        #endif
    }
}
