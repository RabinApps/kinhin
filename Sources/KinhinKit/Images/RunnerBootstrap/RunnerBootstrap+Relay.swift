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
    ///   - cacheDirectory: the run's cache directory as the runner sees it (`RelayRepoCache`): its `tools.tar` is
    ///     restored into the runner's tool cache before the job, and `relayToolCacheSaveScript` writes the tool cache
    ///     back there. nil: no tool cache.
    static func relayRunnerScript(
        encodedJitConfig: String, name: String, agentDirectory: String, template: String?, allowRoot: Bool,
        cacheDirectory: String? = nil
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
            rm -f "$state"/\(ShellWord.singleQuoted(name)).exit "$state"/\(ShellWord.singleQuoted(name)).pid
            config_file="$state"/\(ShellWord.singleQuoted(name)).jit
            (umask 077; printf '%s' \(ShellWord.singleQuoted(encodedJitConfig)) > "$config_file")
            \(cacheDirectory.map { relayToolCacheRestore(name: name, cacheDirectory: $0) } ?? "")cd "$agent_dir"
            \(allowRoot ? "export RUNNER_ALLOW_RUNASROOT=1\n" : "")# The runner reads its one-job JIT config once; the file is gone before the job's first step.
            nohup sh -c 'cfg=$(cat "$1"); rm -f "$1"; ./run.sh --jitconfig "$cfg"; echo $? > "$2"' \\
              kinhin-relay "$config_file" "$state"/\(ShellWord.singleQuoted(name)).exit > run.log 2>&1 &
            runner_pid=$!
            echo "$runner_pid" > "$state"/\(ShellWord.singleQuoted(name)).pid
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

    /// Points the runner's tool cache (`RUNNER_TOOL_CACHE`, where `actions/setup-*` install) at the agent's
    /// `_work/_tool`, records that path for the save, and restores the repo's archive into it. A failed restore only
    /// costs the job its warm start.
    static func relayToolCacheRestore(name: String, cacheDirectory: String) -> String {
        """
        tool_cache="$agent_dir/_work/_tool"
        mkdir -p "$tool_cache"
        export RUNNER_TOOL_CACHE="$tool_cache"
        printf '%s' "$tool_cache" > "$state"/\(ShellWord.singleQuoted(name)).toolcache
        cache_dir=\(guestPathWord(cacheDirectory))
        if [ -f "$cache_dir/\(RelayRepoCache.archiveName)" ]; then
          if tar -xf "$cache_dir/\(RelayRepoCache.archiveName)" -C "$tool_cache"; then
            echo "restored the tool cache"
          else
            echo "the tool cache could not be restored; the job starts without it"
          fi
          rm -f "$cache_dir/\(RelayRepoCache.archiveName)"
        fi

        """
    }

    /// Writes the finished runner's tool cache to the run's cache directory as `save.tar` (through a partial file, so
    /// an interrupted write is never taken for an archive). Run after the runner exited, for a run that saves.
    static func relayToolCacheSaveScript(name: String, cacheDirectory: String) -> String {
        let state = relayStateDirectory
        return """
            state="\(state)"
            tool_cache="$(cat "$state"/\(ShellWord.singleQuoted(name)).toolcache 2>/dev/null)" || exit 0
            [ -d "$tool_cache" ] || exit 0
            cache_dir=\(guestPathWord(cacheDirectory))
            tar -cf "$cache_dir/\(RelayRepoCache.saveName).partial" -C "$tool_cache" . \\
              && mv "$cache_dir/\(RelayRepoCache.saveName).partial" "$cache_dir/\(RelayRepoCache.saveName)"
            """
    }

    /// Prints `running`, `exited <status>` or `gone` (the process vanished
    /// without recording a status: the instance restarted or it was killed).
    static func relayRunnerProbeScript(name: String) -> String {
        let state = relayStateDirectory
        let base = "\"$state\"/\(ShellWord.singleQuoted(name))"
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
