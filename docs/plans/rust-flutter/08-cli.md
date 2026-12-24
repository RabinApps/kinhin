# 08 CLI

> **Phase:** P4 · **Status:** Started · **Blocked by:** 06 · **Blocks:** 12 · **Gate:** G3
> **Primary sources:** `Sources/kinhin/` (10.2k; `Commands/*`, `MCP/`, `Spec/`), `scripts/golden/`, `Tests/KinhinCLITests/` (7.9k), `npm/`
> **Destination:** `kinhin-cli` (clap)

## Goal
A Rust `kinhin` binary with the same command tree, flags, output and exit codes as the Swift CLI.

**Non-goals:** new commands or renamed flags.

## Keep / replace
| Swift | Fate |
|---|---|
| `Commands/` (status, start, stop, pause, doctor, config, auth, task, image, runtimes, toolchains, queue pin, jobs, pipeline, heal, bench, telemetry, update, video, mobile, workflow, sandbox, reset, cleanup, issue, alerts, setup) | Replace |
| `CLIExit`, `ExitRule`, `Output`, `JSONOutput`, `StatusDocument`, `HelpText` | Replace; output formats kept |
| `Commands/MCP/`, `Spec/` | Replace |
| `scripts/golden/cli-help.txt` | Kept; the acceptance suite |
| `npm/` wrappers | Kept; ship the Rust binary |

## Interfaces and contracts
RPC for daemon-backed commands; in-process crate calls for offline commands (config, doctor, image). Shell completions and `--help` text identical. Exit codes unchanged.

## Work breakdown
1. Scaffold clap with the full command tree and `--help` generated to match goldens. Exit: help diff empty. Test: golden help diff.
2. Daemon-backed commands (status, start, stop, pause, resume, drain, queue, eta). Exit: JSON output equal. Test: contract plus golden JSON.
3. Config, auth and setup commands. Exit: identical output and exit codes. Test: ported CLI tests.
4. Task, image, runtimes, toolchains, jobs, pipeline commands. Exit: golden equal. Test: golden plus ported tests.
5. Heal, bench, telemetry, update, video, mobile, workflow, sandbox, reset, cleanup, issue, alerts. Exit: golden equal. Test: same.
6. MCP server mode and spec export. Exit: spec output equal. Test: spec golden.
7. Completions, error messages and interrupt handling (`InterruptBridge`). Exit: manual checklist plus `scripts/e2e.sh`. Test: e2e with the Rust CLI.

### What exists

`kinhin-rs` has `daemon`, `daemon install`, `daemon restart`, `daemon uninstall`, and the commands that control a fleet. A service has the same name
as Swift's, so installing one replaces the other. What differs from Swift:

- The service file is only readable by its user, and a variable that is not text is left out of it instead of dropping all of them.
- A debug build refuses to install itself because of how it was built, not because of its path.
- On Windows the three commands refuse with exit code 4 until [14](14-windows-host.md) brings the service.
- `status` does not say yet that the daemon has another version than the command.
- The systemd unit has `KillMode=process`, so that a restart of the service leaves the runners of [host mode](13-linux-host.md) alone.
- Of `setup` there is only `setup repair host-agent`. It installs Gitea's runner on every system; Swift's does that on macOS only.

## Test migration
`KinhinCLITests/*` ported; `scripts/golden` is the cross-implementation suite; the Swift CLI keeps running them until deleted.

## Shadow, cutover and rollback
Both binaries ship side by side (`kinhin` = Swift until G5, `kinhin-rs` for testing). Rollback: the Swift binary stays the default.

## Risks
| Risk | Mitigation |
|---|---|
| clap formats help and errors differently | Custom help templates; golden diffs are gating |
| Scripts depend on undocumented output | Golden coverage of `--json` and human output; changelog calls out any deviation |

## Definition of done
- [ ] Golden diff empty, all commands present.
- [ ] e2e green with the Rust CLI.
- [ ] npm wrapper launches the Rust binary on three OSes.

**Open questions:** Whether `kinhin-rs` is a hidden alias or only a build artifact during the dual period.
