import Foundation
import Synchronization

// The few C calls whose names or types differ between Darwin and Glibc.
#if canImport(Darwin)
    import Darwin

    let streamSocketType = SOCK_STREAM
    func systemOpen(_ path: String, _ flags: Int32, _ mode: mode_t = 0) -> Int32 { Darwin.open(path, flags, mode) }
    func systemClose(_ fd: Int32) -> Int32 { Darwin.close(fd) }
    func systemBind(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        Darwin.bind(fd, address, length)
    }
    func systemRead(_ fd: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        Darwin.read(fd, buffer, count)
    }

    /// True when the peer of a unix-socket connection runs as our own user.
    func peerRunsAsCurrentUser(_ fd: Int32) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == geteuid()
    }
#else
    import Glibc

    let streamSocketType = Int32(SOCK_STREAM.rawValue)
    func systemOpen(_ path: String, _ flags: Int32, _ mode: mode_t = 0) -> Int32 { Glibc.open(path, flags, mode) }
    func systemClose(_ fd: Int32) -> Int32 { Glibc.close(fd) }
    func systemBind(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        Glibc.bind(fd, address, length)
    }
    func systemRead(_ fd: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        Glibc.read(fd, buffer, count)
    }

    /// `struct ucred`, which Glibc only declares under `_GNU_SOURCE`.
    private struct PeerCredentials {
        var pid: pid_t = 0
        var uid: uid_t = .max
        var gid: gid_t = .max
    }

    /// True when the peer of a unix-socket connection runs as our own user.
    func peerRunsAsCurrentUser(_ fd: Int32) -> Bool {
        var credentials = PeerCredentials()
        var length = socklen_t(MemoryLayout<PeerCredentials>.size)
        return getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &credentials, &length) == 0 && credentials.uid == geteuid()
    }
#endif

extension Process {
    /// `run()`, with a child that can be signalled. Linux Foundation hands the child the launching thread's signal
    /// mask, and dispatch and task threads block nearly everything, so SIGTERM would do nothing.
    public func runWithClearSignalMask() throws {
        #if !canImport(Darwin)
            var none = sigset_t()
            var saved = sigset_t()
            sigemptyset(&none)
            pthread_sigmask(SIG_SETMASK, &none, &saved)
            defer { pthread_sigmask(SIG_SETMASK, &saved, nil) }
        #endif
        ProcessLaunchGuard.check(self)
        try run()
    }
}

/// A seam for the test process: called with every `Process` started through `runWithClearSignalMask` (the shell
/// runner and the detached `tart run` launches) just before it runs. Always nil in the product; the tests install a
/// check that stops a real `tart`, `container` or `docker` from being started (`KinhinTestSupport.TestSandbox`).
enum ProcessLaunchGuard {
    /// The closure is boxed: held directly, `Mutex` rewraps it on every read, so each launch would add two stack
    /// frames to the next one until the stack overflowed (see the Style section of CONTRIBUTING.md).
    private struct Hook: Sendable {
        let check: @Sendable (Process) -> Void
    }

    private static let hook = Mutex<Hook?>(nil)

    static func install(_ check: @escaping @Sendable (Process) -> Void) {
        hook.withLock { $0 = Hook(check: check) }
    }

    static func check(_ process: Process) {
        let hook = hook.withLock { $0 }
        hook?.check(process)
    }
}
