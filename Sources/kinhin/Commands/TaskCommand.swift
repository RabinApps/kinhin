import Foundation
import KinhinKit

/// `kinhin task add|analyze|check|list|run|logs|enable|disable|history|set-secret|secrets`: scheduled and ad-hoc tasks. The
/// daemon's scheduler runs them; these commands edit the config, read the history and logs the scheduler keeps, and ask
/// it for a run. `check` (and `run` with no daemon) executes in this process.
enum TaskCommand {
    static let usage =
        "usage: kinhin task add|analyze|check|list|run|logs|enable|disable|history|set-secret|secrets (see kinhin task --help)"

    static func run(_ rest: [String], subcommand: String?) async throws {
        switch subcommand {
        case "add": try add(rest)
        case "analyze": try await analyze(rest)
        case "check": try await check(rest)
        case "list": try await list(rest)
        case "run": try await runTask(rest)
        case "logs": try await logs(rest)
        case "history": try await history(rest)
        case "enable": try await setEnabled(rest, enabled: true)
        case "disable": try await setEnabled(rest, enabled: false)
        case "set-secret": try setSecret(rest)
        case "secrets": try secrets(rest)
        default: fail(usage, exit: .usage)
        }
    }

    // MARK: - Arguments

    /// The flags of `kinhin task` that take a value, so their values are not mistaken for operands.
    static let valueFlags: Set<String> = [
        "--run", "--cron", "--timezone", "--every", "--runtime", "--image", "--profile", "--isolation", "--timeout",
        "--retries",
        "--concurrency", "--missed", "--env", "--secret", "--env-secret", "--network", "--artifact", "--limit",
        "--tail", "--from-file",
    ]

    static func operands(_ rest: [String]) -> [String] {
        var result: [String] = []
        var index = 0
        while index < rest.count {
            let token = rest[index]
            if valueFlags.contains(token) {
                index += 2
            } else {
                if !token.hasPrefix("-") { result.append(token) }
                index += 1
            }
        }
        return result
    }

    /// Every value of a repeatable flag (`--env A=1 --env B=2`).
    static func values(of name: String, in rest: [String]) -> [String] {
        rest.indices.compactMap { rest[$0] == name && $0 + 1 < rest.count ? rest[$0 + 1] : nil }
    }

    static func taskName(_ rest: [String]) -> String {
        guard let name = operands(rest).first else { fail(usage, exit: .usage) }
        return name
    }

    static func pairs(_ raw: [String], flag: String) -> [String: String] {
        var result: [String: String] = [:]
        for item in raw {
            guard let split = item.firstIndex(of: "="), split != item.startIndex else {
                fail("\(flag) takes NAME=VALUE, got '\(item)'", exit: .usage)
            }
            result[String(item[..<split])] = String(item[item.index(after: split)...])
        }
        return result
    }

    // MARK: - add

