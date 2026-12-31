import Foundation

// MARK: - Keeping a Gitea/Forgejo runner's credential from its job (strict containers)

/// In a `strict` container the job is root but has no `CAP_SYS_PTRACE`, so a process that has made itself non-dumpable
/// is out of its reach: the job cannot read that process's memory or environment. Under `strict` kinhin therefore keeps
/// a gitea-runner's credential (the token in `.runner`) from the job it runs, which lets a server too old to limit a
/// runner to one job (Gitea before 1.24, Forgejo before 15) serve `strict` jobs in containers:
///
/// - The container bake builds gitea-runner from its release tag with one added file, `kinhinNoDumpSource`, which
///   calls `prctl(PR_SET_DUMPABLE, 0)` before `main`. The release binaries are static Go programs, so nothing outside
///   the process can do this for them: `exec` makes a process dumpable again, and Docker's `no-new-privileges` stops
///   the capability trick that would undo that.
/// - `.runner` never stays on disk while a job could run: the script reads it after `register`, removes it, and hands
///   it to the daemon once through a FIFO at the same path. A directory then takes that path, so a daemon that tried to
///   write its credential back fails instead.
/// - The daemon runs with `--once`, so it takes one job even when an old server ignores `--ephemeral`.
/// - Before the handover the script checks that the daemon's environment cannot be read. On an old server a readable
///   daemon (an image baked by an earlier kinhin) stops the instance before it takes a job.
/// - The handover is the script's last step. The script's own shell holds the tokens and is as readable to a job as it
///   is to itself, so it exits before the daemon has even declared itself to the server.
///
/// Tart VMs do not get this: their job can become root with every capability. The engine refuses an old server's
/// `strict` jobs there and on the host (`StrictRefusal.oneJobServerInVM`).
extension RunnerBootstrap {
    /// The Go toolchain that builds gitea-runner in a container bake. `GOTOOLCHAIN=auto` fetches a newer one through the
    /// Go module proxy, checked against the checksum database, when a release's `go.mod` asks for it.
    static let giteaRunnerBuildGo = "1.27.5"

    /// The commit each known gitea-runner release tag names. The bake refuses a clone of one of these tags at any other
    /// commit; a newer release, which `RunnerVersionResolver` may pick, is trusted by its tag over TLS, as the release
    /// binary and its published digest are.
    static let giteaRunnerCommits = ["3.5.0": "699a97fc8cbd58e1381717710a7431aac70893a3"]

    /// Added to gitea-runner's `main` package: the process makes itself non-dumpable before it reads its credential.
    static let kinhinNoDumpSource = """
        //go:build linux

        package main

        import "golang.org/x/sys/unix"

        // Added by kinhin: a job of this runner runs as the same user, without CAP_SYS_PTRACE, and must not read the
        // runner's memory, where its credential is.
        func init() {
        \tif err := unix.Prctl(unix.PR_SET_DUMPABLE, 0, 0, 0, 0); err != nil {
        \t\tpanic("kinhin: cannot make gitea-runner non-dumpable: " + err.Error())
        \t}
        }

        """

    /// The file beside the binary that says kinhin built it non-dumpable, at this release.
    static func giteaNoDumpMarker(version: String) -> String { ".kinhin-nodump-v\(version)" }

    /// What the script writes to stderr when an old server's runner could read its own credential.
    static let giteaReadableRunnerNote =
        "kinhin: isolation: strict starts no runner here: this server ignores --ephemeral, and the job could read the "
        + "runner's credential from its memory because this image's gitea-runner was not built by this kinhin; run "
        + "kinhin image prepare again, upgrade the server (Gitea 1.24+, Forgejo 15+) or set isolation: shared"

