import Foundation

extension Process {
    /// Blocks until the child has exited. Use this in tests instead of `waitUntilExit()`, which on Linux can miss
    /// the exit and never return.
    public func waitForExit() {
        #if os(Linux)
            while isRunning { usleep(1000) }
        #else
            waitUntilExit()
        #endif
    }
}

/// Whether the tests run on Linux, for the few that describe something only a Mac host does.
public var hostIsLinux: Bool {
    #if os(Linux)
        true
    #else
        false
    #endif
}