    static func add(_ rest: [String], configURL: URL = Paths.config, host: HostFacts = .current()) throws {
        let name = taskName(rest)
        guard let command = flag("--run", in: rest) else { fail("task add needs --run COMMAND", exit: .usage) }
        var draft = TaskDraft()
        draft.name = name
        draft.run = command
        draft.cron = flag("--cron", in: rest)
        draft.timezone = flag("--timezone", in: rest)
        draft.every = flag("--every", in: rest)
        draft.runtime = flag("--runtime", in: rest)
        draft.image = flag("--image", in: rest)
        draft.profile = flag("--profile", in: rest)
        draft.isolation = flag("--isolation", in: rest)
        draft.timeout = flag("--timeout", in: rest)
        draft.concurrency = flag("--concurrency", in: rest)
        draft.missed = flag("--missed", in: rest)
        if let raw = flag("--retries", in: rest) {
            guard let retries = Int(raw) else { fail("--retries takes a number, got '\(raw)'", exit: .usage) }
            draft.retries = retries
        }
        draft.env = pairs(values(of: "--env", in: rest), flag: "--env")
        draft.network = values(of: "--network", in: rest)
        draft.artifacts = values(of: "--artifact", in: rest)
        if hasFlag("--inspect-tls", in: rest) { draft.inspectTLS = true }
        if hasFlag("--no-notify", in: rest) { draft.notify = false }
        do {
            draft.secrets = try secretEntries(
                file: pairs(values(of: "--secret", in: rest), flag: "--secret"),
                env: pairs(values(of: "--env-secret", in: rest), flag: "--env-secret"))
            let task = try draft.definition()
            try TasksConfigEditor.add(task, to: configURL, host: host)
            if hasFlag("--json", in: rest) {
                try emitJSON(task)
            } else {
                print(
                    "added task '\(task.name)'"
                        + (task.schedule.map { " (\($0.summary))" } ?? " (run it with `kinhin task run \(task.name)`)"))
                if task.sandboxAccount == .separate {
                    print(
                        "it runs as a sandbox user, which `\(SandboxUserStatus.installCommand)` installs once "
                            + "(`--isolation shared` runs it in the sandbox as you)")
                }
                if !task.secrets.isEmpty {
                    print("store each secret with `kinhin task set-secret ITEM` before the first run")
                }
            }
        } catch {
            fail(error)
        }
    }

    /// The `secrets:` map from `--secret` (file only) and `--env-secret` (also an environment variable). A name given
    /// to both is refused; the strict isolation rule is checked by `TaskDraft.definition()`.
    static func secretEntries(file: [String: String], env: [String: String]) throws -> [String: TaskSecret] {
        if let clash = file.keys.sorted().first(where: { env[$0] != nil }) {
            throw CLIError("'\(clash)' is given to both --secret and --env-secret; use one", exit: .usage)
        }
        var entries = file.mapValues { TaskSecret(keychain: $0) }
        for (name, item) in env { entries[name] = TaskSecret(keychain: item, env: true) }
        return entries
    }

    // MARK: - list, history, logs

    static func list(_ rest: [String]) async throws {
        let tasks = loadConfigOrExit().tasks
        let rows = await TaskOverview.load(tasks, store: TaskStore())
        if hasFlag("--json", in: rest) {
            try emitJSON(rows, dates: .iso8601)
            return
        }
        guard !rows.isEmpty else {
            print("no tasks (add one with `kinhin task add NAME --run COMMAND --cron \"0 3 * * *\"`)")
            return
        }
        print(
            table(
                ["TASK", "SCHEDULE", "ISOLATION", "RUNS IN", "NEXT", "LAST"],
                rows.map { row in
                    [
                        row.enabled ? row.name : "\(row.name) (disabled)", row.schedule ?? "ad hoc",
                        row.isolation.rawValue, row.runsIn,
                        row.nextRun.map(shortDate) ?? "-",
                        row.lastStatus.map { "\($0.rawValue) \(row.lastRunAt.map(shortDate) ?? "")" } ?? "-",
                    ]
                }))
    }

    static func history(_ rest: [String]) async throws {
        let store = TaskStore()
        let limit = flag("--limit", in: rest).flatMap(Int.init) ?? 20
        let names = operands(rest).first.map { [$0] } ?? loadConfigOrExit().tasks.map(\.name)
        if let only = operands(rest).first { try requireKnown(only) }
        // With no daemon to do it, a killed run would read as running forever.
        do {
            try await store.interruptAbandonedRuns()
        } catch {
            printError("could not mark interrupted runs: \(error.localizedDescription)")
        }
        var runs: [TaskRunRecord] = []
        for name in names { runs += await store.history(of: name, limit: limit) }
        runs = Array(runs.sorted { $0.startedAt > $1.startedAt }.prefix(limit))
        if hasFlag("--json", in: rest) {
            try emitJSON(runs, dates: .iso8601)
            return
        }
        guard !runs.isEmpty else {
            print("no runs yet")
            return
        }
        print(
            table(
                ["RUN", "TASK", "STATUS", "STARTED", "TOOK", "NOTE"],
                runs.map { run in
                    [
                        run.id, run.task, run.status.rawValue, shortDate(run.startedAt),
                        run.duration.map { TaskDuration.format(max(1, $0.rounded())) } ?? "-", run.message ?? "",
                    ]
                }))
    }

