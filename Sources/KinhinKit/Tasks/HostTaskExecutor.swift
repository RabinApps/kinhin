import Foundation

/// Runs a task on this Mac, in a scratch working directory, through `ShellRunning`.
///
/// The command and every environment value reach `/bin/sh` on stdin, not in argv, and secrets are files beside the
/// working directory (`TaskSecretFiles`), never variables. The process starts from a clean environment (`env -i` plus `PATH`, `HOME`, `LANG` and the task's own variables), so
/// the daemon's environment (tokens a dev run passes in) does not leak into a task. This is the executor for
/// `isolation: none`; it provides no isolation.
public struct HostTaskExecutor: TaskExecutor {
    let shell: any ShellRunning
    let workRoot: URL

    public static var defaultWorkRoot: URL {
        Paths.stateDirectory.appendingPathComponent("tasks", isDirectory: true).appendingPathComponent(
            "work", isDirectory: true)
    }

    /// Most files copied out per run, and the most bytes: artifacts are bounded like logs and history.
    static let maxArtifactFiles = 1_000
    static let maxArtifactBytes = 256 * 1_024 * 1_024

    public init(shell: any ShellRunning = Shell.processGroup, workRoot: URL = HostTaskExecutor.defaultWorkRoot) {
        self.shell = shell
        self.workRoot = workRoot
    }

    public func start(_ request: TaskExecutionRequest) async throws -> any TaskExecution {
        let scratch = workRoot.appendingPathComponent(request.runID, isDirectory: true)
        let workDirectory = scratch.appendingPathComponent("work", isDirectory: true)
        let secrets = scratch.appendingPathComponent(TaskSecretFiles.directoryName, isDirectory: true)
        var request = request
        let owner: FileLock
        do {
            try Paths.createPrivateDirectory(workDirectory)
            owner = try TaskSecretFiles.own(scratch)
            if !request.secrets.isEmpty {
                try TaskSecretFiles.write(request.secrets, to: secrets)
                request.environment[TaskSecretFiles.variable] = secrets.path
            }
        } catch {
            TaskSecretFiles.remove(secrets)
            throw error
        }
        let output = TaskOutputQueue()
        let script = Self.script(for: request)
        let shell = self.shell
        let process = Task<Int32, Error> {
            defer { output.finish() }
            // No timeout of its own: the runner enforces the task's timeout and cancels.
            let result = try await Shell.$retainedOutputBytes.withValue(TaskOutputQueue.retainedBytes) {
                try await shell.run(
                    Self.argv(), input: Data(script.utf8), cwd: workDirectory, timeout: TimeInterval(Int32.max),
                    onStdout: { output.append($0) })
            }
            return result.exitCode
        }
        return HostTaskExecution(
            output: output.stream, process: process, workDirectory: workDirectory, scratch: scratch, owner: owner)
    }

    /// `/usr/bin/env -i PATH=… HOME=… LANG=… /bin/sh -s`: nothing secret, nothing the task's author wrote.
    static func argv() -> [String] {
        [
            "/usr/bin/env", "-i", "PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME=\(NSHomeDirectory())", "LANG=en_US.UTF-8", "/bin/sh", "-s",
        ]
    }

    /// The program the shell reads on stdin: stderr into stdout, the variables, then the task's `run`.
    static func script(for request: TaskExecutionRequest) -> String {
        var lines = ["exec 2>&1"]
        for (name, value) in request.environment.sorted(by: { $0.key < $1.key }) {
            lines.append("export \(name)=\(singleQuoted(value))")
        }
        lines.append("export KINHIN_TASK=\(singleQuoted(request.task.name))")
        lines.append("export KINHIN_TASK_RUN_ID=\(singleQuoted(request.runID))")
        lines.append("export KINHIN_TASK_ATTEMPT=\(request.attempt)")
        lines.append(request.task.run)
        return lines.joined(separator: "\n") + "\n"
    }

    static func singleQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// One attempt running as a process of this Mac, sandboxed or not.
struct HostTaskExecution: TaskExecution {
    let output: AsyncStream<String>
    let process: Task<Int32, Error>
    let workDirectory: URL
    /// Removed by `destroy()`: the run's directory, holding the working directory and the secrets.
    let scratch: URL
    /// Held while the execution exists: tells a sweep the run's files are in use.
    var owner: FileLock?

    func wait() async throws -> Int32 {
        try await process.value
    }

    func cancel() async {
        process.cancel()
    }

    func collectArtifacts(matching patterns: [String], into destination: URL) async throws -> [String] {
        try Self.copyArtifacts(from: workDirectory, matching: patterns, into: destination)
    }

    /// Synchronous: `FileManager.DirectoryEnumerator` cannot be iterated from an async context.
    private static func copyArtifacts(from workDirectory: URL, matching patterns: [String], into destination: URL)
        throws
        -> [String]
    {
        let fileManager = FileManager.default
        guard !patterns.isEmpty,
            let walker = fileManager.enumerator(
                at: workDirectory, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])
        else { return [] }
        let base = workDirectory.resolvingSymlinksInPath().path + "/"
        var copied: [String] = []
        var bytes = 0
        for case let url as URL in walker {
            let resolved = url.resolvingSymlinksInPath()
            // A symlink the task made to somewhere else would copy files from outside the working directory.
            // Unreadable metadata: skip the entry, it is not a file we can copy.
            let isFile = (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
            guard resolved.path.hasPrefix(base), isFile else { continue }
            let relative = String(resolved.path.dropFirst(base.count))
            guard patterns.contains(where: { fnmatch($0, relative, 0) == 0 }) else { continue }
            // An unknown size counts as empty.
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard copied.count < HostTaskExecutor.maxArtifactFiles, bytes + size <= HostTaskExecutor.maxArtifactBytes
            else {
                Log.warn("tasks", "artifact limit reached; \(relative) and later files were not collected")
                break
            }
            let target = destination.appendingPathComponent(relative)
            try Paths.createPrivateDirectory(target.deletingLastPathComponent())
            try fileManager.copyItem(at: resolved, to: target)
            copied.append(relative)
            bytes += size
        }
        return copied.sorted()
    }

    func destroy() async {
        process.cancel()
        let directory = scratch
        // First and on its own: whatever else cannot be removed, the secrets go.
        TaskSecretFiles.remove(directory.appendingPathComponent(TaskSecretFiles.directoryName, isDirectory: true))
        bestEffort("tasks", "removing \(directory.lastPathComponent)") {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
    }
}
