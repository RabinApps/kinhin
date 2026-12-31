import Foundation

// MARK: - Registration bodies for per-runner Unix users

/// The isolated registration scripts for a guest with several runners: GitHub classic, GitHub JIT (scale sets) and
/// Gitea/Forgejo. Each builds on the users, directories and secret files of `RunnerBootstrap+RunnerUser.swift`.
extension RunnerBootstrap {
    /// The registration and start blocks for an isolated GitHub runner set (classic registration, not JIT).
    /// Every user and directory is prepared first, then each runner registers as its own user, then all start.
    /// Runner N's `--work` is `workDirectory(N)`: absolute paths are created and handed over, relative ones are
    /// inside the agent directory. The token reaches the runner user only through `<agentdir>/.kinhin-token`
    /// (`secretFileScript`), never in an argument of `kinhin_as`; the `sh -c` reads it from that file into
    /// `ACTIONS_RUNNER_INPUT_TOKEN`, which `config.sh` reads in place of `--token` (the runner's `CommandSettings`
    /// takes every `ACTIONS_RUNNER_INPUT_<arg>` and removes it from its environment), so the token is in no argv.
    /// The file is removed after registration. A runner whose `config.sh` fails is skipped
    /// (`slotRegistrationScript`); a failure to prepare its user, directory or token file still stops the script.
    static func isolatedGitHubRegistrationBody(
        configureURL: String,
        token: String,
        labels: [String],
        ephemeral: Bool,
        name: String,
        runnerCount: Int,
        templateDirectory: String,
        directory: (Int) -> String,
        workDirectory: (Int) -> String,
        runnerUserSudo: Bool = false,
        sandbox: Bool = false
    ) -> String {
        let labelList = labels.joined(separator: ",")
        let ephemeralFlag = ephemeral ? "--ephemeral " : ""
        var setup = ""
        var registrations = ""
        var starts = ""
        for index in 1...runnerCount {
            let user = RunnerUser(index: index)
            let dir = directory(index)
            let work = workDirectory(index)
            let directorySetup = runnerDirectorySetupScript(
                user: user, directory: dir, template: templateDirectory,
                workDirectory: work.hasPrefix("/") ? work : nil, sudo: runnerUserSudo)
            setup += directorySetup + "\n\n"
            // A single runner (`runner_sandbox` isolates even one) keeps the bare name: the fleet looks for it.
            let runnerName = runnerCount == 1 ? name : "\(name)-r\(index)"
            // Both calls read the token from the file: `remove` leaves it for `register`, which removes it.
            let tokenFile = guestPathWord(dir + "/.kinhin-token")
            let remove =
                "ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$1\")\"; export ACTIONS_RUNNER_INPUT_TOKEN; "
                + "./config.sh remove >/dev/null 2>&1"
            let register =
                "ACTIONS_RUNNER_INPUT_TOKEN=\"$(cat \"$2\")\"; export ACTIONS_RUNNER_INPUT_TOKEN; "
                + "./config.sh --url \"$1\" --labels \"$3\" --name \"$4\" --unattended --replace "
                + "\(ephemeralFlag)--work \"$5\" >/dev/null; rc=$?; rm -f \"$2\"; exit $rc"
            registrations += """
                # Runner \(index) of \(runnerCount), as \(user.name).
                cd \(guestPathWord(dir))
                \(secretFileScript(value: token, path: tokenFile, user: user))
                if [ -f .runner ]; then
                  kinhin_as \(user.name) sh -c \(ShellWord.singleQuoted(remove)) sh \(tokenFile) >/dev/null 2>&1 || true
                fi
                \(slotRegistrationScript(
                    index: index, runnerName: runnerName,
                    register: """
                        kinhin_as \(user.name) sh -c \(ShellWord.singleQuoted(register)) sh \(ShellWord.singleQuoted(configureURL)) \(tokenFile) \\
                          \(ShellWord.singleQuoted(labelList)) \(ShellWord.singleQuoted(runnerName)) \(ShellWord.singleQuoted(work)) >/dev/null
                        """,
                    registered: credentialLockdownScript(user: user)))

                """
            starts += slotStartScript(
                index: index,
                start: """
                    cd \(guestPathWord(dir))
                    \(startCommand(sandbox)) \(user.name) sh -c 'trap "" HUP; ./run.sh > run-\(index).log 2>&1 </dev/null' \\
                      >/dev/null 2>&1 </dev/null &
                    """)
        }
        return """
            \(runnerUserPrelude)
            \(sandbox ? sandboxPrelude : "")

            # One Unix user per runner: its agent directory, _work and credentials are its own.
            \(setup)# Register every runner before any starts serving jobs.
            \(registrations)\(noSlotRegisteredScript(runnerCount: runnerCount))
            # Now the registered runners start serving jobs.
            runners_started=0
            \(starts)echo "$runners_started runners started"
            """
    }