    /// Builds the Gitea runner into a Linux container image (Apple container, or Docker), non-dumpable
    /// (`kinhinNoDumpSource`). Go comes from go.dev's downloads, checked against its published digest; the build keeps
    /// Go, the module cache and the build cache in the toolchain cache when the bake mounts it, and removes them
    /// otherwise, so the image holds only the binary.
    static func linuxGiteaRunnerInstallScript(version: String, arch: String = "arm64") -> String {
        let go = giteaRunnerBuildGo
        let goURL = "https://dl.google.com/go/go\(go).linux-\(arch).tar.gz"
        let marker = "/opt/gitea-runner/\(giteaNoDumpMarker(version: version))"
        let ldflags = "-s -w -X gitea.com/gitea/runner/internal/pkg/ver.version=v\(version)"
        let download = verifiedDownloadScript(
            url: goURL, file: "go.tar.gz",
            expectedDigestCommand:
                "curl --proto-redir '=https' --tlsv1.2 -fsSL \(ShellWord.singleQuoted(goURL + ".sha256"))")
        let commitCheck =
            giteaRunnerCommits[version].map { commit in
                """
                  if [ "$(git -C "$kinhin_src" rev-parse HEAD)" != \(ShellWord.singleQuoted(commit)) ]; then
                    echo "error: gitea-runner v\(version) is not at commit \(commit); refusing to build it" >&2
                    exit 1
                  fi

                """
            } ?? ""
        return """
            set -euo pipefail
            \(linuxPrerequisitesScript(tools: [("curl", "curl"), ("git", "git")]))
            if [ ! -x /opt/gitea-runner/gitea-runner ] || [ ! -f \(ShellWord.singleQuoted(marker)) ]; then
              mkdir -p /opt/gitea-runner
              cd /opt/gitea-runner
              rm -f gitea-runner .kinhin-nodump-v*
              kinhin_cache=\(ToolchainCacheMount.linuxGuestPath)/gitea-runner-build
              kinhin_temporary=""
              if ! mkdir -p "$kinhin_cache" 2>/dev/null || [ ! -w "$kinhin_cache" ]; then
                kinhin_cache="$(mktemp -d)"
                kinhin_temporary="$kinhin_cache"
              fi
              kinhin_go="$kinhin_cache/go-\(go)-\(arch)"
              if [ ! -x "$kinhin_go/bin/go" ]; then
                \(download.replacingOccurrences(of: "\n", with: "\n    "))
                rm -rf "$kinhin_go"
                mkdir -p "$kinhin_go"
                tar xzf go.tar.gz -C "$kinhin_go" --strip-components 1
                rm go.tar.gz
              fi
              kinhin_src="$(mktemp -d)"
              git -c advice.detachedHead=false clone --quiet --depth 1 --branch \(ShellWord.singleQuoted("v" + version)) \\
                https://gitea.com/gitea/runner.git "$kinhin_src"
            \(commitCheck)  cat > "$kinhin_src/kinhin_nodump_linux.go" <<'KINHIN_GO'
            \(kinhinNoDumpSource)KINHIN_GO
              (cd "$kinhin_src" && GOTOOLCHAIN=auto GOFLAGS=-mod=readonly CGO_ENABLED=0 \\
                GOPATH="$kinhin_cache/gopath" GOMODCACHE="$kinhin_cache/mod" GOCACHE="$kinhin_cache/build" \\
                "$kinhin_go/bin/go" build -trimpath -ldflags \(ShellWord.singleQuoted(ldflags)) -o /opt/gitea-runner/gitea-runner .)
              rm -rf "$kinhin_src"
              if [ -n "$kinhin_temporary" ]; then
                chmod -R u+w "$kinhin_temporary"
                rm -rf "$kinhin_temporary"
              fi
              /opt/gitea-runner/gitea-runner --version
              touch \(ShellWord.singleQuoted(marker))
            fi
            echo "linux gitea-runner v\(version) installed (built by kinhin, non-dumpable)"
            """
    }

    /// `label` as gitea-runner's daemon writes it back (`labels.Parse` then `ToStrings`): a label with no schema runs
    /// on the host. Registering it in that form keeps the daemon from rewriting `.runner` with its credential.
    static func giteaCanonicalLabel(_ label: String) -> String {
        label.contains(":") ? label : label + ":host"
    }

    /// Starts the daemon in the current `run-N` directory and hands it `.runner` (see the type's note). Must end the
    /// registration script: a job may start as soon as it has run.
    static func giteaHiddenStartScript(agentDirectory: String) -> String {
        """
        # isolation: strict keeps this runner's credential from its job (RunnerBootstrap+GiteaCredential.swift).
        kinhin_reg="$(cat .runner)"
        rm -f .runner
        mkfifo -m 600 .runner
        nohup "\(agentDirectory)/gitea-runner" daemon --once --config config.yaml > daemon.log 2>&1 < /dev/null &
        kinhin_daemon=$!
        kinhin_waited=0
        while kill -0 "$kinhin_daemon" 2>/dev/null && cat "/proc/$kinhin_daemon/environ" >/dev/null 2>&1 \\
          && [ "$kinhin_waited" -lt 100 ]; do
          sleep 0.1
          kinhin_waited=$((kinhin_waited + 1))
        done
        if ! kill -0 "$kinhin_daemon" 2>/dev/null; then
          rm -f .runner
          echo "kinhin: gitea-runner exited during start-up:" >&2
          tail -n 20 daemon.log >&2 || true
          exit 1
        fi
        if cat "/proc/$kinhin_daemon/environ" >/dev/null 2>&1; then
          if [ "$kinhin_one_job_fallback" = 1 ]; then
            kill -9 "$kinhin_daemon" 2>/dev/null || true
            rm -f .runner
            echo \(ShellWord.singleQuoted(giteaReadableRunnerNote)) >&2
            exit 1
          fi
          echo "kinhin: warning: this image's gitea-runner is readable by its job; run kinhin image prepare again" >&2
        fi
        # The last step: a job may start once the daemon has its registration.
        ( printf '%s' "$kinhin_reg" > .runner ) &
        kinhin_feed=$!
        unset kinhin_reg
        kinhin_waited=0
        while kill -0 "$kinhin_feed" 2>/dev/null; do
          if [ "$kinhin_waited" -ge 600 ] || ! kill -0 "$kinhin_daemon" 2>/dev/null; then
            kill "$kinhin_feed" 2>/dev/null || true
            kill -9 "$kinhin_daemon" 2>/dev/null || true
            rm -f .runner
            echo "kinhin: gitea-runner did not read its registration:" >&2
            tail -n 20 daemon.log >&2 || true
            exit 1
          fi
          sleep 0.1
          kinhin_waited=$((kinhin_waited + 1))
        done
        rm -f .runner
        mkdir -m 000 .runner
        """
    }
}
