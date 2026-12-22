import Foundation

struct GitLabDescriptor: ForgeDescriptor {
    let id: ForgeID = .gitlab
    let displayName = "GitLab"
    let isSelfHosted = true
    let scopeHint = "a GitLab project or group path (e.g. 'group/project')"
    var agent: RunnerAgentSpec { .gitlab }

    func isValidScope(_ scope: String) -> Bool { GitLabCredentials.isValidScope(scope) }

    /// GitLab paths nest; only a project path (group/project) names one project,
    /// and it is indistinguishable from a subgroup, so require two or more segments. The engine refuses host runners
    /// once the server says the path is a group (`GitLabForge.coversManyRepositories`).
    func isSingleRepositoryScope(_ scope: String) -> Bool { scope.split(separator: "/").count >= 2 }

    func parseAccount(_ entry: ConfigLoader.AccountEntry) throws -> AccountConfig {
        try ConfigLoader.parseGitLabAccount(entry)
    }

    func registrationScript(for guest: RegistrationGuest, _ request: RegistrationRequest) throws -> String {
        let forge = request.forge
        // Only the single-runner script of a VM or container revokes the token; `strict` never asks for another one.
        // The host runs no `strict` job.
        var revokeBeforeJob = request.route.isolation.mode == .strict
        if case .host = guest { revokeBeforeJob = false }
        if revokeBeforeJob, request.runnerCount > 1 || request.route.runnerSandbox {
            throw EngineError.registrationFailed(
                vm: request.name, stderr: "a strict GitLab instance runs one unsandboxed runner")
        }
        if request.route.runnerSandbox,
            let template = guest.sandboxTemplate(
                vm: "\"$HOME/gitlab-runner/gitlab-runner\"", container: "/opt/gitlab-runner/gitlab-runner")
        {
            return RunnerBootstrap.sandboxedGitLabScript(
                instance: forge.registrationURL(),
                runners: try RunnerBootstrap.gitlabRunners(
                    name: request.name, runnerCount: request.runnerCount, tokens: request.runnerTokens),
                binary: template)
        }
        switch guest {
        case .tartVM:
            return try sharedGuestScript(
                request, installedBinary: "~/gitlab-runner/gitlab-runner",
                binary: "\"$HOME/gitlab-runner/gitlab-runner\"", baseDir: "\"$HOME/gitlab-runner\"")
        case .linuxContainer:
            return try sharedGuestScript(
                request, installedBinary: "/opt/gitlab-runner/gitlab-runner",
                binary: "/opt/gitlab-runner/gitlab-runner", baseDir: "/opt/gitlab-runner")
        case .host(let host):
            return try host.gitlabRegistrationScript(
                forge: forge, runnerTokens: request.runnerTokens, name: request.name,
                runnerCount: request.runnerCount)
        }
    }

    /// The script of a Tart VM or Linux container: one Unix user per runner when the guest runs several.
    /// `installedBinary` is the baked binary's guest path; `binary` and `baseDir` are the shell words of the
    /// single-runner script.
    private func sharedGuestScript(
        _ request: RegistrationRequest, installedBinary: String, binary: String, baseDir: String
    ) throws -> String {
        let instance = request.forge.registrationURL()
        let runners = try RunnerBootstrap.gitlabRunners(
            name: request.name, runnerCount: request.runnerCount, tokens: request.runnerTokens)
        guard request.runnerCount > 1 else {
            return RunnerBootstrap.gitlabRegistrationScript(
                instance: instance, runners: runners, binary: binary, baseDir: baseDir,
                revokeBeforeJob: request.route.isolation.mode == .strict)
        }
        return RunnerBootstrap.isolatedGitLabRegistrationScript(
            instance: instance, runners: runners, installedBinary: installedBinary,
            runnerUserSudo: request.route.runnerUserSudo)
    }

    func makeForge(_ build: ForgeBuild) async throws -> any Forge {
        let account = build.account
        return try await GitLabForge.make(
            credentials: GitLabCredentials(
                token: build.token, scope: account.scope, instance: account.instance,
                allowInsecureHTTP: account.allowInsecureHTTP ?? false),
            labels: account.labels ?? build.fleetLabels,
            poolLabels: build.poolLabels,
            account: account.name
        )
    }

    func makeAdmin(account: AccountConfig, token: String) -> any ForgeAdmin {
        ClosureForgeAdmin(
            check: {
                await TokenHealthCheck.gitlab(
                    token: token, scope: account.scope, instance: account.instance,
                    allowInsecureHTTP: account.allowInsecureHTTP ?? false)
            },
            scopes: {
                try await GitLabClient(
                    credentials: GitLabCredentials(
                        token: token, scope: "", instance: account.instance,
                        allowInsecureHTTP: account.allowInsecureHTTP ?? false)
                ).listRepositories()
            },
            paths: { repository, ref in
                try await GitLabClient(
                    credentials: GitLabCredentials(
                        token: token, scope: "", instance: account.instance,
                        allowInsecureHTTP: account.allowInsecureHTTP ?? false)
                ).repositoryPaths(repository: repository, ref: ref)
            },
            file: { repository, ref, path in
                try await GitLabClient(
                    credentials: GitLabCredentials(
                        token: token, scope: "", instance: account.instance,
                        allowInsecureHTTP: account.allowInsecureHTTP ?? false)
                ).repositoryFile(repository: repository, ref: ref, path: path)
            })
    }
}

// MARK: - Runner agent

extension RunnerAgentSpec {
    /// The gitlab-runner binary.
    static let gitlab = RunnerAgentSpec(
        key: "gitlab", forges: [.gitlab], order: 2, credential: "GitLab token", artifact: "gitlab-runner",
        version: { $0.gitlab },
        feed: ReleaseFeed(
            name: "GitLab",
            url: ReleaseFeed.literal(
                "https://gitlab.com/api/v4/projects/gitlab-org%2Fgitlab-runner/releases/permalink/latest"),
            excludesDashes: true),
        bake: Bake(
            macOS: { RunnerBootstrap.gitlabRunnerInstallScript(version: $0.gitlab) },
            tartLinux: { RunnerBootstrap.tartLinuxGitLabRunnerInstallScript(version: $0.gitlab) },
            container: { versions, platform in
                RunnerBootstrap.linuxGitLabRunnerInstallScript(
                    version: versions.gitlab, arch: platform.gitlabRunnerArch)
            }),
        host: HostAgentSpec(
            required: false, installedPath: "gitlab-runner", mustBeExecutable: true, missingWhat: "gitlab-runner",
            missingLocation: "", summaryName: "gitlab-runner",
            stop: { await $0.stopGitLabRunners(id: $1) },
            installScript: { versions, arm64, _ in
                """
                \(RunnerBootstrap.gitlabRunnerDownloadScript(version: versions.gitlab, platform: arm64 ? "darwin-arm64" : "darwin-amd64", file: "gitlab-runner"))
                chmod +x gitlab-runner
                """
            }))
}
