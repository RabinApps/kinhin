import Foundation

extension PartialConfig {
    /// A duration written as `6h`, `30m`, `90s`, or as a bare number of seconds.
    struct PartialDuration: Decodable {
        var text: String

        init(text: String) { self.text = text }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            // Not a string is fine: the number branch below reports a real decode error.
            if let string = try? container.decode(String.self) {
                text = string
            } else {
                // Not a string: a bare YAML number is seconds, anything else is the decode error.
                text = String(try container.decode(Int.self))
            }
        }
    }

    /// `tasks:` entries as written in the file, every key optional until validated.
    struct PartialTask: Decodable {
        var name: String?
        var run: String?
        var schedule: PartialTaskSchedule?
        var runtime: String?
        var image: String?
        var isolation: String?
        var profile: String?
        var timeout: PartialDuration?
        var retries: Int?
        var concurrency: String?
        var missed: String?
        var env: [String: String]?
        var secrets: [String: TaskSecret]?
        var network: [String]?
        var artifacts: [String]?
        var allowRead: [String]?
        var inspectTLS: Bool?
        var notify: Bool?

        init() {}

        enum CodingKeys: String, CodingKey, CaseIterable {
            case name, run, schedule, runtime, image, isolation, profile, timeout, retries, concurrency, missed
            case env, secrets, network, artifacts, notify
            case allowRead = "allow_read"
            case inspectTLS = "inspect_tls"
        }
    }

    struct PartialTaskSchedule: Decodable {
        var cron: String?
        var timezone: String?
        var every: PartialDuration?

        init() {}

        enum CodingKeys: String, CodingKey, CaseIterable {
            case cron, timezone, every
        }
    }
}

// MARK: - tasks:

extension ConfigLoader {
    /// `tasks:`: each entry validated; every error names the entry's index and key.
    static func parseTasks(_ partials: [PartialConfig.PartialTask]) throws -> [TaskDefinition] {
        var seen: Set<String> = []
        var tasks: [TaskDefinition] = []
        for (index, partial) in partials.enumerated() {
            let task = try parseTask(partial, key: "tasks[\(index)]")
            guard seen.insert(task.name).inserted else {
                throw ConfigError.invalid("tasks[\(index)].name '\(task.name)' is used twice")
            }
            tasks.append(task)
        }
        return tasks
    }

    static let taskNameLimit = 64

    static func parseTask(_ partial: PartialConfig.PartialTask, key: String) throws -> TaskDefinition {
        let name = try validateTaskName(partial.name ?? "", key: "\(key).name")
        guard let run = partial.run?.trimmingCharacters(in: .whitespacesAndNewlines), !run.isEmpty else {
            throw ConfigError.invalid("\(key).run is required (the command or script to run)")
        }
        var task = TaskDefinition(name: name, run: run)
        if let schedule = partial.schedule { task.schedule = try parseTaskSchedule(schedule, key: "\(key).schedule") }
        task.isolation = try parseEnum(partial.isolation, default: .strict, key: "\(key).isolation")
        task.profile = try parseEnum(partial.profile, default: .generic, key: "\(key).profile")
        task.concurrency = try parseEnum(partial.concurrency, default: .forbid, key: "\(key).concurrency")
        task.missed = try parseEnum(partial.missed, default: .skip, key: "\(key).missed")
        if let raw = partial.runtime {
            task.runtime = try parseEnum(raw, default: TaskRuntimeKind.tart, key: "\(key).runtime")
        }
        if let image = partial.image?.trimmingCharacters(in: .whitespaces) {
            guard !image.isEmpty else { throw ConfigError.invalid("\(key).image must not be empty") }
            task.image = image
        }
        if let timeout = partial.timeout {
            do {
                task.timeout = try TaskDuration.parse(timeout.text)
            } catch {
                throw ConfigError.invalid("\(key).timeout: \(error.localizedDescription)")
            }
            guard task.timeout >= 1, task.timeout <= 7 * 86_400 else {
                throw ConfigError.invalid("\(key).timeout must be between 1s and 7d, got '\(timeout.text)'")
            }
        }
        if let retries = partial.retries {
            guard (0...TaskDefinition.maxRetries).contains(retries) else {
                throw ConfigError.invalid(
                    "\(key).retries must be between 0 and \(TaskDefinition.maxRetries), got \(retries)")
            }
            task.retries = retries
        }
        task.env = try parseTaskEnv(partial.env ?? [:], key: "\(key).env")
        task.secrets = try parseTaskSecrets(partial.secrets ?? [:], key: "\(key).secrets")
        if let clash = Set(task.env.keys).intersection(task.secrets.keys).min() {
            throw ConfigError.invalid("\(key): \(clash) is set in both env and secrets")
        }
        task.network = try (partial.network ?? []).map { try validateTaskHost($0, key: "\(key).network") }
        task.artifacts = try (partial.artifacts ?? []).map { try validateTaskArtifact($0, key: "\(key).artifacts") }
        task.allowRead = try (partial.allowRead ?? []).map {
            try validateTaskReadPath($0, key: "\(key).allow_read")
        }
        task.inspectTLS = partial.inspectTLS ?? false
        task.notify = partial.notify ?? true
        try checkTaskCombination(task, key: key)
        return task
    }

