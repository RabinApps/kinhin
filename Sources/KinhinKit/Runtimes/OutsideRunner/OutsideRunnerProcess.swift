import Foundation

#if canImport(Darwin)
    import CKinhinSandbox
    import Darwin
#endif

/// One process for as long as it lives: its ID alone can belong to another one later.
struct OutsideRunnerProcess: Codable, Equatable, Sendable {
    let pid: Int32
    /// When it started. On Linux the clock ticks since the host booted, in `startSeconds`, and `startMicroseconds` is 0:
    /// only ever compared, on the same host.
    let startSeconds: Int
    let startMicroseconds: Int

    /// The running process with this ID; nil when there is none or it has ended and only waits to be collected.
    init?(pid: pid_t) {
        #if canImport(Darwin)
            guard pid > 0, let entry = Self.table.first(where: { $0.process.pid == pid }) else { return nil }
            self = entry.process
        #else
            guard let process = Self.read(String(pid)) else { return nil }
            self = process
        #endif
    }

    init(pid: Int32, startSeconds: Int, startMicroseconds: Int) {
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
            // Unreadable: no process is known.
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? []
            return entries.compactMap { Self.read($0).map(Entry.init) }
        #endif
    }

    #if !canImport(Darwin)
        /// The process `/proc/<name>` describes, if it is a live one of this user's. The owner of that folder is the
        /// process's user.
        private static func read(_ name: String) -> OutsideRunnerProcess? {
            readStat(name).flatMap { process(pid: $0.pid, stat: $0.text) }
        }

        /// The `stat` line of `/proc/<name>`, if it is a process of this user's.
        private static func readStat(_ name: String) -> (pid: pid_t, text: String)? {
            var info = stat()
            guard let pid = pid_t(name), pid > 1, stat("/proc/\(name)", &info) == 0, info.st_uid == getuid(),
                // Ended meanwhile: nothing left to read.
                let text = try? String(contentsOfFile: "/proc/\(name)/stat", encoding: .utf8)
            else { return nil }
            return (pid, text)
        }
    #endif

    /// The live children of `parent` now, on Linux; empty when it has ended, and on macOS. bubblewrap's own child is
    /// the first process of its PID namespace, which `OutsideRunnerReaper` ends.
    static func children(of parent: OutsideRunnerProcess) -> [OutsideRunnerProcess] {
        #if canImport(Darwin)
            return []
        #else
            // Unreadable: no process is known.
            let names = (try? FileManager.default.contentsOfDirectory(atPath: "/proc")) ?? []
            var stats: [pid_t: String] = [:]
            for name in names {
                if let entry = readStat(name) { stats[entry.pid] = entry.text }
            }
            // Read after the scan: while it lives, its ID was its own throughout.
            guard parent.isAlive else { return [] }
            return children(of: parent, stats: stats)
        #endif
    }

    /// Among `stats`, `/proc/<pid>/stat` lines by ID, the live ones whose parent is `parent`'s ID, started no earlier
    /// than it. The caller makes sure that the ID was `parent`'s while they were read.
    static func children(of parent: OutsideRunnerProcess, stats: [pid_t: String]) -> [OutsideRunnerProcess] {
        stats.compactMap { pid, text -> OutsideRunnerProcess? in
            guard parentID(stat: text) == parent.pid, let child = process(pid: pid, stat: text),
                (child.startSeconds, child.startMicroseconds) >= (parent.startSeconds, parent.startMicroseconds)
            else { return nil }
            return child
        }.sorted { $0.pid < $1.pid }
    }

    /// The parent's ID in a `/proc/<pid>/stat` line: the second field after the last `)`.
    static func parentID(stat text: String) -> pid_t? {
        guard let close = text.lastIndex(of: ")") else { return nil }
        let fields = text[text.index(after: close)...].split(separator: " ", omittingEmptySubsequences: true)
        return fields.count >= 2 ? pid_t(fields[1]) : nil
    }