    static func logs(_ rest: [String]) async throws {
        let name = taskName(rest)
        try requireKnown(name)
        let store = TaskStore()
        guard let run = await store.run(task: name, id: flag("--run", in: rest)) else {
            fail("task '\(name)' has no runs yet", exit: .general)
        }
        let text = await store.log(runID: run.id) ?? ""
        if hasFlag("--json", in: rest) {
            struct Document: Encodable {
                var run: TaskRunRecord
                var log: String
            }
            try emitJSON(Document(run: run, log: text), dates: .iso8601)
            return
        }
        var shown = text
        if let tail = flag("--tail", in: rest).flatMap(Int.init), tail > 0 {
            shown = text.split(separator: "\n", omittingEmptySubsequences: false).suffix(tail).joined(separator: "\n")
        }
        printError("run \(run.id) of \(name): \(run.status.rawValue), started \(shortDate(run.startedAt))")
        printRaw(TaskTerminalOutput.display(shown), terminator: shown.hasSuffix("\n") || shown.isEmpty ? "" : "\n")
    }

    // MARK: - enable, disable

    static func setEnabled(_ rest: [String], enabled: Bool) async throws {
        let name = taskName(rest)
        try requireKnown(name)
        do {
            try await TaskStore().setEnabled(name, enabled)
        } catch {
            fail(error)
        }
        if hasFlag("--json", in: rest) {
            struct Document: Encodable {
                var task: String
                var enabled: Bool
            }
            try emitJSON(Document(task: name, enabled: enabled))
        } else {
            print(
                "task '\(name)' \(enabled ? "enabled" : "disabled")"
                    + (enabled ? "" : " (it keeps its history; `task run` still works)"))
        }
    }

    // MARK: - run

    static func runTask(_ rest: [String]) async throws {
        let name = taskName(rest)
        let tasks = loadConfigOrExit().tasks
        guard let task = tasks.first(where: { $0.name == name }) else { fail(TaskError.unknownTask(name)) }
        let json = hasFlag("--json", in: rest)
        let store = TaskStore()
        if RPCClient.isDaemonAlive() {
            // The daemon owns scheduling and its concurrency policy: leave it the request.
            do {
                let request = try await store.enqueueTrigger(task: name)
                if json {
                    try emitJSON(["queued": request.id, "task": name])
                } else {
                    print("queued a run of '\(name)'; follow it with `kinhin task logs \(name)`")
                }
            } catch {
                fail(error)
            }
            return
        }
        let runner = TaskRunner(executor: DefaultTaskExecutor(), store: store)
        let output = TaskTerminalOutput()
        let stream: (@Sendable (String) -> Void)? = json ? nil : { @Sendable (text: String) in output.append(text) }
        let record = await runner.run(task, trigger: .manual, onOutput: stream)
        output.finish()
        if json {
            try emitJSON(record, dates: .iso8601)
        } else {
            let note = record.message.map { " — \(TaskTerminalOutput.display($0))" } ?? ""
            print("run \(record.id): \(record.status.rawValue)" + note)
        }
        if record.status != .succeeded { exit(CLIExit.general.rawValue) }
    }

    // MARK: - set-secret

    /// Stores the value for a `secrets:` Keychain item from a hidden prompt, `--token-stdin`, or `--from-file`.
    static func setSecret(
        _ rest: [String], read: () -> String? = { readSecretLine() },
        save: (String, String) throws -> Void = { try KeychainTaskSecrets.save($0, item: $1) }
    ) throws {
        guard let item = operands(rest).first else { fail(usage, exit: .usage) }
        let value: String
        if let path = flag("--from-file", in: rest) {
            do {
                value = try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(
                    in: .whitespacesAndNewlines)
            } catch { fail(error) }
        } else {
            if !hasFlag("--token-stdin", in: rest) { print("Value for '\(item)' (input hidden), then press Enter:") }
            guard let entered = read()?.trimmingCharacters(in: .whitespacesAndNewlines), !entered.isEmpty else {
                fail("no value entered", exit: .general)
            }
            value = entered
        }
        offerTokenEncryption()
        do {
            try save(value, item)
        } catch {
            fail(error)
        }
        print("secret '\(item)' stored in \(KeychainTokenStore.savedPlace); reference it from a task's secrets:")
    }