    /// Settings that contradict each other are refused: a task must never run with less protection than it states.
    private static func checkTaskCombination(_ task: TaskDefinition, key: String) throws {
        if task.isolation == .none {
            if task.profile != .generic {
                throw ConfigError.invalid("\(key): profile applies to the sandbox; remove it with isolation none")
            }
            if task.runtime != nil || task.image != nil {
                throw ConfigError.invalid(
                    "\(key): isolation none runs on this \(HostPlatform.noun); remove runtime and image")
            }
            if !task.network.isEmpty {
                throw ConfigError.invalid("\(key): network cannot be enforced with isolation none; remove it")
            }
        }
        if let name = task.secrets.filter({ $0.value.env }).keys.sorted().first, !task.isolation.allowsEnvSecrets {
            throw ConfigError.invalid(
                "\(key).secrets.\(name): env: true needs isolation strict, because under isolation "
                    + "\(task.isolation.rawValue) another job of your user can read the environment")
        }
        if !task.allowRead.isEmpty, !task.runsSandboxed {
            throw ConfigError.invalid("\(key): allow_read applies to the sandbox; remove it")
        }
        if task.inspectTLS, !task.runsSandboxed {
            throw ConfigError.invalid("\(key): inspect_tls applies to the sandbox; remove it")
        }
        if task.inspectTLS, task.network.isEmpty, task.profile != .node {
            throw ConfigError.invalid("\(key): inspect_tls needs network hosts to inspect; add network or remove it")
        }
        if task.image != nil, task.runtime == nil || task.runtime == .sandboxed {
            throw ConfigError.invalid("\(key).image needs runtime tart, container or docker")
        }
    }

