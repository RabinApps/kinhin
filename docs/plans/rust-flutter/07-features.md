# 07 Features: tasks, setup, telemetry and the long tail

> **Phase:** P3 · **Status:** In progress: every area is built in Rust but `video record`; tries on real machines are [open](rust-open-work.md#5-wave-3-features-config-and-commands) · **Blocked by:** 06 · **Blocks:** 12 · **Gate:** feeds G5
> **Primary sources:** `Sources/KinhinKit/Tasks/` (5.6k), `Setup/` (4.1k), `Benchmarks/` (3.2k), `Video/` (2.7k), `Telemetry/` (2.3k), `Mobile/` (2.3k), `Workflow/` (1.1k), `Cache/` (0.5k), `Alerting/` (0.4k), `Fleet/Healing/` advisors
> **Destination:** `kinhin-features` (one module per area)

## Goal
Port every remaining engine feature, in an order that unblocks cutover first.

**Non-goals:** new features; changing metric names or CLI output.

## Keep / replace
| Swift | Fate | Notes |
|---|---|---|
| `Tasks/` (cron, executors, secrets, analysis, checks) | Replace | Secrets via `CredentialStore`; sandbox executors call the helper on macOS |
| `Setup/` (doctor, status, reset, installers) | Replace | Platform-neutral wording lands with 13 and 14 |
| `Telemetry/` OTel | Replace | Metric and span names kept as documented in `docs/telemetry/` |
| `Alerting/`, `Cache/` | Replace | |
| `Benchmarks/`, `Workflow/` | Replace | Workflow test runs through the engine |
| `Mobile/` | Replace; `templates/` and embedded templates kept | `scripts/mobile-templates-embed.py` replaced with a build step |
| `Video/` | Replace; `video/` pipeline kept | |
| Healing advisors (Ollama, Foundation Models) | Replace Ollama; Foundation Models is Apple-only and stays, as a helper call ([parity](parity.md#3-work-that-no-package-had)) | Same decisions as Swift |

## Interfaces and contracts
RPC methods `bench_*`, `healing_*`, `telemetry_status`; task definitions in `config.yaml`; telemetry names; task run directories and logs.

## Work breakdown
1. Tasks: cron, definitions, host executor, run directory. Exit: schedule and run outputs equal Swift. Test: ported task tests.
2. Tasks: sandbox executors through the helper; secrets. Exit: sandboxed task runs on macOS. Test: sandbox e2e.
3. Setup: doctor and setup status. Exit: reports equal Swift on fixtures. Test: doctor golden reports.
4. Telemetry and alerting. Exit: emitted metric and span names equal Swift. Test: OTel capture test.
5. Cache and workflow test. Exit: parity on fixtures. Test: ported suites. The workflow test is done, in Docker and not on the machine itself ([what differs](../../workflow-testing.md#kinhin-in-rust)).
6. Healing advisors. Exit: decisions equal Swift on recorded prompts (Ollama); Foundation Models decision implemented. Test: advisor tests.
7. Benchmarks, mobile, video. Exit: each CLI entry produces the same artifacts. Test: `mobile-e2e.sh`, `video-check.sh`. Benchmarks are done ([what differs](../../benchmarks.md#kinhin-in-rust)). Video is done but for `record` ([what differs](../../videos-for-your-project.md#kinhin-in-rust)), and was not run with the real image yet. Mobile is done: its templates are files of the crate, and tests compare them with the Swift source and with what Swift wrote into `examples/` ([what differs](../../mobile-fastlane.md#kinhin-in-rust)).

### What exists

The Rust daemon answers `doctor` over the RPC, see [rpc-protocol.md](../../rpc-protocol.md#4-methods). It checks the machine, the config, the
tokens, Docker, Tart and Apple's `container` with their images, the folders of the config, the capacity, the free disk and what the images take. It also says when a pool can never have room for one
instance, which Swift says of Apple containers only. It names in `notChecked` what it does not check. The code is in `kinhin-daemon`,
because this crate may not know the types of the wire. The text of a token's first characters, which Swift shows, is left out. `kinhin doctor`
prints the same without a daemon.

[Alerts](../../alerts.md) work: `alerts` in this crate finds what is new and posts it, and `kinhin-daemon` runs it for the daemon and for a fleet in the
terminal. What differs from Swift:

- A fleet that cannot start is told again after the cooldown, and so is its end. Swift tells it once.
- A token is read for every message, so a new one needs no restart. The same reason for a failure is logged once.
- Without an engine that was built once, such as with no token at all, no webhook is told.
- `kinhin alerts test` tries the webhooks, and `kinhin alerts set-token` or `credential_set` over the RPC stores a token.

### Telemetry in Rust

[Telemetry](../../telemetry.md) works, with the names and attributes of Swift; a test compares them with the Swift source. It is off by default. The
names and the calls are in `kinhin-core`, the measuring in `kinhin-fleet`, and the export in `telemetry` of this crate. The engine only
writes to memory, so a slow collector never holds it up. `telemetry_status` answers, and `kinhin telemetry` prints the same. What differs from Swift:

- `telemetry.sdk.name` is `kinhin` and `telemetry.sdk.language` is `rust`, because no OpenTelemetry SDK is used. `os.type` is the real system.
- Every job of an instance is counted and traced. Further jobs get a span named `job`.
- A changed `telemetry:` applies without a new engine.
- With `persist`, the queue has files of its own in `telemetry-queue/`. What the other version left there is not sent.
- Attributes of metrics and spans are redacted, as the log is. A metric has at most 2000 series; the rest are added up in one with `otel.metric.overflow`.
- The gauges are shown once more when the engine ends, so no fleet looks alive after a stop.
- Not emitted, because the feature does not exist here yet: the size and pruning of the cache, the disk of a runner, and container pools.

### Healing in Rust

The decisions are in `kinhin-plan`, the loop and the repairs in `kinhin-fleet`, Ollama in `kinhin-features`, and the setup checks in
`kinhin-daemon`. `healing_status`, `healing_approve` and `healing_dismiss` work, and both engines read each other's `healing.json`.

| Repair | In Rust |
|---|---|
| Re-attach an account, reclaim idle instances, install the agent of host mode | Works. The last one needs a yes |
| Recycle an instance that is gone | The sweep does it, healing records it |
| Tokens, Docker images, stuck instances | Shown to the user, as in Swift |
| Remove unused Docker images | Not available as a repair. `kinhin image prune` does it |
| A newer version of what the Docker image is made from | Makes the image again once the user agrees, with `image_updates.mode: approve` |
| Prune the cache of Tart, and that of toolchains | Works, on a Mac with Tart VMs. The second one needs a project with `share_cache` |
| Install Docker, everything else for Tart and Apple container | Not available. An event says so when it would have been the repair |

- The pressure on CPU and memory is not measured, so it is no signal.
- Apple's on-device model needs the Swift helper. Until then `healing.ai: auto` means the rules alone.
- `kinhin heal`, `heal approve` and `heal dismiss` show the events and decide about them.

### Tasks in Rust

The code is in `crates/kinhin-features/src/tasks`, and what it needs of the daemon in `crates/kinhin-daemon/src/tasks`. The files in `state/tasks` are those of Swift, so either engine goes on with
what the other left.

The daemon saves and previews tasks (`task_save`, `task_preview`), see [rpc-protocol.md](../../rpc-protocol.md#saving-a-task).
A client that sends the `revision` it read with `task_list` or `task_detail` gets `outcome: conflict` from `task_save` when the file
was changed since, and nothing is saved. Without the field a save works as before.

`task_analyze` proposes a task for a file or folder, and `task_check` starts a run that looks for the tools in the same sandbox as the
task. `task_check_report` has the result, which the daemon keeps in memory only. The commands are `kinhin task analyze` and
`kinhin task check`. Only the templates are missing.

**Not ported.** A task that asks for one of these is recorded as failed with the name of what is missing. It never runs with less protection:

- Tart VMs, Apple containers, the sandbox on a Mac and the sandbox user;
- on Windows, `isolation: strict` with Docker.

**What differs from Swift:**

- A run that waits for room in Docker says so (`waitingFor`), and its log says that the firewall image is being built. In Swift both look like a run that does nothing.
- What will run is written down before it starts. A daemon that is killed in between does not start it twice.
- When the clock is set back by a lot, the next run is worked out anew. In Swift it stays where it was, perhaps years ahead.
- Before a sandboxed task starts, a script looks from the inside whether its sandbox holds: namespaces, privileges, the
  filter for system calls, and closed files. If not, nothing of the task runs, and its secrets are not written.
- After a crash the whole folder of a sandboxed run goes, not only its secrets: its script can hold some too.
- A command that reads its standard input finds it empty. In Swift it swallows the rest of the script.
- Processes that left the group of the script are stopped too, after a cancel or a timeout.
- The time that the machine sleeps counts towards the timeout.
- A daemon that ends stops its runs and records them as cancelled. In Swift they are found later, as interrupted.
- The analyzer never runs git, since the settings of a repository can name programs. It reads `.git/config` itself, takes logins out
  of the address, follows no link in the folder, and stops at 500 files and 16 MiB. Swift runs git and keeps the login.
- A script that no shell can read, such as one in Python, comes with a warning. Swift puts it into `run` without one.
- In a check, only what is printed before the task's own script starts counts as a tool. In Swift the script can overrule it.

**Room on the machine.** The fleet and the tasks share one list of instances, in `state/instances`. Whoever asks first gets the next room, and the fleet gives up one idle instance for a task that waits
(`crates/kinhin-fleet/src/slots.rs`). A busy instance ends its job first.

## Test migration
Matching `KinhinKitTests` groups per area; golden doctor and telemetry corpora are new.

## Shadow, cutover and rollback
Per feature behind the same engine flag; features not yet ported fall back to the Swift engine only while Swift is still default, so every feature must be done before G5. Rollback: flag.

## Risks
| Risk | Mitigation |
|---|---|
| Long tail delays cutover | Order by user impact; `Video` and `Mobile` last. Nothing is cut: the first release has [the same features](parity.md) |
| Telemetry drift breaks dashboards | Name-parity test is a gate |

## Definition of done
- [ ] Every module has parity tests green on the OSes it supports.
- [x] Decision recorded for Foundation Models healing: a call to the helper, and the rules alone until it exists.
- [ ] Foundation Models healing works through the helper.
- [ ] No feature remains Swift-only except those on the helper list in [09](09-macos-helper.md).

**Open questions:** Whether `Video` and `Mobile` ship on Linux and Windows at G6 and G7 or stay macOS-only.
