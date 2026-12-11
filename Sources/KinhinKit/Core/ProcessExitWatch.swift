#if !canImport(Darwin)
    import Foundation
    import Glibc

    /// Reports a child's exit status as soon as the child has exited.
    ///
    /// swift-corelibs `Process` learns of an exit from a descriptor the child's own descendants inherit, so one that
    /// outlives the child holds back `terminationHandler` until it ends too. `WNOWAIT` leaves the child for
    /// Foundation to reap.
    func watchExit(of pid: pid_t, report: @escaping @Sendable (Int32) -> Void) -> Task<Void, Never> {
        Task.detached {
            while !Task.isCancelled {
                var info = siginfo_t()
                // Fails once Foundation has reaped the child, and its handler has the exit then.
                guard waitid(P_PID, id_t(pid), &info, WEXITED | WNOHANG | WNOWAIT) == 0 else { return }
                if info._sifields._sigchld.si_pid == pid {
                    report(info._sifields._sigchld.si_status)
                    return
                }
                do {
                    try await Task.sleep(for: .milliseconds(100))
                } catch {
                    return  // cancelled: the exit is already known
                }
            }
        }
    }
#endif
