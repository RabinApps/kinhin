import Foundation

/// Adds a task to the `tasks:` list of the config file (`kinhin task add`) by targeted text surgery, like the other
/// config editors: every other key and comment survives, and nothing is written unless the whole updated file still
/// passes `ConfigLoader.parse`.
public enum TasksConfigEditor {
    /// Appends `task`. Throws `TaskError.duplicateTask` when the name is taken, and `ConfigEditError.validation` when the
    /// result would not load (a bad cron expression, `isolation: none` with an `image:`…).
    @discardableResult
    public static func add(_ task: TaskDefinition, to url: URL = Paths.config, host: HostFacts = .current()) throws
        -> String
    {
        try ConfigFileEdit.apply(to: url, host: host) { yaml in try inserted(task, into: yaml, host: host) }
    }

    /// Throws the same errors as `add` without writing the file: a duplicate name or a config that would not load.
    public static func validate(_ task: TaskDefinition, to url: URL = Paths.config, host: HostFacts = .current()) throws
    {
        let yaml = try ConfigFileEdit.read(url)
        let updated = try YAMLText.editing(yaml) { try inserted(task, into: $0, host: host) }
        try ConfigFileEdit.validate(updated, host: host)
    }

    private static func inserted(_ task: TaskDefinition, into yaml: String, host: HostFacts) throws -> String {
        if try ConfigLoader.parse(yaml, host: host).tasks.contains(where: { $0.name == task.name }) {
            throw TaskError.duplicateTask(task.name)
        }
        return try inserting(task, into: yaml)
    }

    static func inserting(_ task: TaskDefinition, into yaml: String) throws -> String {
        var lines = yaml.components(separatedBy: "\n")
        guard let header = lines.firstIndex(where: { YAMLText.isSectionHeader($0, "tasks") || isEmptyList($0) }) else {
            YAMLText.trimTrailingBlankLines(&lines)
            lines += [lines.isEmpty ? "" : "", "tasks:"] + render(task, indent: 2)
            if lines.first == "" { lines.removeFirst() }
            return lines.joined(separator: "\n") + "\n"
        }
        if isEmptyList(lines[header]) {
            // `tasks: []` becomes a block list.
            lines[header] = "tasks:"
        }
        var end = lines.count
        for index in (header + 1)..<lines.count where YAMLText.isTopLevelKey(lines[index]) {
            end = index
            break
        }
        // Insert after the last line that holds content, so a comment block before the next section stays put.
        var at = end
        while at > header + 1, lines[at - 1].trimmingCharacters(in: .whitespaces).isEmpty { at -= 1 }
        let existingIndent =
            lines[(header + 1)..<end].first { $0.trimmingCharacters(in: .whitespaces).hasPrefix("- ") }
            .map { YAMLText.indent(of: $0) } ?? 2
        lines.insert(contentsOf: render(task, indent: existingIndent), at: at)
        return lines.joined(separator: "\n")
    }

    private static func isEmptyList(_ line: String) -> Bool {
        YAMLText.isTopLevelKey(line) && line.replacingOccurrences(of: " ", with: "").hasPrefix("tasks:[]")
    }

    /// The YAML of one list entry; only settings that differ from the defaults are written.
    static func render(_ task: TaskDefinition, indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        let key = pad + "  "
        var lines = ["\(pad)- name: \(task.name)", "\(key)run: \(YAMLText.quoted(task.run))"]
        switch task.schedule {
        case .cron(let expression, let zone):
            lines += ["\(key)schedule:", "\(key)  cron: \(YAMLText.quoted(expression.source))"]
            lines.append("\(key)  timezone: \(zone.identifier)")
        case .every(let interval):
            lines += ["\(key)schedule:", "\(key)  every: \(TaskDuration.format(interval))"]
        case nil: break
        }
        if let runtime = task.runtime { lines.append("\(key)runtime: \(runtime.rawValue)") }
        if let image = task.image { lines.append("\(key)image: \(YAMLText.quoted(image))") }
        if task.isolation != .strict { lines.append("\(key)isolation: \(task.isolation.rawValue)") }
        if task.profile != .generic { lines.append("\(key)profile: \(task.profile.rawValue)") }
        if task.timeout != TaskDefinition.defaultTimeout {
            lines.append("\(key)timeout: \(TaskDuration.format(task.timeout))")
        }
        if task.retries != 0 { lines.append("\(key)retries: \(task.retries)") }
        if task.concurrency != .forbid { lines.append("\(key)concurrency: \(task.concurrency.rawValue)") }
        if task.missed != .skip { lines.append("\(key)missed: \(task.missed.rawValue)") }
        if !task.env.isEmpty {
            lines.append("\(key)env:")
            for (name, value) in task.env.sorted(by: { $0.key < $1.key }) {
                lines.append("\(key)  \(name): \(YAMLText.quoted(value))")
            }
        }
        if !task.secrets.isEmpty {
            lines.append("\(key)secrets:")
            for (name, secret) in task.secrets.sorted(by: { $0.key < $1.key }) {
                let item = YAMLText.quoted(secret.keychain)
                if secret.env {
                    lines += [
                        "\(key)  \(name):",
                        "\(key)    keychain: \(item)",
                        "\(key)    env: true",
                    ]
                } else {
                    lines.append("\(key)  \(name): \(item)")
                }
            }
        }
        if !task.network.isEmpty {
            lines.append("\(key)network:")
            lines += task.network.map { "\(key)  - \(YAMLText.quoted($0))" }
        }
        if task.inspectTLS { lines.append("\(key)inspect_tls: true") }
        if !task.allowRead.isEmpty {
            lines.append("\(key)allow_read:")
            lines += task.allowRead.map { "\(key)  - \(YAMLText.quoted($0))" }
        }
        if !task.artifacts.isEmpty {
            lines.append("\(key)artifacts:")
            lines += task.artifacts.map { "\(key)  - \(YAMLText.quoted($0))" }
        }
        if !task.notify { lines.append("\(key)notify: false") }
        return lines
    }
}