    /// One isolated JIT runner: its Unix user, the directory it runs from and the config it starts with.
    struct IsolatedJitRunner {
        let user: RunnerUser
        let encodedJitConfig: String
        let directory: String
        let templateDirectory: String
        let workFolder: String?
        let pidFile: String?
        var runnerVersion: String? = nil
        var runnerUserSudo: Bool = false
        var sandbox: Bool = false
    }

    /// The JIT blocks for isolated runners, in one script. Every runner's directory is prepared before any runner
    /// starts, so a runner that already serves jobs cannot pre-create or change another runner's cache directory
    /// while that runner's setup is still pending. Each runner then starts with its encoded config in its own user.
    static func isolatedJitRunnersBlock(_ runners: [IsolatedJitRunner]) -> String {
        let setups = runners.map { runner in
            runnerDirectorySetupScript(
                user: runner.user, directory: runner.directory, template: runner.templateDirectory,
                workDirectory: runner.workFolder?.hasPrefix("/") == true ? runner.workFolder : nil,
                templateFallback: runner.runnerVersion.map {
                    runnerDownloadFallbackScript(version: $0, directory: runner.directory, index: runner.user.index)
                },
                sudo: runner.runnerUserSudo)
        }
        let starts = runners.map(isolatedJitStartScript)
        let sandbox = runners.contains(where: \.sandbox) ? "\n" + sandboxPrelude : ""
        return """
            set -euo pipefail
            \(runnerUserPrelude)\(sandbox)
            # Prepare every runner's directory before any runner starts.
            \(setups.joined(separator: "\n"))
            \(starts.joined(separator: "\n"))
            """
    }

    /// The JIT block for one isolated runner (see `isolatedJitRunnersBlock`).
    static func isolatedJitRunnerBlock(
        user: RunnerUser,
        encodedJitConfig: String,
        directory: String,
        templateDirectory: String,
        workFolder: String?,
        pidFile: String?,
        runnerVersion: String? = nil,
        runnerUserSudo: Bool = false
    ) -> String {
        isolatedJitRunnersBlock([
            IsolatedJitRunner(
                user: user, encodedJitConfig: encodedJitConfig, directory: directory,
                templateDirectory: templateDirectory, workFolder: workFolder, pidFile: pidFile,
                runnerVersion: runnerVersion, runnerUserSudo: runnerUserSudo)
        ])
    }

    /// Starts one isolated JIT runner as its user. The encoded config is written to `<agentdir>/.kinhin-jitconfig`
    /// (`secretFileScript`), then `run.sh` starts as that user through `jitConfigFileRunBody`, which reads the file
    /// into `ACTIONS_RUNNER_INPUT_JITCONFIG` and removes it before `exec`, so the file is gone before the job starts
    /// and the config is in no argv.
    private static func isolatedJitStartScript(_ runner: IsolatedJitRunner) -> String {
        let configFile = guestPathWord(runner.directory + "/" + jitConfigFileName)
        let inner = jitConfigFileRunBody
        let pidSetup =
            runner.pidFile.map {
                "mkdir -p \(ShellWord.singleQuoted(URL(fileURLWithPath: $0).deletingLastPathComponent().path)); echo $! > \(ShellWord.singleQuoted($0))"
            } ?? ""
        return """
            cd \(guestPathWord(runner.directory))
            \(secretFileScript(value: runner.encodedJitConfig, path: configFile, user: runner.user))
            # JIT runners are already registered by the scale-set API; config.sh does not take a JIT config.
            \(startCommand(runner.sandbox)) \(runner.user.name) sh -c \(ShellWord.singleQuoted(inner)) sh \(configFile) >/dev/null 2>&1 </dev/null &
            runner_pid=$!
            \(pidSetup)
            sleep 2
            if ! kill -0 "$runner_pid" 2>/dev/null; then
              echo "runner exited immediately:"
              kinhin_as \(runner.user.name) tail -n 20 run.log
              exit 1
            fi
            echo "runner started"
            """
    }

