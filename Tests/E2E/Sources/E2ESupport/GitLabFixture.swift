import Foundation

/// A throwaway GitLab CE server in a container (heavy: several GB, minutes to boot, about 4 GB of RAM), with the
/// root user, one project and one personal access token. Unlike Gitea, GitLab reports pending jobs without any
/// runner registered, so kinhin needs no floor.
public actor GitLabFixture: ForgeFixture {
    public nonisolated let kind = ForgeKind.gitlab
    public nonisolated let needsRunnerFloor = false

    // Pinned to a multi-arch tag: 17.x tags are amd64-only and crawl under emulation on Apple Silicon.
    private let image = E2E.flag("KINHIN_E2E_GITLAB_IMAGE") ?? "gitlab/gitlab-ce:18.4.2-ce.0"
    public nonisolated let containerName = "\(E2E.namePrefix)-gitlab-\(E2E.randomID())"
    private let port: Int
    private let host: String
    private var adminToken = ""
    private var projectID = 0
    private var workflowFileExists = false

    /// Give kinhin a second token holding only the scopes docs/forges/gitlab.md asks for, not `api`.
    private let leastPrivilege: Bool
    private var kinhinToken = ""

    public init(leastPrivilege: Bool = false) throws {
        self.leastPrivilege = leastPrivilege
        guard let address = E2E.forgeHost else { throw E2EError.unavailable("no LAN address for containers to reach") }
        host = address
        port = try E2E.freePort()
    }

    private nonisolated var base: String { "http://\(host):\(port)" }

    public var account: FleetConfig.Account {
        FleetConfig.Account(
            name: "gitlab", forge: "gitlab", scope: "root/demo", instance: base, allowInsecureHTTP: true)
    }

    public var token: String { leastPrivilege ? kinhinToken : adminToken }

    public func start() async throws {
        let omnibus = [
            "external_url '\(base)'", "gitlab_rails['initial_root_password']='E2e-pass-\(E2E.randomID())-x'",
            "puma['worker_processes']=0", "sidekiq['concurrency']=4", "prometheus_monitoring['enable']=false",
            "gitlab_rails['usage_ping_enabled']=false",
            "gitlab_rails['gitlab_default_projects_features_container_registry']=false",
        ].joined(separator: "; ")
        let started = try await Shell.run(
            "docker",
            [
                "run", "-d", "--name", containerName, "--shm-size", "256m",
            ] + E2E.publish(port, to: port) + ["-e", "GITLAB_OMNIBUS_CONFIG=\(omnibus)", image], timeout: 1800)
        guard started.ok else { throw E2EError.failed("could not start \(image): \(started.output)") }
        try await Http.waitUntilUp("http://localhost:\(port)/users/sign_in", timeout: 900)

        adminToken = try await mintToken("api, :create_runner, :manage_runner, :read_api", name: "e2e")
        if leastPrivilege {
            kinhinToken = try await mintToken("create_runner, :manage_runner, :read_api", name: "kinhin")
        }

        let project = try await call(
            "POST", "/projects",
            body: try Http.encode(["name": "demo", "initialize_with_readme": true, "visibility": "private"]))
        guard project.ok, let object = project.json as? [String: Any], let id = object["id"] as? Int else {
            throw E2EError.failed("project create failed: \(project.status) \(project.text)")
        }
        projectID = id
        let variable = try await call(
            "POST", "/projects/\(id)/variables", body: try Http.encode(["key": "E2E_TOKEN", "value": adminToken]))
        guard variable.ok else { throw E2EError.failed("CI variable failed: \(variable.status) \(variable.text)") }
    }

    private func mintToken(_ scopes: String, name: String) async throws -> String {
        let script =
            "t = User.find_by_username('root').personal_access_tokens.create!(scopes: [:\(scopes)], name: '\(name)', expires_at: 30.days.from_now); t.set_token('glpat-e2e' + SecureRandom.hex(10)); t.save!; puts 'TOKEN=' + t.token"
        let minted = try await Shell.run(
            "docker", ["exec", containerName, "gitlab-rails", "runner", script], timeout: 600)
        guard minted.ok, let line = minted.stdout.split(separator: "\n").first(where: { $0.hasPrefix("TOKEN=") }) else {
            throw E2EError.failed("could not mint a personal access token: \(minted.output.suffix(1500))")
        }
        return String(line.dropFirst("TOKEN=".count))
    }

    public func stop() async {
        _ = try? await Shell.run("docker", ["rm", "-f", "-v", containerName], timeout: 120)
    }

    public nonisolated func proofScript(extra: String) -> String {
        """
        set -e
        \(extra)
        BODY="$(uname -s) $(hostname) $(pwd) ${E2E_EXTRA:-}"
        curl -sf -X POST "$E2E_API/issues" -H "PRIVATE-TOKEN: $E2E_TOKEN" \\
          -H "Content-Type: application/json" \\
          -d "{\\"title\\":\\"proof-$E2E_NONCE\\",\\"description\\":\\"$BODY\\"}"
        """
    }

    public func pushWorkflow(name: String, labels: [String], nonce: String, script: String) async throws {
        let indented = script.split(separator: "\n", omittingEmptySubsequences: false)
            .map { "      \($0)" }.joined(separator: "\n")
        // A pending job counts as demand only when every tag is one a pool advertises: the fleet labels plus the
        // pool's marker.
        let yaml = """
            prove:
              tags: [\(labels.joined(separator: ", "))]
              variables:
                E2E_NONCE: "\(nonce)"
                E2E_API: "\(base)/api/v4/projects/\(projectID)"
              script:
                - |
            \(indented)
            """
        try await pushPipeline(yaml, message: "workflow \(name) \(nonce)")
    }

    /// Commits `yaml` as `.gitlab-ci.yml`, which starts a pipeline.
    public func pushPipeline(_ yaml: String, message: String) async throws {
        let method = workflowFileExists ? "PUT" : "POST"
        let response = try await call(
            method, "/projects/\(projectID)/repository/files/.gitlab-ci.yml",
            body: try Http.encode(["branch": "main", "content": yaml, "commit_message": message]))
        guard response.ok else {
            throw E2EError.failed("pushing the pipeline failed: \(response.status) \(response.text)")
        }
        workflowFileExists = true
    }

    /// The project's API root as a job reaches it.
    public var projectAPI: String { "\(base)/api/v4/projects/\(projectID)" }

    /// A read of the project's API with the admin token (`/jobs`, `/jobs/1/trace`).
    public func projectGet(_ path: String) async throws -> Http.Response {
        try await call("GET", "/projects/\(projectID)\(path)")
    }

    /// A call to the runner API with only what a runner authentication token gives: no access token.
    public func runnerCall(_ path: String, token: String) async throws -> Http.Response {
        var body: [String: Any] = ["token": token]
        if path == "jobs/request" {
            body["info"] = ["name": "gitlab-runner", "version": "18.4.0", "executor": "shell", "features": [:]]
        }
        return try await Http.request(
            "POST", "http://localhost:\(port)/api/v4/\(path)", body: try Http.encode(body), timeout: 90)
    }

    /// The lines of GitLab's REST log (`api_json.log`) that mention `text`.
    public func apiLog(containing text: String) async -> [String] {
        let result = try? await Shell.run(
            "docker", ["exec", containerName, "grep", "-F", text, "/var/log/gitlab/gitlab-rails/api_json.log"],
            timeout: 60)
        return (result?.trimmedStdout ?? "").split(separator: "\n").map(String.init)
    }

    public func proof(nonce: String) async throws -> String? {
        let response = try await call("GET", "/projects/\(projectID)/issues?search=proof-\(nonce)")
        guard let issues = response.json as? [[String: Any]] else { return nil }
        for issue in issues where (issue["title"] as? String) == "proof-\(nonce)" {
            return issue["description"] as? String ?? ""
        }
        return nil
    }

    public func runStatuses() async throws -> [String] {
        let response = try await call("GET", "/projects/\(projectID)/pipelines")
        guard let pipelines = response.json as? [[String: Any]] else { return [] }
        return pipelines.compactMap { ($0["status"] as? String).map { $0 == "failed" ? "failure" : $0 } }
    }

    public func registeredRunners() async throws -> [String] {
        let response = try await call("GET", "/projects/\(projectID)/runners")
        guard let runners = response.json as? [[String: Any]] else { return [] }
        return runners.compactMap { $0["description"] as? String }
    }

    public func diagnostics() async -> String {
        let logs = try? await Shell.run("docker", ["logs", "--tail", "40", containerName], timeout: 30)
        return "[gitlab logs]\n\(logs?.output ?? "unavailable")"
    }

    private func call(_ method: String, _ path: String, body: Data? = nil) async throws -> Http.Response {
        try await Http.request(
            method, "http://localhost:\(port)/api/v4" + path, headers: ["PRIVATE-TOKEN": adminToken], body: body,
            timeout: 60)
    }
}
