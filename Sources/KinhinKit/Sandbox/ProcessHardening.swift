import CKinhinSandbox
import Foundation

/// What kinhin does to its own process at startup, before a sandboxed task can be running beside it.
public enum ProcessHardening {
    /// Hides this process's environment (tokens a dev run or CI passes in) from other processes of the same user,
    /// sandboxed tasks included. Programs kinhin starts are not covered. Does nothing on Linux.
    ///
    /// The restricted flag alone is not enough: with System Integrity Protection off, as in the macOS VM images
    /// kinhin's own CI runs in, the kernel ignores it. So the environment the process started with is erased too.
    public static func markRestricted() {
        #if canImport(Darwin)
            if kinhin_scrub_initial_environment() != 0 {
                Log.warn("sandbox", "could not erase part of the environment this process started with")
            }
            if kinhin_mark_restricted() != 0 {
                Log.warn("sandbox", "could not hide this process's environment (csops errno \(errno))")
            }
        #endif
    }

    static var isRestricted: Bool { kinhin_is_restricted() == 1 }
}