    /// The isolated Gitea/Forgejo runner set. The binary is copied to `/opt/gitea-runner` when it was baked elsewhere
    /// (a tart VM's `$HOME/gitea-runner`), so runner users can execute it. Each runner's `run-N` directory lives
    /// under `/opt/gitea-runner` and is handed to its user, with `config.yaml` (kinhin's content) and `joblogs`
    /// written first by that user, so the daemon's log directory is the one kinhin streams and no root write lands
    /// in a directory the runner user controls. Every runner registers before any daemon
    /// starts, as the GitHub body does: a started daemon already runs job code. `register` takes its token through
    /// `--token-file` (the runner user's own `<run-N>/.kinhin-token`), so no argv carries it.
    static func isolatedGiteaRegistrationBody(
        instance: String,
        token: String,
        labels: [String],
        name: String,
        runnerCount: Int,
        agentDirectory: String,
        runnerUserSudo: Bool = false,
        sandbox: Bool = false,
        ephemeral: Bool = false
    ) -> String {
        let base = "/opt/gitea-runner"
        let binary = "\(base)/gitea-runner"
        let labelList = labels.joined(separator: ",")
        // Written by the runner user into its own directory: a root `tee` there would follow a symlink it left.
        let writeStdin = "rm -f \"$1\" && cat > \"$1\""
        var copyBinary = ""
        if agentDirectory != base {
            copyBinary = """
                $kinhin_sudo mkdir -p \(base)
                $kinhin_sudo cp "\(agentDirectory)/gitea-runner" \(ShellWord.singleQuoted(binary))
                $kinhin_sudo chmod 0755 \(ShellWord.singleQuoted(binary))

                """
        }
        var blocks = ""
        var starts = ""
        for index in 1...max(1, runnerCount) {
            let user = RunnerUser(index: index)
            let dir = "\(base)/run-\(index)"
            let runnerName = runnerCount == 1 ? name : "\(name)-r\(index)"
            let setup = runnerDirectorySetupScript(user: user, directory: dir, template: nil, sudo: runnerUserSudo)
            // The token reaches `register` through `<run-N>/.kinhin-token`; the `sh -c` removes the file after it.
            let tokenFile = guestPathWord(dir + "/.kinhin-token")
            let ephemeralFlag = ephemeral ? "--ephemeral " : ""
            // An ephemeral register keeps its log, which says whether the server honoured the flag.
            let output = ephemeral ? "2>&1" : ">/dev/null"
            // `--token-file` (gitea/runner, in the pinned version) reads the token itself, so the argv holds the path.
            let register =
                "\"$1\" register --no-interactive \(ephemeralFlag)--instance \"$2\" --token-file \"$3\" "
                + "--labels \"$4\" --name \"$5\" \(output); rc=$?; rm -f \"$3\"; exit $rc"
            let registerCommand = giteaRegisterCommand(
                """
                kinhin_as \(user.name) sh -c \(ShellWord.singleQuoted(register)) sh \(ShellWord.singleQuoted(binary)) \(ShellWord.singleQuoted(instance)) \\
                    \(tokenFile) \(ShellWord.singleQuoted(labelList)) \(ShellWord.singleQuoted(runnerName))
                """, ephemeral: ephemeral)
            blocks += """
                # Gitea/Forgejo runner \(index) of \(runnerCount), as \(user.name).
                \(setup)
                kinhin_as \(user.name) mkdir -p \(ShellWord.singleQuoted(dir + "/joblogs"))
                printf 'log:\\n  job:\\n    dir: "%s/joblogs"\\n' \(ShellWord.singleQuoted(dir)) | kinhin_as \(user.name) sh -c \(ShellWord.singleQuoted(writeStdin)) sh \(ShellWord.singleQuoted(dir + "/config.yaml"))
                cd \(ShellWord.singleQuoted(dir))
                \(secretFileScript(value: token, path: tokenFile, user: user))
                $kinhin_sudo rm -f .runner
                \(registerCommand)
                \(credentialLockdownScript(user: user))

                """
            starts += """
                cd \(ShellWord.singleQuoted(dir))
                # Keep a copy of each task's log in joblogs/ as the job runs (the Gitea API has no log).
                \(startCommand(sandbox)) \(user.name) sh -c \(ShellWord.singleQuoted("trap '' HUP; \(binary) daemon --config config.yaml > daemon.log 2>&1 </dev/null")) \\
                    >/dev/null 2>&1 </dev/null &

                """
        }
        return """
            \(runnerUserPrelude)\(sandbox ? "\n" + sandboxPrelude : "")
            \(copyBinary)\(blocks)# All registered; now start serving jobs.
            \(starts)
            """
    }
}
