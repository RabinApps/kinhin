import CKinhinSandbox
import Darwin

/// The processes of one sandboxed run, a `setsid` child that left the run's process group included.
///
/// A process cannot leave its sandbox, so the sandbox tells whose it is: one that may read `readable`, may not read
/// `unreadable` and started after `readable` was written. An unsandboxed process may read both, and one of another run
/// neither. `SandboxReaper.swift` in KinhinKit does the same for the Swift engine.
struct RunProcesses {
    struct Found: Encodable, Equatable {
        var processes: [pid_t] = []
        /// Whether nothing is left that belongs to the run: the time was enough, and every process could be examined.
        var isComplete = true
    }

    /// What the system says about processes. Tests bring what a real system rarely does.
    struct System {
        /// 1 yes, 0 no, -1 unknown.
        var mayRead: (pid_t, String) -> Int32 = { kinhin_sandbox_may_read($0, $1) }
        /// Returns 0, or the error number.
        var signal: (pid_t, Int32) -> Int32 = { kill($0, $1) == 0 ? 0 : errno }
        /// The processes of this user that started then or later, without this one. `nil` when it does not say.
        var processes: (timeval) -> [pid_t]? = RunProcesses.processes(since:)
    }

    private enum Belongs { case yes, no, unknown }

    private static let emptyPassesToStop = 50
    /// Only a run that keeps forking needs it all.
    static let limit = Duration.seconds(8)

    private let readable: String
    private let unreadable: String
    private let since: timeval
    private let system: System
    private let limit: Duration

    /// Both files have to be there: the system answers "denied" for one that is not, about every process.
    init(
        readable: String, unreadable: String, system: System = System(), limit: Duration = Self.limit
    ) throws(Rpc.Refusal) {
        self.readable = try Self.resolved(readable)
        self.unreadable = try Self.resolved(unreadable)
        var info = stat()
        guard stat(self.readable, &info) == 0 else { throw Self.missing(readable) }
        since = timeval(tv_sec: info.st_mtimespec.tv_sec, tv_usec: suseconds_t(info.st_mtimespec.tv_nsec / 1_000))
        self.system = system
        self.limit = limit
    }

    /// Looks once and changes nothing.
    func look() -> Found {
        guard let processes = system.processes(since) else { return Found(isComplete: false) }
        var found = Found()
        for pid in processes.sorted() {
            switch belongs(pid) {
            case .yes: found.processes.append(pid)
            case .no: break
            case .unknown: found.isComplete = false
            }
        }
        return found
    }

    /// Ends them. Stops each as soon as it is found and looks until many passes in a row find nothing, so one that keeps
    /// forking is caught too. Only then are they killed.
    func end() -> Found {
        var found = Found()
        var emptyPasses = 0
        let deadline = ContinuousClock.now + limit
        while emptyPasses < Self.emptyPassesToStop {
            guard ContinuousClock.now < deadline, let processes = system.processes(since) else {
                found.isComplete = false
                break
            }
            emptyPasses += 1
            found.isComplete = true
            // Newest first: the last link of a chain of forks is the one that still runs.
            for pid in processes.sorted(by: >) where !found.processes.contains(pid) {
                switch belongs(pid) {
                case .no: continue
                case .unknown: found.isComplete = false
                case .yes:
                    guard stop(pid) else { continue }
                    found.processes.append(pid)
                    emptyPasses = 0
                }
            }
        }
        for pid in found.processes {
            let error = system.signal(pid, SIGKILL)
            if error != 0 && error != ESRCH { found.isComplete = false }
        }
        return found
    }

    /// Asks again once the process cannot move: one that was caught while it entered its sandbox answers differently then.
    private func stop(_ pid: pid_t) -> Bool {
        _ = system.signal(pid, SIGSTOP)
        if belongs(pid) == .yes { return true }
        _ = system.signal(pid, SIGCONT)
        return false
    }

    /// `unreadable` is asked first. A process can enter a sandbox between the two questions but never leaves one, so only
    /// after a "denied" is the second answer about the same sandbox.
    private func belongs(_ pid: pid_t) -> Belongs {
        let outside = system.mayRead(pid, unreadable)
        guard outside == 0 else { return outside == 1 ? .no : .unknown }
        let inside = system.mayRead(pid, readable)
        guard inside == 1 else { return inside == 0 ? .no : .unknown }
        // This process is in no sandbox. When it is denied too, the file is gone, and every process looks like the run's.
        return system.mayRead(getpid(), unreadable) == 1 ? .yes : .unknown
    }

    /// `realpath`: the sandbox compares paths without links, and Foundation's own way strips `/private`.
    private static func resolved(_ path: String) throws(Rpc.Refusal) -> String {
        guard path.hasPrefix("/"), let real = realpath(path, nil) else { throw missing(path) }
        defer { free(real) }
        return String(cString: real)
    }

    private static func missing(_ path: String) -> Rpc.Refusal {
        Rpc.Refusal(code: "noSuchFile", message: "\(path) is not the full path of a file that is there")
    }

    private static func processes(since: timeval) -> [pid_t]? {
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
        var size = 0
        guard sysctl(&name, u_int(name.count), nil, &size, nil, 0) == 0 else { return nil }
        let stride = MemoryLayout<kinfo_proc>.stride
        // Room for processes that appear between the two calls.
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
        size = list.count * stride
        guard sysctl(&name, u_int(name.count), &list, &size, nil, 0) == 0 else { return nil }
        return list.prefix(size / stride).compactMap { entry in
            let pid = entry.kp_proc.p_pid
            let start = entry.kp_proc.p_un.__p_starttime
            let isOurs = pid > 1 && pid != getpid()
            return isOurs && (start.tv_sec, start.tv_usec) >= (since.tv_sec, since.tv_usec) ? pid : nil
        }
    }
}
