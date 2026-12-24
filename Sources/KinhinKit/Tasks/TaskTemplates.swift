import Foundation

/// One value a gallery template asks for before it builds its task (a repository, a host, a tool list).
public struct TaskTemplateInput: Sendable, Equatable, Identifiable {
    public let key: String
    public let label: String
    public let defaultValue: String
    public var id: String { key }

    public init(key: String, label: String, defaultValue: String) {
        self.key = key
        self.label = label
        self.defaultValue = defaultValue
    }
}

/// A ready-made task: its inputs, and the `TaskDraft` they produce. The draft goes through the same validation as a
/// `tasks:` entry. Every input is checked, and one that goes into a command goes in as one quoted shell word, so a value
/// can never add a command.
public struct TaskTemplate: Sendable, Identifiable {
    public let id: String
    public let name: String
    public let purpose: String
    /// The default schedule in words, as the gallery shows it ("Daily 03:00"). It matches the draft's cron.
    public let schedule: String
    public let inputs: [TaskTemplateInput]
    private let build: @Sendable ([String: String]) -> TaskDraft
    private let check: @Sendable ([String: String]) -> String?

    init(
        id: String, name: String, purpose: String, schedule: String, inputs: [TaskTemplateInput],
        build: @escaping @Sendable ([String: String]) -> TaskDraft,
        check: @escaping @Sendable ([String: String]) -> String?
    ) {
        self.id = id
        self.name = name
        self.purpose = purpose
        self.schedule = schedule
        self.inputs = inputs
        self.build = build
        self.check = check
    }

    /// The defaults of every input, overridden by `values`.
    public func values(overriding values: [String: String] = [:]) -> [String: String] {
        var merged = Dictionary(uniqueKeysWithValues: inputs.map { ($0.key, $0.defaultValue) })
        for (key, value) in values where merged[key] != nil { merged[key] = value }
        return merged
    }

    /// Why the values cannot make a task yet, nil when they can.
    public func problem(_ values: [String: String] = [:]) -> String? {
        check(self.values(overriding: values))
    }

    /// The draft for the values; the defaults fill any input not given. Check `problem` first.
    public func draft(_ values: [String: String] = [:]) -> TaskDraft {
        build(self.values(overriding: values))
    }
}

/// The gallery: six tasks a user adds to their setup and customizes first. Every one runs in a sandbox with its own
/// folder or in a fresh VM, and the network a sandboxed one may reach is the host its inputs name.
public enum TaskTemplateCatalog {
    public static let all: [TaskTemplate] = [
        dependencyAudit, staleBranches, outdatedDependencies, endpointUptime, certificateExpiry, apiReport,
        repositoryMirror, aiReview,
    ]

    // MARK: - Input checks

    /// An https URL with a host, and no whitespace, control character or character a shell would read as syntax.
    /// Scalar by scalar: to `Character`, "\r\n" is one character, and not the "\n" a list of characters names.
    static func isSafeHTTPS(_ text: String) -> Bool {
        guard let url = URL(string: text), url.scheme == "https", url.host?.isEmpty == false else { return false }
        return !text.unicodeScalars.contains { scalar in
            scalar.properties.isWhitespace || scalar.properties.generalCategory == .control
                || "'\"`$;&|<>()\\".unicodeScalars.contains(scalar)
        }
    }

    /// `value` as one shell word for a command: as it is when the shell takes it literally, else single-quoted. The
    /// check above is not what keeps a command whole; this is.
    static func word(_ value: String) -> String { ShellWord.quoted(value) }

    static func host(of text: String) -> String? { URL(string: text)?.host }

