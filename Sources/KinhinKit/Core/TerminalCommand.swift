import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// Runs a command in the user's own terminal and returns its exit status.
public protocol TerminalCommandRunning: Sendable {
    func run(_ argv: [String]) throws -> Int32
}

/// A child that shares this process's terminal, so `sudo` can ask for a password. `Process` cannot do this: it gives
/// the child a process group of its own, and the kernel then stops it as soon as it reads from the terminal.
public struct TerminalCommand: TerminalCommandRunning {
    public init() {}

    public func run(_ argv: [String]) throws -> Int32 {
        guard let path = argv.first else { throw ShellError.launchFailed("empty argv") }
        var arguments: [UnsafeMutablePointer<CChar>?] = argv.map { strdup($0) }
        arguments.append(nil)
        defer { arguments.forEach { free($0) } }

        // Task threads block nearly every signal on Linux, and the CLI ignores SIGINT to handle it itself. A child
        // inherits both, so without this Ctrl-C would not stop it.
        #if canImport(Darwin)
            var attributes: posix_spawnattr_t?
        #else
            var attributes = posix_spawnattr_t()
        #endif
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        var noSignals = sigset_t()
        sigemptyset(&noSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignals)
        var defaults = sigset_t()
        sigemptyset(&defaults)
        for signal in [SIGINT, SIGQUIT, SIGTERM, SIGPIPE] { sigaddset(&defaults, signal) }
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF))

        var child: pid_t = 0
        let launched = posix_spawn(&child, path, nil, &attributes, arguments, environ)
        guard launched == 0 else {
            throw ShellError.launchFailed("\(path): \(String(cString: strerror(launched)))")
        }
        var status: Int32 = 0
        while waitpid(child, &status, 0) == -1 {
            guard errno == EINTR else {
                throw ShellError.launchFailed("\(path): \(String(cString: strerror(errno)))")
            }
        }
        // The low seven bits name the signal that ended the child, if one did.
        let signal = status & 0x7f
        return signal == 0 ? (status >> 8) & 0xff : 128 + signal
    }
}
