import CKinhinSandbox
import Foundation

#if canImport(Darwin)
    import Darwin
#endif

/// Ends the processes a sandboxed run left behind, a `setsid` child that left the run's process group included.
///
/// A process cannot leave its Seatbelt sandbox, so the sandbox identifies it: a process belongs to a run when it may
/// read that run's `inside` marker, may not read the `outside` one, and started after the run did. An unsandboxed
/// process may read both, and another run's process may read neither.
///
/// `outside` is asked first. A process can enter a sandbox between the two questions but never leaves or changes one,
/// so only a denied first answer makes the second one about the same sandbox. The other order killed processes that
/// were still entering one, any program's.
///
/// On Linux a run has a process namespace of its own, and the kernel ends every process in it with bubblewrap. Only
/// bubblewrap itself can be left, when `srt` was killed without a chance to end it.
struct SandboxReaper: Sendable, Equatable {
    /// Readable by this run's processes only. Its modification time is when the run began.
    let inside: URL
    /// Readable by no sandboxed run.
    let outside: URL
    /// The run's working directory.
    let run: URL

    init(directory: SandboxTaskDirectory) {
        inside = directory.insideMarker
        outside = directory.outsideMarker
        run = directory.work
    }

    private static let emptyPassesToStop = 50

    /// Creates the markers; `sandbox_check` answers "denied" for a path that does not exist.
    func prepare() throws {
        try Paths.writePrivateFile(Data(), to: outside)
        try Paths.writePrivateFile(Data(), to: inside)
    }

    /// Kills every process of the run and returns their IDs. Stops each as soon as it is found and keeps looking until
    /// many passes in a row find nothing, so one that keeps forking is caught too.
    @discardableResult
    func reap() -> [pid_t] {
        #if canImport(Darwin)
            guard let inside = Self.resolved(inside), let outside = Self.resolved(outside),
                let since = Self.modified(inside)
            else { return [] }
            var found: [pid_t] = []
            var emptyPasses = 0
            // Only a process that keeps forking runs into the deadline, and a loaded machine (a TSan run) is slow enough
            // to let one outrun two seconds, so it is longer than the passes it normally needs.
            let deadline = Date().addingTimeInterval(8)
            while emptyPasses < Self.emptyPassesToStop, Date() < deadline {
                emptyPasses += 1
                // Newest first: the last link of a fork chain is the one still running.
                for pid in Self.processes(since: since).sorted(by: >)
                where !found.contains(pid) && kinhin_sandbox_may_read(pid, outside) == 0
                    && kinhin_sandbox_may_read(pid, inside) == 1
                {
                    kill(pid, SIGSTOP)
                    // Asked again once it cannot move: a process caught while its sandbox was being applied (the
                    // reap tests failed on this under load) answers differently when it is standing still.
                    guard kinhin_sandbox_may_read(pid, outside) == 0 && kinhin_sandbox_may_read(pid, inside) == 1 else {
                        kill(pid, SIGCONT)
                        continue
                    }
                    found.append(pid)
                    emptyPasses = 0
                }
            }
            for pid in found { kill(pid, SIGKILL) }
            if !found.isEmpty { Log.info("sandbox", "ended \(found.count) process(es) a task left behind") }
            return found
        #else
            let found = Self.bubblewraps(of: run)
            for pid in found { kill(pid, SIGKILL) }
            if !found.isEmpty { Log.info("sandbox", "ended a run its sandbox tool left behind") }
            return found
        #endif
    }

    #if !canImport(Darwin)
        /// This user's `bwrap` processes that were given `run` as an argument. A sandboxed process is in another
        /// process namespace of its own making, but its name and arguments are its own to choose, so it can pass for
        /// one: it is this run's, and ending it is right.
        private static func bubblewraps(of run: URL) -> [pid_t] {
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? []  // none: nothing to end
            return entries.compactMap { pid_t($0) }.filter { pid in
                var info = stat()
                guard pid > 1, pid != getpid(), stat("/proc/\(pid)", &info) == 0, info.st_uid == getuid(),
                    // A process that ended meanwhile has nothing to read.
                    let data = try? Data(contentsOf: URL(fileURLWithPath: "/proc/\(pid)/cmdline"))
                else { return false }
                let arguments = data.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
                return arguments.first?.hasSuffix("/bwrap") == true && arguments.contains(run.path)
            }
        }
    #endif

    #if canImport(Darwin)
        /// `realpath`: the sandbox compares resolved paths, and Foundation's resolving strips `/private`.
        private static func resolved(_ url: URL) -> String? {
            var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
            guard realpath(url.path, &buffer) != nil else { return nil }
            return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }

        private static func modified(_ path: String) -> timeval? {
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            return timeval(
                tv_sec: info.st_mtimespec.tv_sec, tv_usec: suseconds_t(info.st_mtimespec.tv_nsec / 1_000))
        }

        /// This user's processes started at or after `since`, this one excluded.
        private static func processes(since: timeval) -> [pid_t] {
            var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
            var size = 0
            guard sysctl(&name, u_int(name.count), nil, &size, nil, 0) == 0 else { return [] }
            let stride = MemoryLayout<kinfo_proc>.stride
            // Room for processes that appear between the two calls.
            var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
            size = list.count * stride
            guard sysctl(&name, u_int(name.count), &list, &size, nil, 0) == 0 else { return [] }
            return list.prefix(size / stride).compactMap { entry in
                let pid = entry.kp_proc.p_pid
                let start = entry.kp_proc.p_un.__p_starttime
                guard pid > 1, pid != getpid(), (start.tv_sec, start.tv_usec) >= (since.tv_sec, since.tv_usec) else {
                    return nil
                }
                return pid
            }
        }
    #endif
}
