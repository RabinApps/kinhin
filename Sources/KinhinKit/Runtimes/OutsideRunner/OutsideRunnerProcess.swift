import Foundation

#if canImport(Darwin)
    import CKinhinSandbox
    import Darwin
#endif

/// One process for as long as it lives: its ID alone can belong to another one later.
struct OutsideRunnerProcess: Codable, Equatable, Sendable {
    let pid: Int32
    let startSeconds: Int
    let startMicroseconds: Int

    /// The running process with this ID; nil when there is none or it has ended and only waits to be collected.
    init?(pid: pid_t) {
        guard pid > 0, let entry = Self.table.first(where: { $0.process.pid == pid }) else { return nil }
        self = entry.process
    }

    private init(pid: Int32, startSeconds: Int, startMicroseconds: Int) {
        self.pid = pid
        self.startSeconds = startSeconds
        self.startMicroseconds = startMicroseconds
    }

    var isAlive: Bool { OutsideRunnerProcess(pid: pid) == self }

    struct Entry { let process: OutsideRunnerProcess }

    /// This user's live processes.
    static var table: [Entry] {
        #if canImport(Darwin)
            var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
            var size = 0
            guard sysctl(&name, u_int(name.count), nil, &size, nil, 0) == 0 else { return [] }
            let stride = MemoryLayout<kinfo_proc>.stride
            // Room for processes that appear between the two calls.
            var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
            size = list.count * stride
            guard sysctl(&name, u_int(name.count), &list, &size, nil, 0) == 0 else { return [] }
            return list.prefix(size / stride).compactMap { entry in
                guard entry.kp_proc.p_pid > 1, Int32(entry.kp_proc.p_stat) != SZOMB else { return nil }
                let start = entry.kp_proc.p_un.__p_starttime
                return Entry(
                    process: OutsideRunnerProcess(
                        pid: entry.kp_proc.p_pid, startSeconds: start.tv_sec, startMicroseconds: Int(start.tv_usec)))
            }
        #else
            return []
        #endif
    }

    /// The live processes of the session this process began, itself left out. Empty when its ID has been given to
    /// another process: the kernel does that only once the session has no member left.
    var session: [pid_t] {
        if let now = OutsideRunnerProcess(pid: pid), now != self { return [] }
        return Self.table.map(\.process.pid).filter { $0 != pid && $0 != getpid() && getsid($0) == pid }
    }

    /// Ends everything the helper started that is still there, `tart run` and so the VM's power included. The VM's
    /// files stay. Repeats, since a process can start another one while it is being ended.
    func endSession() async {
        for round in 0..<50 {
            let members = session
            if members.isEmpty { return }
            for member in members { kill(member, round < 10 ? SIGTERM : SIGKILL) }
            try? await Task.sleep(for: .milliseconds(200))  // cancelled: only the next round comes sooner
        }
    }
}

/// What the helper writes about itself, for the process that started it and any later one.
struct OutsideRunnerState: Codable, Equatable, Sendable {
    let helper: OutsideRunnerProcess
    /// When Atlassian's runner was started; nil before.
    var runnerSince: Date?
    /// The runner ended by itself. The helper lives on for as long as it takes to remove the VM.
    var ended: Bool?

    static func read(_ layout: OutsideRunnerLayout) -> OutsideRunnerState? {
        // Missing or half-made state means the same: no helper is known.
        (try? Data(contentsOf: layout.state)).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    func write(_ layout: OutsideRunnerLayout) throws {
        try Paths.writePrivateFile(JSONEncoder().encode(self), to: layout.state)
    }
}

/// Ends what is left in the runner's sandbox, a process that left the helper's session included: no process leaves its
/// sandbox. `SandboxReaper` explains the method and the order of its two questions.
struct OutsideRunnerReaper: Sendable {
    let layout: OutsideRunnerLayout

    /// `sandbox_check` answers "denied" for a path that does not exist.
    func prepare() throws {
        try Paths.writePrivateFile(Data(), to: layout.outsideMarker)
        try Paths.writePrivateFile(Data(), to: layout.insideMarker)
    }

    func reap() async {
        #if canImport(Darwin)
            let manager = FileManager.default
            guard manager.fileExists(atPath: layout.insideMarker.path),
                manager.fileExists(atPath: layout.outsideMarker.path)
            else { return }
            var emptyPasses = 0
            var found: Set<pid_t> = []
            for _ in 0..<500 where emptyPasses < 10 {
                emptyPasses += 1
                for pid in OutsideRunnerProcess.table.map(\.process.pid)
                where pid != getpid() && !found.contains(pid) && isOurs(pid) {
                    kill(pid, SIGSTOP)
                    // Asked again once it stands still: one caught while it entered a sandbox answers differently.
                    guard isOurs(pid) else {
                        kill(pid, SIGCONT)
                        continue
                    }
                    found.insert(pid)
                    emptyPasses = 0
                }
                try? await Task.sleep(for: .milliseconds(5))  // cancelled: only the next pass comes sooner
            }
            for pid in found { kill(pid, SIGKILL) }
        #endif
    }

    #if canImport(Darwin)
        private func isOurs(_ pid: pid_t) -> Bool {
            kinhin_sandbox_may_read(pid, layout.outsideMarker.path) == 0
                && kinhin_sandbox_may_read(pid, layout.insideMarker.path) == 1
        }
    #endif
}