    static func validateTaskName(_ raw: String, key: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespaces)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        guard !name.isEmpty, name.count <= taskNameLimit, name.unicodeScalars.allSatisfy({ allowed.contains($0) }),
            !name.hasPrefix(".")
        else {
            throw ConfigError.invalid(
                "\(key) must be letters, digits, '.', '_' or '-' (at most \(taskNameLimit) characters, not starting "
                    + "with '.'), got '\(raw)'")
        }
        return name
    }

    private static func parseTaskSchedule(_ partial: PartialConfig.PartialTaskSchedule, key: String) throws
        -> TaskSchedule
    {
        switch (partial.cron, partial.every) {
        case (nil, nil): throw ConfigError.invalid("\(key) needs cron (with an optional timezone) or every")
        case (.some, .some): throw ConfigError.invalid("\(key) has both cron and every; use one")
        case (nil, .some(let every)):
            if partial.timezone != nil { throw ConfigError.invalid("\(key).timezone applies to cron, not every") }
            do {
                let seconds = try TaskDuration.parse(every.text)
                guard seconds >= TaskSchedule.minimumInterval else {
                    throw ConfigError.invalid("\(key).every must be at least 1m, got '\(every.text)'")
                }
                return .every(seconds)
            } catch let error as TaskError {
                throw ConfigError.invalid("\(key).every: \(error.localizedDescription)")
            }
        case (.some(let cron), nil):
            let zone: TimeZone
            if let name = partial.timezone {
                guard let found = TimeZone(identifier: name) else {
                    throw ConfigError.invalid("\(key).timezone '\(name)' is not an IANA time zone (Europe/London)")
                }
                zone = found
            } else {
                zone = .current
            }
            do {
                return .cron(try CronExpression(cron), timeZone: zone)
            } catch {
                throw ConfigError.invalid("\(key).cron: \(error.localizedDescription)")
            }
        }
    }

    private static func parseEnum<T: RawRepresentable & CaseIterable>(
        _ raw: String?, default fallback: T, key: String
    ) throws -> T where T.RawValue == String {
        guard let raw else { return fallback }
        guard let value = T(rawValue: raw) else {
            let known = T.allCases.map(\.rawValue).joined(separator: ", ")
            throw ConfigError.invalid("\(key) must be one of \(known), got '\(raw)'")
        }
        return value
    }

    private static func validateEnvName(_ name: String, key: String) throws {
        let first = CharacterSet.letters.union(CharacterSet(charactersIn: "_"))
        let rest = first.union(.decimalDigits)
        guard let head = name.unicodeScalars.first, first.contains(head),
            name.unicodeScalars.allSatisfy({ rest.contains($0) })
        else {
            throw ConfigError.invalid("\(key) has '\(name)': environment variable names use letters, digits and '_'")
        }
    }

    private static func parseTaskEnv(_ raw: [String: String], key: String) throws -> [String: String] {
        for (name, value) in raw {
            try validateEnvName(name, key: key)
            guard !value.contains("\0") else { throw ConfigError.invalid("\(key).\(name) must not contain NUL") }
        }
        return raw
    }

    /// `secrets:` maps a name (letters, digits, `_`: the name of the file, and of the environment variable when
    /// `env: true`) to a Keychain item; the secret value is never in the config file.
    private static func parseTaskSecrets(_ raw: [String: TaskSecret], key: String) throws -> [String: TaskSecret] {
        var result: [String: TaskSecret] = [:]
        for (name, secret) in raw {
            try validateEnvName(name, key: key)
            let item = try validateKeychainName(secret.keychain, key: "\(key).\(name)")
            result[name] = TaskSecret(keychain: item, env: secret.env)
        }
        return result
    }

    /// `example.com`, `*.example.com`, optionally `:port`. A loopback name or address needs a port, and a private or
    /// otherwise local address is refused. Only what is written is checked, not what a name resolves to.
    private static func validateTaskHost(_ raw: String, key: String) throws -> String {
        let host = raw.trimmingCharacters(in: .whitespaces).lowercased()
        let allowed = CharacterSet.lowercaseLetters.union(.decimalDigits).union(CharacterSet(charactersIn: ".-:"))
        let body = host.hasPrefix("*.") ? String(host.dropFirst(2)) : host
        let hostPart = body.split(separator: ":", omittingEmptySubsequences: false)
        guard !body.isEmpty, hostPart.count <= 2, !hostPart[0].isEmpty,
            body.unicodeScalars.allSatisfy({ allowed.contains($0) }),
            hostPart.count == 1 || Int(hostPart[1]).map({ (1...65_535).contains($0) }) == true
        else {
            throw ConfigError.invalid("\(key) has '\(raw)': use a host name such as example.com or *.example.com[:443]")
        }
        try checkLocalHost(String(hostPart[0]), hasPort: hostPart.count == 2, raw: raw, key: key)
        return host
    }

    private static func checkLocalHost(_ name: String, hasPort: Bool, raw: String, key: String) throws {
        let labels = name.split(separator: ".")
        var loopback = labels.last == "localhost"
        var local = false
        var address = in_addr()
        // The end of an address, which a wildcard could match against one.
        if raw.contains("*."), labels.allSatisfy({ Int($0) != nil }) {
            local = true
            // `inet_aton` also reads the short, octal and hexadecimal spellings (127.1, 0x7f000001, 2130706433).
        } else if inet_aton(labels.joined(separator: "."), &address) != 0 {
            let value = UInt32(bigEndian: address.s_addr)
            loopback = value >> 24 == 127
            local = !loopback && ForgeHTTP.isPrivateIPv4(value)
        }
        if local {
            throw ConfigError.invalid("\(key) has '\(raw)': private and local network addresses are not allowed")
        }
        if loopback && !hasPort {
            throw ConfigError.invalid("\(key) has '\(raw)': a loopback host needs a port, such as localhost:3000")
        }
    }

    /// An absolute path or `~/…` without wildcards, which `srt` would expand.
    private static func validateTaskReadPath(_ raw: String, key: String) throws -> String {
        let path = raw.trimmingCharacters(in: .whitespaces)
        guard path.hasPrefix("/") || path == "~" || path.hasPrefix("~/"),
            !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }),
            !path.contains(where: { "*?[]".contains($0) })
        else {
            throw ConfigError.invalid("\(key) has '\(raw)': use an absolute path or ~/…, without '..' or wildcards")
        }
        let host = SandboxHost.current()
        let expanded = SandboxReadRules.expanded(path, home: host.home)
        if let why = SandboxReadRules.refusal(
            of: expanded, home: host.home, supportDirectory: host.supportDirectory)
        {
            throw ConfigError.invalid("\(key) has '\(raw)': \(why)")
        }
        return path
    }

    /// A relative path or glob inside the task's working directory.
    private static func validateTaskArtifact(_ raw: String, key: String) throws -> String {
        let path = raw.trimmingCharacters(in: .whitespaces)
        guard !path.isEmpty, !path.hasPrefix("/"), !path.hasPrefix("~"),
            !path.split(separator: "/").contains("..")
        else {
            throw ConfigError.invalid("\(key) has '\(raw)': use a path relative to the working directory, without '..'")
        }
        return path
    }
}