    // MARK: - secrets

    /// Manage stored secret values. Only names and status are printed; values are never shown.
    static func secrets(_ rest: [String]) throws {
        guard let action = operands(rest).first else {
            fail("usage: kinhin task secrets list|delete ITEM|check ITEM|rotate ITEM", exit: .usage)
        }
        switch action {
        case "list": listSecrets(rest)
        case "delete": deleteSecret(rest)
        case "check": checkSecret(rest)
        case "rotate": rotateSecret(rest)
        default: fail("unknown secrets action '\(action)'", exit: .usage)
        }
    }

    static func listSecrets(_ rest: [String]) {
        let config = loadConfigOrExit()
        let items = Set(config.tasks.flatMap { $0.secrets.values.map(\.keychain) })
        if items.isEmpty { print("no secrets referenced by any task"); return }
        print("item\ttasks")
        for item in items.sorted() {
            let tasks = config.tasks.filter { $0.secrets.values.contains { $0.keychain == item } }.map { $0.name }
                .sorted()
            let joined = tasks.joined(separator: ", ")
            print("\(item)\t\(joined)")
        }
    }

    static func deleteSecret(_ rest: [String]) {
        let item: String
        if let i = operands(rest).dropFirst().first {
            item = i
        } else if let i = operands(rest).first, i != "delete" {
            item = i
        } else {
            fail("usage: kinhin task secrets delete ITEM", exit: .usage)
        }
        do { try KeychainTaskSecrets.delete(item: item) } catch { fail(error) }
        print("secret '\(item)' deleted")
    }

    static func checkSecret(_ rest: [String]) {
        let item: String
        if let i = operands(rest).dropFirst().first {
            item = i
        } else if let i = operands(rest).first, i != "check" {
            item = i
        } else {
            fail("usage: kinhin task secrets check ITEM", exit: .usage)
        }
        do {
            if try KeychainTaskSecrets().secret(item: item) != nil {
                print("secret '\(item)': stored")
            } else {
                print("secret '\(item)': missing")
            }
        } catch { fail(error) }
    }

    static func rotateSecret(_ rest: [String]) {
        let item: String
        if let i = operands(rest).dropFirst().first {
            item = i
        } else if let i = operands(rest).first, i != "rotate" {
            item = i
        } else {
            fail("usage: kinhin task secrets rotate ITEM", exit: .usage)
        }
        print("New value for '\(item)' (input hidden), then press Enter:")
        guard let entered = readSecretLine()?.trimmingCharacters(in: .whitespacesAndNewlines), !entered.isEmpty else {
            fail("no value entered", exit: .general)
        }
        offerTokenEncryption()
        do { try KeychainTaskSecrets.save(entered, item: item) } catch { fail(error) }
        print("secret '\(item)' rotated")
    }

    // MARK: - Helpers

    static func requireKnown(_ name: String) throws {
        guard loadConfigOrExit().tasks.contains(where: { $0.name == name }) else { fail(TaskError.unknownTask(name)) }
    }

    static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// Left-aligned columns separated by two spaces; the last column is not padded.
    static func table(_ header: [String], _ rows: [[String]]) -> String {
        let all = [header] + rows
        let widths = header.indices.map { column in all.map { $0[column].count }.max() ?? 0 }
        return all.map { row in
            row.indices.map { column in
                column == row.count - 1
                    ? row[column] : row[column].padding(toLength: widths[column], withPad: " ", startingAt: 0)
            }.joined(separator: "  ")
        }.joined(separator: "\n")
    }
}