    /// From `/proc/<pid>/stat`: nil for one that has ended (`Z`, `X`) or a line that does not read so. The name in
    /// parentheses is the process's own to choose, spaces and parentheses included, so the fields are counted from the
    /// last `)`: the state is the first after it, the start time (field 22) the 20th.
    static func process(pid: pid_t, stat text: String) -> OutsideRunnerProcess? {
        guard let close = text.lastIndex(of: ")") else { return nil }
        let fields = text[text.index(after: close)...].split(separator: " ", omittingEmptySubsequences: true)
        guard fields.count >= 20, let state = fields[0].first, !"ZXx".contains(state),
            let start = Int(fields[19].trimmingCharacters(in: .whitespacesAndNewlines)), start >= 0
        else { return nil }
        return OutsideRunnerProcess(pid: pid, startSeconds: start, startMicroseconds: 0)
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
/// sandbox.
///
/// On macOS the sandbox identifies its processes; `SandboxReaper` explains the method and the order of its two
/// questions. On Linux the sandbox is a process namespace of its own, whose first process the helper records in
/// `layout.sandboxProcess`: when that one ends, the kernel ends every other process in it.
struct OutsideRunnerReaper: Sendable {
    let layout: OutsideRunnerLayout

    /// On macOS the markers: `sandbox_check` answers "denied" for a path that does not exist. On Linux it ends the
    /// sandbox an earlier start recorded, if it is still there, and forgets it.
    func prepare() throws {
        #if canImport(Darwin)
            try Paths.writePrivateFile(Data(), to: layout.outsideMarker)
            try Paths.writePrivateFile(Data(), to: layout.insideMarker)
        #else
            if let sandbox = recorded, sandbox.isAlive { kill(sandbox.pid, SIGKILL) }
            try RunDirectory.remove(layout.sandboxProcess)
        #endif
    }

    /// Notes bubblewrap's child, the first process of the runner's sandbox, once it is there: bubblewrap makes it soon
    /// after it starts. Throws when it has none within `wait`, or has ended.
    @discardableResult
    func recordChild(ofBubblewrap bubblewrap: OutsideRunnerProcess, wait: Duration = .seconds(10)) async throws
        -> OutsideRunnerProcess
    {
        let deadline = ContinuousClock.now + wait
        while bubblewrap.isAlive, ContinuousClock.now < deadline {
            if let first = OutsideRunnerProcess.children(of: bubblewrap).first {
                try record(first)
                return first
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw TartError.outsideRunnerUnavailable(
            vm: layout.root.lastPathComponent, reason: "the runner's sandbox did not start its first process")
    }

    /// Notes the first process of the runner's sandbox, for `reap`.
    func record(_ sandbox: OutsideRunnerProcess) throws {
        try Paths.writePrivateFile(JSONEncoder().encode(sandbox), to: layout.sandboxProcess)
    }

    /// The sandbox `record` noted; nil when there is none.
    var recorded: OutsideRunnerProcess? {
        // Missing or half-written: no sandbox was started, or its helper died before it was.
        (try? Data(contentsOf: layout.sandboxProcess)).flatMap {
            try? JSONDecoder().decode(OutsideRunnerProcess.self, from: $0)  // as above
        }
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
        #else
            guard let sandbox = recorded else { return }
            // The start time tells it from a later process that was given its ID.
            if sandbox.isAlive { kill(sandbox.pid, SIGKILL) }
            for _ in 0..<500 where sandbox.isAlive {
                try? await Task.sleep(for: .milliseconds(10))  // cancelled: only the next look comes sooner
            }
            if sandbox.isAlive {
                Log.warn(layout.root.lastPathComponent, "the runner's sandbox did not end; it is still recorded")
                return
            }
            bestEffort(layout.root.lastPathComponent, "forgetting the runner's ended sandbox") {
                try RunDirectory.remove(layout.sandboxProcess)
            }
        #endif
    }

    #if canImport(Darwin)
        private func isOurs(_ pid: pid_t) -> Bool {
            kinhin_sandbox_may_read(pid, layout.outsideMarker.path) == 0
                && kinhin_sandbox_may_read(pid, layout.insideMarker.path) == 1
        }
    #endif
}