    /// A bare DNS name: letters, digits, dots and hyphens.
    static func isHostName(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }
    }

    static func repositoryProblem(_ text: String) -> String? {
        isSafeHTTPS(text) ? nil : "Enter an https:// repository URL, for example https://github.com/acme/web.git."
    }

    // MARK: - Templates

    static let dependencyAudit = TaskTemplate(
        id: "dependency-audit", name: "Nightly dependency audit",
        purpose:
            "Clones the repository, runs npm audit, and saves audit.json as an artifact. The run fails when an advisory at or above the level is found, which raises an alert.",
        schedule: "Daily 03:00",
        inputs: [
            TaskTemplateInput(
                key: "repository", label: "Repository (HTTPS)", defaultValue: "https://github.com/acme/web.git"),
            TaskTemplateInput(key: "level", label: "Fail on (moderate, high or critical)", defaultValue: "high"),
        ],
        build: { values in
            let repo = values["repository", default: ""]
            var draft = TaskDraft()
            draft.name = "nightly-dependency-audit"
            draft.run =
                "git clone --depth 1 \(word(repo)) repo && cd repo && npm audit --audit-level=\(word(values["level", default: "high"])) --json > ../audit.json"
            draft.cron = "0 3 * * *"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.profile = SandboxProfile.node.rawValue
            draft.network = [host(of: repo) ?? "", "registry.npmjs.org"].filter { !$0.isEmpty }
            draft.artifacts = ["audit.json"]
            draft.timeout = "15m"
            return draft
        },
        check: { values in
            if let problem = repositoryProblem(values["repository", default: ""]) { return problem }
            return ["moderate", "high", "critical"].contains(values["level", default: ""])
                ? nil : "Fail on must be moderate, high or critical."
        })

    static let staleBranches = TaskTemplate(
        id: "stale-branches", name: "Stale branches",
        purpose:
            "Lists the branches of a repository with no commit in the given number of days, as stale-branches.txt. It only reports, and deletes nothing.",
        schedule: "Mondays 08:00",
        inputs: [
            TaskTemplateInput(
                key: "repository", label: "Repository (HTTPS)", defaultValue: "https://github.com/acme/web.git"),
            TaskTemplateInput(key: "days", label: "Stale after (days)", defaultValue: "90"),
        ],
        build: { values in
            let repo = values["repository", default: ""]
            var draft = TaskDraft()
            draft.name = "stale-branches"
            // The cutoff is a Unix time computed in the run, so the list needs no date tools. A partial clone fetches
            // every commit's date without the file contents.
            draft.run =
                "git clone --mirror --filter=blob:none \(word(repo)) mirror.git && cutoff=$(( $(date +%s) - STALE_DAYS * 86400 )) && git -C mirror.git for-each-ref --format='%(committerdate:unix) %(refname:short)' refs/heads | awk -v cutoff=\"$cutoff\" '$1 < cutoff { print $2 }' > stale-branches.txt"
            draft.cron = "0 8 * * 1"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.env = ["STALE_DAYS": values["days", default: "90"]]
            draft.network = [host(of: repo) ?? ""].filter { !$0.isEmpty }
            draft.artifacts = ["stale-branches.txt"]
            draft.timeout = "30m"
            return draft
        },
        check: { values in
            if let problem = repositoryProblem(values["repository", default: ""]) { return problem }
            guard let days = Int(values["days", default: ""]), (1...3650).contains(days) else {
                return "Stale after must be a whole number of days, 1 to 3650."
            }
            return nil
        })

    static let outdatedDependencies = TaskTemplate(
        id: "outdated-dependencies", name: "Outdated dependencies",
        purpose:
            "Installs a repository's npm dependencies and saves what is outdated as outdated.json. It never fails for outdated packages, only when the check itself breaks.",
        schedule: "Tuesdays 07:00",
        inputs: [
            TaskTemplateInput(
                key: "repository", label: "Repository (HTTPS)", defaultValue: "https://github.com/acme/web.git")
        ],
        build: { values in
            let repo = values["repository", default: ""]
            var draft = TaskDraft()
            draft.name = "outdated-dependencies"
            // `npm outdated` exits 1 when something is outdated; that is a result, so only a higher exit code fails.
            draft.run =
                "git clone --depth 1 \(word(repo)) repo && cd repo && npm ci --ignore-scripts && (npm outdated --json > ../outdated.json || [ $? -eq 1 ])"
            draft.cron = "0 7 * * 2"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.profile = SandboxProfile.node.rawValue
            draft.network = [host(of: repo) ?? "", "registry.npmjs.org"].filter { !$0.isEmpty }
            draft.artifacts = ["outdated.json"]
            draft.timeout = "20m"
            return draft
        },
        check: { values in repositoryProblem(values["repository", default: ""]) })

    static let endpointUptime = TaskTemplate(
        id: "endpoint-uptime", name: "Endpoint uptime",
        purpose:
            "Requests a URL every 15 minutes and fails, which raises an alert, when the status is not the expected one or the request times out.",
        schedule: "Every 15 minutes",
        inputs: [
            TaskTemplateInput(key: "url", label: "URL (HTTPS)", defaultValue: "https://example.com/"),
            TaskTemplateInput(key: "status", label: "Expected status", defaultValue: "200"),
        ],
        build: { values in
            let url = values["url", default: ""]
            var draft = TaskDraft()
            draft.name = "endpoint-uptime"
            // The status is written to a file for each run, and the run fails when it is not the expected one.
            draft.run =
                "code=$(curl -sS -o /dev/null -m 10 -w '%{http_code}' \(word(url)) || echo 000); echo \"$(date -u +%FT%TZ) $code\" > uptime.txt; [ \"$code\" = \"$EXPECTED_STATUS\" ]"
            draft.cron = "*/15 * * * *"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.env = ["EXPECTED_STATUS": values["status", default: "200"]]
            draft.network = [host(of: url) ?? ""].filter { !$0.isEmpty }
            draft.artifacts = ["uptime.txt"]
            draft.timeout = "2m"
            return draft
        },
        check: { values in
            if let problem = repositoryProblem(values["url", default: ""]) {
                return problem.replacingOccurrences(of: "repository URL", with: "URL")
            }
            guard let status = Int(values["status", default: ""]), (100...599).contains(status) else {
                return "Expected status must be an HTTP status code, for example 200."
            }
            return nil
        })

    static let certificateExpiry = TaskTemplate(
        id: "certificate-expiry", name: "Certificate expiry",
        purpose: "Warn before a host's TLS certificate expires.",
        schedule: "Daily 09:00",
        inputs: [
            TaskTemplateInput(key: "host", label: "Host", defaultValue: "example.com"),
            TaskTemplateInput(key: "days", label: "Warn within (days)", defaultValue: "14"),
        ],
        build: { values in
            let host = values["host", default: ""]
            let seconds = (Int(values["days", default: ""]) ?? 14) * 86_400
            var draft = TaskDraft()
            draft.name = "certificate-expiry"
            // `checkend` exits non-zero when the certificate expires within the window, so the run fails and alerts.
            draft.run =
                "echo | openssl s_client -servername \(word(host)) -connect \(word(host)):443 2>/dev/null | openssl x509 -noout -subject -enddate -checkend \(seconds)"
            draft.cron = "0 9 * * *"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.network = [host]
            draft.timeout = "5m"
            return draft
        },
        check: { values in
            if !isHostName(values["host", default: ""]) { return "Enter a host name, for example example.com." }
            guard let days = Int(values["days", default: ""]), (1...365).contains(days) else {
                return "Warn within must be a whole number of days, 1 to 365."
            }
            return nil
        })

    static let apiReport = TaskTemplate(
        id: "api-report", name: "API report",
        purpose: "Fetch a report from an API with a token kept in the Keychain.",
        schedule: "Daily 06:00",
        inputs: [
            TaskTemplateInput(key: "url", label: "Report URL (HTTPS)", defaultValue: "https://api.example.com/report"),
            TaskTemplateInput(key: "item", label: "Keychain item for the token", defaultValue: "api-token"),
        ],
        build: { values in
            let url = values["url", default: ""]
            var draft = TaskDraft()
            draft.name = "api-report"
            // The token is a file the run reads, handed to curl on stdin so it never appears in an argument.
            draft.run =
                "printf 'Authorization: Bearer %s' \"$(cat \"$KINHIN_SECRETS_DIR/API_TOKEN\")\" | curl -fsS -H @- \(word(url)) -o report.json"
            draft.cron = "0 6 * * *"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.network = [host(of: url) ?? ""].filter { !$0.isEmpty }
            draft.secrets = ["API_TOKEN": TaskSecret(keychain: values["item", default: ""])]
            draft.artifacts = ["report.json"]
            draft.timeout = "15m"
            return draft
        },
        check: { values in
            if let problem = repositoryProblem(values["url", default: ""]) {
                return problem.replacingOccurrences(of: "repository URL", with: "report URL")
            }
            return isSafeName(values["item", default: ""])
                ? nil : "The Keychain item name can use letters, digits, . _ and -."
        })

    static let repositoryMirror = TaskTemplate(
        id: "repository-mirror", name: "Repository mirror",
        purpose: "Keep a weekly git bundle of a repository, copied out as an artifact.",
        schedule: "Sundays 04:00",
        inputs: [
            TaskTemplateInput(
                key: "repository", label: "Repository (HTTPS)", defaultValue: "https://github.com/acme/web.git")
        ],
        build: { values in
            let repo = values["repository", default: ""]
            var draft = TaskDraft()
            draft.name = "repository-mirror"
            draft.run =
                "git clone --mirror \(word(repo)) mirror.git && git -C mirror.git bundle create \"$PWD/repo.bundle\" --all"
            draft.cron = "0 4 * * 0"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.network = [host(of: repo) ?? ""].filter { !$0.isEmpty }
            draft.artifacts = ["repo.bundle"]
            draft.timeout = "2h"
            return draft
        },
        check: { values in repositoryProblem(values["repository", default: ""]) })

    /// Runs the Rust program in `examples/ai-review` of a repository (a `rustc` build, no crates), against an Ollama
    /// server on this Mac. The sandbox may reach only the program's host, the reviewed repository's host, and the
    /// Ollama address, which must be loopback: a VM could not reach the host's Ollama, so this stays sandboxed.
    static let aiReview = TaskTemplate(
        id: "ai-review", name: "AI review",
        purpose:
            "Builds the ai-review program from a repository, asks a local Ollama model for a verdict on the latest commit of another repository (decision.json), and writes a written review (review.md). Run it by hand.",
        schedule: "By hand",
        inputs: [
            TaskTemplateInput(
                key: "program", label: "Program repository (HTTPS)",
                defaultValue: "https://github.com/RabinApps/kinhin.git"),
            TaskTemplateInput(key: "program_ref", label: "Program branch or tag", defaultValue: "develop"),
            TaskTemplateInput(
                key: "repository", label: "Repository to review (HTTPS)",
                defaultValue: "https://github.com/acme/web.git"),
            TaskTemplateInput(key: "ollama", label: "Ollama address (loopback)", defaultValue: "127.0.0.1:11434"),
            TaskTemplateInput(key: "decision_model", label: "Decision model", defaultValue: "clef-flash"),
            TaskTemplateInput(key: "review_model", label: "Review model", defaultValue: "qwen3:8b"),
        ],
        build: { values in
            let program = values["program", default: ""]
            let repo = values["repository", default: ""]
            let ollama = values["ollama", default: ""]
            var draft = TaskDraft()
            draft.name = "ai-review"
            // The program is built with rustc, which the sandbox reads from its PATH. The review runs in the run folder,
            // so decision.json and review.md land where the artifacts are collected.
            draft.run =
                "curl -sSfL \(rustArchive) -o rust.tar.gz && curl -sSfL \(rustArchive).sha256 -o rust.sha256 && printf '%s  rust.tar.gz\\n' $(cut -d' ' -f1 rust.sha256) | shasum -a 256 -c - && tar -xzf rust.tar.gz && ./rust-\(rustVersion)-aarch64-apple-darwin/install.sh --prefix=$PWD/rust --components=rustc,cargo,rust-std-aarch64-apple-darwin && export PATH=$PWD/rust/bin:$PATH && git clone --sparse --depth 1 --branch \(word(values["program_ref", default: ""])) \(word(program)) kinhin && git -C kinhin sparse-checkout set examples/ai-review && git clone --no-checkout --depth 2 \(word(repo)) repo && git -C repo diff HEAD~1 HEAD > change.diff && rustc --edition 2021 -O kinhin/examples/ai-review/src/main.rs -o ai-review && ./ai-review --diff change.diff --ollama \(word(ollama)) --decision-model \(word(values["decision_model", default: ""])) --review-model \(word(values["review_model", default: ""])); status=$?; rm -rf rust rust-\(rustVersion)-aarch64-apple-darwin rust.tar.gz rust.sha256 kinhin repo ai-review; exit $status"
            draft.runtime = TaskRuntimeKind.sandboxed.rawValue
            draft.profile = SandboxProfile.node.rawValue
            // Each host once: the program and the reviewed repository are often on the same forge.
            var hosts: [String] = []
            for name in [host(of: program) ?? "", host(of: repo) ?? "", rustHost, ollama] where !name.isEmpty {
                if !hosts.contains(name) { hosts.append(name) }
            }
            draft.network = hosts
            draft.artifacts = ["decision.json", "review.md"]
            draft.timeout = "30m"
            return draft
        },
        check: { values in
            if let problem = repositoryProblem(values["program", default: ""]) {
                return problem.replacingOccurrences(of: "repository URL", with: "program repository URL")
            }
            if let problem = repositoryProblem(values["repository", default: ""]) { return problem }
            let ref = values["program_ref", default: ""]
            if ref.isEmpty || ref.hasPrefix("-") || ref.contains(where: \.isWhitespace) {
                return "The program branch or tag must be a name without spaces, and not start with a dash."
            }
            if !isLoopbackAddress(values["ollama", default: ""]) {
                return "The Ollama address must be 127.0.0.1 or localhost with a port, such as 127.0.0.1:11434."
            }
            if !isSafeName(values["decision_model", default: ""]) || !isSafeName(values["review_model", default: ""]) {
                return "Model names can use letters, digits, . _ + : and -."
            }
            return nil
        })

    /// The Rust toolchain the sandbox downloads for itself: the standalone Apple silicon archive from the official
    /// host, checked against its published SHA-256 before it is unpacked. Only rustc, cargo and the standard library
    /// are installed.
    static let rustVersion = "1.100.1"
    static let rustArchive = "https://static.rust-lang.org/dist/rust-1.100.1-aarch64-apple-darwin.tar.gz"
    static let rustHost = "static.rust-lang.org"

    /// `host:port` on the loopback address, which is the only Ollama the review may reach.
    static func isLoopbackAddress(_ text: String) -> Bool {
        guard let colon = text.lastIndex(of: ":") else { return false }
        let name = text[..<colon]
        guard name == "127.0.0.1" || name == "localhost", let port = Int(text[text.index(after: colon)...]) else {
            return false
        }
        return (1...65535).contains(port)
    }

    /// A name a shell word can hold without quoting: letters, digits and . _ + : -.
    static func isSafeName(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || ".-_+:".contains($0)) }
    }
}
