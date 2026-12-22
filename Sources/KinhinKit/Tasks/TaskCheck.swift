import Foundation

/// Checks a task by running it once on its own runner: the probe looks for each tool the task needs, then the task's
/// script runs unchanged. It goes through `TaskRunner` and the task's real executor, so a pass proves the image (or the
/// Mac, for `isolation: none`) has what the task needs — the one thing a config cannot promise.
///
/// The probe prints one line per tool, then a start and an exit line around the run. A script that exits early leaves
/// no exit line; the run's own record still says how it ended.
public struct TaskCheck: Sendable {
    /// The longest a check runs, unless the task's own timeout is shorter.
    public static let defaultTimeout: TimeInterval = 10 * 60

    let runner: TaskRunner
    let store: TaskStore
    let now: @Sendable () -> Date

    public init(runner: TaskRunner, store: TaskStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.runner = runner
        self.store = store
        self.now = now
    }

    /// The check the app and the CLI use: one attempt on this Mac's executors, recorded in the task store.
    public static func live(store: TaskStore = TaskStore()) -> TaskCheck {
        TaskCheck(runner: TaskRunner(executor: DefaultTaskExecutor(), store: store), store: store)
    }

    /// Runs the probe and the task once, and reads the result from the log the run wrote.
    public func run(_ task: TaskDefinition, timeout: TimeInterval = TaskCheck.defaultTimeout) async -> TaskCheckReport {
        let commands = TaskAnalyzer.commands(in: task.run)
        let checked = Self.checked(task, timeout: timeout)
        let record = await runner.run(checked, trigger: .check)
        let log = await store.log(runID: record.id) ?? ""
        return TaskCheckReport(
            task: task.name, runID: record.id, checkedAt: now(), tools: Self.tools(from: log, commands: commands),
            runStatus: record.status, runExitCode: record.exitCode, logTail: ""
        ).tailed(log)
    }

    // MARK: - The task a check runs

    /// The task as a check runs it: one attempt, no retries, no artifacts, no alert, and the probe in front of the
    /// task's own `run`.
    public static func checked(_ task: TaskDefinition, timeout: TimeInterval) -> TaskDefinition {
        var checked = task
        checked.run = script(for: task)
        checked.retries = 0
        checked.artifacts = []
        checked.concurrency = .allow
        checked.notify = false
        checked.timeout = min(task.timeout, timeout)
        return checked
    }

    /// The program the runner's shell reads: a probe per command the run names, then the task's own script, then the
    /// run's exit code. The commands are every command in `run`, not only the catalog's tools, so a run that fails on
    /// a missing `jq` or `docker` says so. A shell builtin (`set`, `echo`) is what `command -v` answers with its own
    /// name: it is there, but it has no `--version`, so its row carries none. Tools the run installs first are installed
    /// before the probe, which would otherwise call them missing.
    public static func script(for task: TaskDefinition) -> String {
        let (install, rest) = leadingInstall(in: task.run)
        var lines = ["set +e"]
        if let install { lines.append(install) }
        for command in TaskAnalyzer.commands(in: task.run) {
            lines.append("KINHIN_TOOL=$(command -v \(quoted(command)) 2>/dev/null)")
            lines.append("if [ -z \"$KINHIN_TOOL\" ]; then")
            lines.append("  printf 'KINHIN_CHECK tool=%s state=missing\\n' \(quoted(command))")
            lines.append("elif [ \"$KINHIN_TOOL\" = \(quoted(command)) ]; then")
            lines.append("  printf 'KINHIN_CHECK tool=%s state=found\\n' \(quoted(command))")
            lines.append("else")
            lines.append(
                "  printf 'KINHIN_CHECK tool=%s state=found version=%s\\n' \(quoted(command)) "
                    + "\"$(\(quoted(command)) --version 2>&1 | head -n 1)\"")
            lines.append("fi")
        }
        lines.append("printf 'KINHIN_CHECK run=started\\n'")
        lines.append(rest)
        lines.append("KINHIN_CHECK_RUN_EXIT=$?")
        lines.append("printf 'KINHIN_CHECK run=exit code=%s\\n' \"$KINHIN_CHECK_RUN_EXIT\"")
        lines.append("exit $KINHIN_CHECK_RUN_EXIT")
        return lines.joined(separator: "\n") + "\n"
    }

    /// The `kinhin-toolchain install` lines a run starts with (the analyzer writes one), and the rest of the run.
    static func leadingInstall(in run: String) -> (install: String?, rest: String) {
        let lines = run.components(separatedBy: "\n")
        let count = lines.prefix { $0.hasPrefix("kinhin-toolchain install ") && !$0.hasSuffix("\\") }.count
        guard count > 0 else { return (nil, run) }
        return (lines[..<count].joined(separator: "\n"), lines[count...].joined(separator: "\n"))
    }

    // MARK: - Reading the log

    /// The probe's rows, in the order of `commands`. A command the log never mentions is `unknown`.
    public static func tools(from log: String, commands: [String]) -> [TaskCheckReport.Tool] {
        var found: [String: TaskCheckReport.Tool] = [:]
        for line in log.split(separator: "\n") {
            guard let tool = tool(from: line) else { continue }
            found[tool.command] = tool
        }
        return commands.map { command in
            found[command] ?? TaskCheckReport.Tool(command: command, state: .unknown)
        }
    }

    /// One `KINHIN_CHECK tool=… state=… version=…` line, when that is what it is.
    static func tool(from line: Substring) -> TaskCheckReport.Tool? {
        guard line.hasPrefix("KINHIN_CHECK tool=") else { return nil }
        let body = line.dropFirst("KINHIN_CHECK ".count)
        let words = body.split(separator: " ", omittingEmptySubsequences: true)
        guard let first = words.first, first.hasPrefix("tool=") else { return nil }
        let command = String(first.dropFirst("tool=".count))
        guard let stateWord = words.first(where: { $0.hasPrefix("state=") }) else { return nil }
        let state = TaskCheckReport.ToolState(rawValue: String(stateWord.dropFirst("state=".count))) ?? .unknown
        // A version may hold spaces: everything after the marker, to the end of the line.
        var version: String?
        if let marker = body.range(of: "version=") {
            let text = String(body[marker.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            version = text.isEmpty ? nil : text
        }
        return TaskCheckReport.Tool(command: command, state: state, version: version)
    }

    // MARK: - Helpers

    static func quoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
