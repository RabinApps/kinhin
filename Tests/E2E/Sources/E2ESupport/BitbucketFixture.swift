import Foundation

/// A real Bitbucket Cloud repository, for a forge that cannot be self-hosted. Gated: it runs only when
/// `KINHIN_E2E_BITBUCKET_TOKEN` (a repository access token with the `repository:write`, `pipeline`, `pipeline:write`
/// and `runner:write` scopes) and `KINHIN_E2E_BITBUCKET_SCOPE` (`workspace/repo` of a **throwaway** repository that
/// already has a commit on its main branch) are set. `stop()` stops the pipelines it started and removes the pipeline
/// file it committed; Bitbucket keeps the finished pipelines' history.
///
/// Every job is a custom pipeline of one `bitbucket-pipelines.yml` that this fixture rewrites on each push and then
/// starts through the API, so jobs never wait on a push trigger and never read each other's file. A job proves it ran
/// by printing a `E2E-PROOF-<nonce>:` line, which the step log carries; Bitbucket has no issues to open.
///
/// Not verified live in the session that wrote it (no throwaway repository was available); the first run on a
/// machine with credentials is its acceptance test. `docs/forges/bitbucket.md` lists what that run must confirm.
public actor BitbucketFixture: RemoteFixture {
    public nonisolated let kind = ForgeKind.bitbucket
    /// Bitbucket fails a step at once when no online runner carries its labels, so there is no waiting job to start a
    /// runner for: one has to be online before the pipeline starts.
    public nonisolated let needsRunnerFloor = true

    public static var isConfigured: Bool {
        E2E.flag("KINHIN_E2E_BITBUCKET_TOKEN") != nil && E2E.flag("KINHIN_E2E_BITBUCKET_SCOPE") != nil
    }

    static let apiBase = "https://api.bitbucket.org/2.0"
    private static let pipelineFile = "bitbucket-pipelines.yml"

    let scope: String
    private let pat: String
    private var branch = "main"
    /// The custom pipelines committed so far, by name; the file holds all of them.
    private var customPipelines: [(name: String, yaml: String)] = []
    /// Custom caches (name: path) some pipeline in the file uses; the file defines all of them.
    private var cacheDefinitions: [String: String] = [:]
    private var started: [String] = []
    private var runners: Set<String> = []

    public init() throws {
        guard let token = E2E.flag("KINHIN_E2E_BITBUCKET_TOKEN"), let scope = E2E.flag("KINHIN_E2E_BITBUCKET_SCOPE")
        else {
            throw E2EError.unavailable("set KINHIN_E2E_BITBUCKET_TOKEN and KINHIN_E2E_BITBUCKET_SCOPE (workspace/repo)")
        }
        guard scope.split(separator: "/").count == 2 else {
            throw E2EError.unavailable("KINHIN_E2E_BITBUCKET_SCOPE must be workspace/repo, got \(scope)")
        }
        pat = token
        self.scope = scope
    }

    public var account: FleetConfig.Account {
        FleetConfig.Account(name: "bitbucket", forge: "bitbucket", scope: scope)
    }

    public var token: String { pat }

    public func start() async throws {
        let repo = try await call("GET", "")
        guard repo.ok, let object = repo.json as? [String: Any] else {
            throw E2EError.failed("cannot read \(scope) with the given token: \(repo.status) \(repo.text)")
        }
        guard let main = (object["mainbranch"] as? [String: Any])?["name"] as? String else {
            throw E2EError.failed("\(scope) has no main branch; commit once to it first")
        }
        branch = main
        try await requirePipelines()
    }

    /// Turning Pipelines on needs `repository:admin`, which the tests' token does not have: they only ask for it when
    /// Pipelines is off. A token that may not read the setting goes on, and starting a pipeline then says what is wrong.
    private func requirePipelines() async throws {
        let config = try await call("GET", "/pipelines_config")
        if config.ok, (config.json as? [String: Any])?["enabled"] as? Bool == true { return }
        if config.status == 401 || config.status == 403 {
            print("[bitbucket] cannot read whether Pipelines is on: \(config.status); going on")
            return
        }
        let enabled = try await call("PUT", "/pipelines_config", body: Http.encode(["enabled": true]))
        guard enabled.ok else {
            throw E2EError.failed(
                "Pipelines is off for \(scope) (\(config.status)); turn it on in the repository's settings, "
                    + "under Pipelines: \(enabled.status) \(enabled.text)")
        }
    }

    public nonisolated var remoteForge: ForgeKind { .bitbucket }
    public nonisolated var remoteScope: String { scope }

    public func adopt(_ entry: RemoteLedger.Entry) {
        switch entry.kind {
        case "run": started.append(entry.value)
        case "file": customPipelines.append((entry.value, ""))
        case "runner":
            runners.insert(entry.value)
            remember("runner", entry.value)
        default: break
        }
    }

    private func removeRunners() async throws {
        guard !runners.isEmpty else { return }
        let response = try await call("GET", "/pipelines-config/runners?pagelen=100")
        guard response.ok, let values = (response.json as? [String: Any])?["values"] as? [[String: Any]] else {
            throw E2EError.failed("listing the runners: \(response.status)")
        }
        for runner in values {
            guard let name = runner["name"] as? String, runners.contains(name), let uuid = runner["uuid"] as? String
            else { continue }
            let removed = try await call("DELETE", "/pipelines-config/runners/\(Self.encode(uuid))")
            guard removed.ok || removed.status == 404 else {
                throw E2EError.failed("runner \(name): \(removed.status)")
            }
        }
        for name in runners { forget("runner", name) }
        runners.removeAll()
    }

    public func stop() async throws {
        var failures: [String] = []
        var running: [String] = []
        for uuid in started {
            do {
                let pipeline = try await call("GET", "/pipelines/\(Self.encode(uuid))")
                let state = (pipeline.json as? [String: Any])?["state"] as? [String: Any]
                // A finished pipeline cannot be stopped and needs no stopping.
                if pipeline.status != 404, state?["name"] as? String != "COMPLETED" {
                    let response = try await call("POST", "/pipelines/\(Self.encode(uuid))/stopPipeline")
                    guard response.ok else { throw E2EError.failed("\(response.status) \(response.text)") }
                }
                forget("run", uuid)
            } catch {
                running.append(uuid)
                failures.append("stopping pipeline \(uuid): \(error)")
            }
        }
        started = running
        if !customPipelines.isEmpty {
            do {
                // A form field named `files` deletes that path in the commit.
                let existing = try await call("GET", "/src/\(branch)/\(Self.pipelineFile)")
                let removed =
                    existing.status == 404
                    ? existing
                    : try await commit(
                        form: ["files": Self.pipelineFile, "message": "e2e cleanup", "branch": branch])
                if removed.ok || removed.status == 404 {
                    customPipelines.removeAll()
                    forget("file", Self.pipelineFile)
                } else {
                    failures.append("removing \(Self.pipelineFile): \(removed.status) \(removed.text)")
                }
            } catch {
                failures.append("removing \(Self.pipelineFile): \(error)")
            }
        }
        do { try await removeRunners() } catch { failures.append("\(error)") }
        guard failures.isEmpty else {
            throw E2EError.failed("cleanup left Bitbucket state behind:\n" + failures.joined(separator: "\n"))
        }
    }

    /// `runs-on` labels: `self.hosted`, the platform label the runner advertises, and the pool's marker.
    public nonisolated func jobLabels(for runtime: RuntimeKind) -> [String] {
        let platform = runtime.guestKernel == "Linux" ? "linux.shell" : "macos"
        var labels = ["self.hosted", platform]
        // Bitbucket's labels have dots where kinhin's have hyphens. A marker that is a Bitbucket platform label
        // (a Tart Linux lane's `linux`) is not added: a runner has one platform label, so kinhin drops it
        // (`BitbucketForge.runnerLabels`) and a step that asked for it would find no runner.
        let marker = runtime.runsOn.replacingOccurrences(of: "-", with: ".")
        let platforms: Set<String> = [
            "linux", "linux.shell", "linux.arm64", "linux.arm64.shell", "macos", "macos.tart", "windows",
        ]
        if !labels.contains(marker), !platforms.contains(marker) { labels.append(marker) }
        return labels
    }

    public nonisolated func proofScript(extra: String) -> String {
        """
        set -e
        \(extra)
        BODY="$(uname -s) $(hostname) $(pwd) ${E2E_EXTRA:-}"
        echo "E2E-PROOF-$E2E_NONCE: $BODY"
        """
    }

    public func pushWorkflow(name: String, labels: [String], nonce: String, script: String) async throws {
        try await pushWorkflow(name: name, labels: labels, nonce: nonce, image: nil, script: script)
    }

    /// `image` is the step's `image:`, which only runners that start a guest per step read.
    public func pushWorkflow(name: String, labels: [String], nonce: String, image: String?, script: String)
        async throws
    {
        try await pushPipeline(name: name, labels: labels, nonce: nonce, image: image, steps: [(script, [])])
    }

    /// A pipeline of steps one after another, each with the files it keeps as artifacts for the steps after it.
    /// `caches` (name: path) are custom caches every step of this pipeline uses; Bitbucket uploads one after a step
    /// that succeeded, if it does not exist yet.
    public func pushPipeline(
        name: String, labels: [String], nonce: String, image: String? = nil,
        steps: [(script: String, artifacts: [String])], caches: [String: String] = [:]
    ) async throws {
        let pipeline = "e2e-\(name)-\(nonce)"
        var lines = ["    \(pipeline):"]
        for (index, step) in steps.enumerated() {
            lines.append("      - step:")
            lines.append("          name: e2e" + (index == 0 ? "" : "-\(index + 1)"))
            if let image { lines.append("          image: \(image)") }
            lines.append("          runs-on:")
            lines += labels.map { "            - \($0)" }
            lines.append("          script:")
            lines.append("            - |")
            lines += ("export E2E_NONCE=\(nonce)\n" + step.script).split(
                separator: "\n", omittingEmptySubsequences: false
            ).map { "                  \($0)" }
            if !step.artifacts.isEmpty {
                lines.append("          artifacts:")
                lines += step.artifacts.map { "            - '\($0)'" }
            }
            if !caches.isEmpty {
                lines.append("          caches:")
                lines += caches.keys.sorted().map { "            - \($0)" }
            }
        }
        let yaml = lines.joined(separator: "\n")
        customPipelines.append((pipeline, yaml))
        cacheDefinitions.merge(caches) { _, new in new }
        remember("file", Self.pipelineFile)
        var definitions = ""
        if !cacheDefinitions.isEmpty {
            definitions =
                "definitions:\n  caches:\n"
                + cacheDefinitions.sorted { $0.key < $1.key }.map { "    \($0.key): '\($0.value)'\n" }.joined()
        }
        let file =
            definitions + "pipelines:\n  custom:\n" + customPipelines.map(\.yaml).joined(separator: "\n") + "\n"
        let pushed = try await commit(
            form: [Self.pipelineFile: file, "message": "e2e \(name)", "branch": branch])
        guard pushed.ok else {
            throw E2EError.failed("pushing the pipeline file failed: \(pushed.status) \(pushed.text)")
        }
        try await awaitOnlineRunner(labels: labels)
        let run = try await call(
            "POST", "/pipelines/",
            body: Http.encode([
                "target": [
                    "type": "pipeline_ref_target", "ref_type": "branch", "ref_name": branch,
                    "selector": ["type": "custom", "pattern": pipeline],
                ]
            ]))
        guard run.ok, let uuid = (run.json as? [String: Any])?["uuid"] as? String else {
            throw E2EError.failed("starting the pipeline failed: \(run.status) \(run.text)")
        }
        started.append(uuid)
        remember("run", uuid)
    }

    /// Waits until a runner that can take the step is online (busy ones count: the step then queues).
    private func awaitOnlineRunner(labels: [String]) async throws {
        let wanted = Set(labels.map { $0.lowercased() })
        try await eventually("an online runner with the labels \(labels)", timeout: 480, interval: 3) {
            let response = try await self.call("GET", "/pipelines-config/runners?pagelen=100")
            let values = (response.json as? [String: Any])?["values"] as? [[String: Any]] ?? []
            let online = values.contains { runner in
                let labels = Set((runner["labels"] as? [String] ?? []).map { $0.lowercased() })
                let status = (runner["state"] as? [String: Any])?["status"] as? String
                return status == "ONLINE" && wanted.isSubset(of: labels)
            }
            return online ? true : nil
        }
    }

    public func proof(nonce: String) async throws -> String? {
        let prefix = "E2E-PROOF-\(nonce): "
        for uuid in started {
            let steps = try await call("GET", "/pipelines/\(Self.encode(uuid))/steps/")
            guard let values = (steps.json as? [String: Any])?["values"] as? [[String: Any]] else { continue }
            for step in values {
                guard let stepUUID = step["uuid"] as? String else { continue }
                let log = try await call("GET", "/pipelines/\(Self.encode(uuid))/steps/\(Self.encode(stepUUID))/log")
                guard log.ok else { continue }
                // The command's own echo spells `$E2E_NONCE`, so only the printed line starts with the literal nonce.
                for line in log.text.split(whereSeparator: \.isNewline) where line.hasPrefix(prefix) {
                    return String(line.dropFirst(prefix.count))
                }
            }
        }
        return nil
    }

    /// Every line of the steps' logs that starts with `prefix`.
    public func logLines(prefix: String) async throws -> [String] {
        var lines: [String] = []
        for uuid in started {
            let steps = try await call("GET", "/pipelines/\(Self.encode(uuid))/steps/")
            for step in (steps.json as? [String: Any])?["values"] as? [[String: Any]] ?? [] {
                guard let id = step["uuid"] as? String else { continue }
                let log = try await call("GET", "/pipelines/\(Self.encode(uuid))/steps/\(Self.encode(id))/log")
                guard log.ok else { continue }
                lines += log.text.split(whereSeparator: \.isNewline).map(String.init).filter { $0.hasPrefix(prefix) }
            }
        }
        return lines
    }

    /// One status per pipeline this fixture started, in Bitbucket's vocabulary mapped to the protocol's.
    public func runStatuses() async throws -> [String] {
        var statuses: [String] = []
        for uuid in started {
            let response = try await call("GET", "/pipelines/\(Self.encode(uuid))")
            guard let state = (response.json as? [String: Any])?["state"] as? [String: Any],
                let name = state["name"] as? String
            else { continue }
            let result = (state["result"] as? [String: Any])?["name"] as? String
            statuses.append(Self.status(state: name, result: result))
        }
        return statuses
    }

    static func status(state: String, result: String?) -> String {
        switch state {
        case "COMPLETED": return result == "SUCCESSFUL" ? "success" : "failure"
        case "IN_PROGRESS": return "running"
        default: return "waiting"
        }
    }

    /// The names of the repository's runners Bitbucket lists as online.
    public func onlineRunners() async throws -> [String] {
        let response = try await call("GET", "/pipelines-config/runners?pagelen=100")
        guard response.ok, let values = (response.json as? [String: Any])?["values"] as? [[String: Any]] else {
            throw E2EError.failed("listing the runners failed: \(response.status) \(response.text)")
        }
        return values.filter { ($0["state"] as? [String: Any])?["status"] as? String == "ONLINE" }
            .compactMap { $0["name"] as? String }
    }

    public func registeredRunners() async throws -> [String] {
        let response = try await call("GET", "/pipelines-config/runners")
        guard let values = (response.json as? [String: Any])?["values"] as? [[String: Any]] else { return [] }
        return values.compactMap { $0["name"] as? String }
    }

    /// With each step's state as Bitbucket words it: a step can fail without ever reaching a runner, and only its
    /// `state.result.error` says why.
    public func diagnostics() async -> String {
        var lines = ["[bitbucket] \(scope), branch \(branch), pipelines \(started)"]
        for uuid in started {
            // A refused pipeline has no steps, and only its own state says why.
            let pipeline = try? await call("GET", "/pipelines/\(Self.encode(uuid))")
            if let state = (pipeline?.json as? [String: Any])?["state"],
                let text = try? JSONSerialization.data(
                    withJSONObject: state, options: [.sortedKeys, .fragmentsAllowed])
            {
                lines.append("[bitbucket] pipeline \(uuid): \(String(decoding: text, as: UTF8.self))")
            }
            let steps = try? await call("GET", "/pipelines/\(Self.encode(uuid))/steps/")
            for step in (steps?.json as? [String: Any])?["values"] as? [[String: Any]] ?? [] {
                let state = step["state"].flatMap {
                    try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .fragmentsAllowed])
                }
                lines.append(
                    "[bitbucket] step of \(uuid): \(state.map { String(decoding: $0, as: UTF8.self) } ?? "no state")")
                // A runner that was replaced took its own log along; Bitbucket still has what the step printed.
                let result = (step["state"] as? [String: Any])?["result"] as? [String: Any]
                guard result?["name"] as? String != "SUCCESSFUL", let id = step["uuid"] as? String,
                    let log = try? await call("GET", "/pipelines/\(Self.encode(uuid))/steps/\(Self.encode(id))/log")
                else { continue }
                let tail = log.ok ? log.text.split(whereSeparator: \.isNewline).suffix(40) : ["no log: \(log.status)"]
                lines += tail.map { "[bitbucket]   | \($0)" }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// `{uuid}` → `%7Buuid%7D`: Bitbucket's identifiers carry braces a URL path must encode.
    static func encode(_ uuid: String) -> String {
        uuid.replacingOccurrences(of: "{", with: "%7B").replacingOccurrences(of: "}", with: "%7D")
    }

    /// A commit through `POST …/src`, which takes a form: each field is a file path and its content, plus the
    /// `message` and `branch`.
    private func commit(form: [String: String]) async throws -> Http.Response {
        return try await Http.request(
            "POST", "\(Self.apiBase)/repositories/\(scope)/src",
            headers: ["Authorization": "Bearer \(pat)", "Content-Type": "application/x-www-form-urlencoded"],
            body: Self.formBody(form), timeout: 60)
    }

    static func formBody(_ fields: [String: String]) -> Data {
        let unreserved = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let body = fields.map { key, value in
            let name = key.addingPercentEncoding(withAllowedCharacters: unreserved) ?? key
            let content = value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
            return "\(name)=\(content)"
        }.joined(separator: "&")
        return Data(body.utf8)
    }

    func call(_ method: String, _ path: String, body: Data? = nil) async throws -> Http.Response {
        try await Http.request(
            method, "\(Self.apiBase)/repositories/\(scope)\(path)",
            headers: ["Authorization": "Bearer \(pat)"], body: body, timeout: 60)
    }
}
