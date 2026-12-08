import Foundation

// MARK: - Kinhin Relay runner

extension RunnerBootstrap {
    /// Where a Relay runner records its process and exit status inside the
    /// guest (or on the host): `$HOME/.kinhin-relay/<runner>.pid|.exit`. Runner
    /// names are unique instance ids, so the host's shared home is safe too.
    static let relayStateDirectory = "$HOME/.kinhin-relay"

    /// Starts one GitHub runner from a JIT config Kinhin Relay pushed.
    ///
    /// The config is written to a `umask 077` file that the background job reads
    /// once and deletes, so it never sits in the job's environment; the runner
    /// records its pid and, when `run.sh` returns, its exit status, which
    /// `relayRunnerProbeScript` reads to tell the engine the job is over.
    ///
    /// - Parameters:
    ///   - agentDirectory: where the runner runs; copied from `template` when it has no `run.sh` yet.
    ///   - allowRoot: containers run as root, which the runner refuses unless allowed.
    static func relayRunnerScript(
        encodedJitConfig: String, name: String, agentDirectory: String, template: String?, allowRoot: Bool
    ) -> String {
        let state = relayStateDirectory
        let copy =
            template.map { template in
                """
                if [ ! -x "$agent_dir/run.sh" ]; then
                  mkdir -p "$agent_dir"
                  cp -a \(guestPathWord(template + "/.")) "$agent_dir/"
                fi

                """
            } ?? ""
        return """
            set -euo pipefail
            agent_dir=\(guestPathWord(agentDirectory))
            \(copy)state="\(state)"
            mkdir -p "$state"
            chmod 700 "$state"
            rm -f "$state"/\(shellQuote(name)).exit "$state"/\(shellQuote(name)).pid
            config_file="$state"/\(shellQuote(name)).jit
            (umask 077; printf '%s' \(shellQuote(encodedJitConfig)) > "$config_file")
            cd "$agent_dir"
            \(allowRoot ? "export RUNNER_ALLOW_RUNASROOT=1\n" : "")# The runner reads its one-job JIT config once; the file is gone before the job's first step.
            nohup sh -c 'cfg=$(cat "$1"); rm -f "$1"; ./run.sh --jitconfig "$cfg"; echo $? > "$2"' \\
              kinhin-relay "$config_file" "$state"/\(shellQuote(name)).exit > run.log 2>&1 &
            runner_pid=$!
            echo "$runner_pid" > "$state"/\(shellQuote(name)).pid
            # A runner that dies at once (a bad or already-used config) fails registration with its own output.
            sleep 2
            if ! kill -0 "$runner_pid" 2>/dev/null; then
              echo "runner exited immediately:"
              tail -n 20 run.log
              exit 1
            fi
            echo "runner started"
            """
    }

    /// Prints `running`, `exited <status>` or `gone` (the process vanished
    /// without recording a status: the instance restarted or it was killed).
    static func relayRunnerProbeScript(name: String) -> String {
        let state = relayStateDirectory
        let base = "\"$state\"/\(shellQuote(name))"
        return """
            state="\(state)"
            if [ -f \(base).exit ]; then
              echo "exited $(cat \(base).exit)"
            elif [ -f \(base).pid ] && kill -0 "$(cat \(base).pid)" 2>/dev/null; then
              echo running
            else
              echo gone
            fi
            """
    }

    /// What a probe printed.
    enum RelayRunnerState: Equatable {
        case running
        case exited(status: Int?)
        case gone

        init?(probeOutput: String) {
            let line =
                probeOutput.split(whereSeparator: \.isNewline).last.map(String.init)?
                .trimmingCharacters(in: .whitespaces) ?? ""
            if line == "running" {
                self = .running
            } else if line == "gone" {
                self = .gone
            } else if line.hasPrefix("exited") {
                self = .exited(status: Int(line.dropFirst("exited".count).trimmingCharacters(in: .whitespaces)))
            } else {
                return nil
            }
        }
    }
}
