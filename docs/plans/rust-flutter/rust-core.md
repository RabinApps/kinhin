# Rust core: design

> **Status:** planned, 2026-12-24; the workspace ([02](02-workspace-harness.md)) is being built. This page is the design the sub-plans share: which crates exist, what each takes from Swift, the rules
> they all follow and how they are tested. Order and gates stay in the [README](README.md); steps stay in [02](02-workspace-harness.md) to
> [08](08-cli.md). Line counts are from `feat/rust-rewrite` at `fac7048b`.

## 1. What the Swift source says

The core to port is `Sources/KinhinKit` (98.2k lines) and `Sources/kinhin` (10.9k). Four findings change the plan:

| Finding | Evidence | What the plan does |
|---|---|---|
| Swift folders are not layers. Every large area uses the others, so one crate per folder does not compile | `Config` uses 30 references to `Images` types, 24 to `Runtimes`, 19 to `Setup`; `Forges` builds its scripts with `Images/RunnerBootstrap`; `Runtime.registrationScript` takes a `Forge` | A `kinhin-domain` crate holds the shared types and the two traits; see [section 2](#2-crates) |
| Two large parts had no owner: the outside runner (4.4k lines) and step environments (0.7k), which serve Bitbucket under `isolation: strict` | No sub-plan or appendix named them | New crate `kinhin-outside`, added to [05](05-runtimes-images.md) |
| The task sandbox is not Apple-only. On Linux it uses bubblewrap, so it cannot all move to the macOS helper | `Sandbox/SrtLauncher.swift`, `SandboxRequirements.swift` | Policy, launcher and the Linux side go to Rust; only the Apple calls stay in the helper ([09](09-macos-helper.md)) |
| The decision core is already pure | `ScalePlan.make(Input) -> ScalePlan`, 1.3k lines, no I/O; its only clock read is the default of `Input.now` | Its own crate, and the cut point for traces ([section 5](#5-traces-and-shadow-mode)) |

## 2. Crates

Dependencies point down only. CI fails on an edge that is not in this table (`cargo metadata` checked against a list).

| Layer | Crate | Takes from Swift | Depends on |
|---|---|---|---|
| 0 | `kinhin-schema` | Generated: RPC envelope and payloads, config document, from `docs/schema/*.json` | none |
| 0 | `kinhin-domain` | Types with no I/O: `RuntimeID`, `ForgeID`, `VMRecord`, `VMPhase`, `InstanceNaming`, `ForgeJob`, `PipelineDetail`, `KinhinConfig` and its sections, `IsolationPolicy`, `Capacity`, `HostFacts`, `LinuxPlatform`, `ToolchainCatalog` (1.1k), `StepPairings`, error categories. The `Runtime` and `Forge` traits | schema |
| 1 | `kinhin-plan` | Decisions: `ScalePlan*`, `RuntimeRouting`, `LabelMatch`, `ImageRouting`, `Placement/`, `PollCadence`, `SpawnBackoff`, `StrictRefusal`, reload policy (`restartRequired`), healing playbook and budget | domain |
| 1 | `kinhin-core` | `Core/`: paths, state files, locks, process runner, logging, redaction, SSH, self-update, `CredentialStore`; the `Telemetry` facade (no exporter) | domain |
| 2 | `kinhin-config` | `ConfigLoader/` (2.5k), `ConfigEditors/` (1.9k), migrator, templates, validation | core |
| 2 | `kinhin-bootstrap` | Script text only: `RunnerBootstrap/` (5.2k), `RunnerAgentSpec`, toolchain install scripts | domain |
| 3 | `kinhin-forges` | `Forges/` (12.6k), `Fleet/GitHubScaleSet/` | core, bootstrap |
| 3 | `kinhin-runtimes` | `Runtimes/` without the outside runner: Tart, Apple container, Docker, host, networks, guest firewall, `InstanceLedger` | core, bootstrap |
| 4 | `kinhin-images` | Preparers, bakers, inventory, `ProjectDetection/` (1.2k), `ProjectImages/` (0.9k) | runtimes, forges, config |
| 4 | `kinhin-outside` | `OutsideRunner/`, `StepEnvironment/`: the detached helper, its broker, sandbox, disk and shims | runtimes |
| 5 | `kinhin-fleet` | `FleetEngine*`, reconcile, lifecycle, adoption, `FleetStore`, status, the healing loop | plan, images, forges, runtimes, config |
| 6 | `kinhin-features` | Tasks, sandbox, setup, doctor, OTel backend, alerting, cache, benchmarks, workflow, mobile, video | fleet, outside, images |
| 7 | `kinhin-daemon` | `Fleet/RPC/` server and client, `Fleet/Daemon/` | features, outside |
| 8 | `kinhin-cli` | `Sources/kinhin`; the only binary | daemon |
| dev | `kinhin-testkit` | `Tests/KinhinTestSupport` fakes, fixture loaders, fault injection | domain, core |

Notes:

- **One binary.** `kinhin start` with no daemon runs the engine in its own process, and `kinhin daemon` is a subcommand, so the CLI links the engine.
  The same binary serves the hidden commands `__outside-runner`, `__outside-runner-relay`, `__outside-runner-exec`, `__host-runner`, and
  `__app-relay` for the [app on Windows](../../rpc-protocol.md#the-relay-of-the-app).
- **The traits sit in `kinhin-domain`** so `kinhin-forges` and `kinhin-runtimes` never depend on each other.
- **Fleet does not depend on features.** Where Swift's engine calls setup, cache, benchmarks or tasks, Rust takes a trait object at construction, as
  `HealingHostActions` and `FleetEngine.Dependencies` already do.
- **Small pure helpers move down.** `kinhin-config` needs a few functions that Swift keeps in upper areas: `ImageInventory.ociRunnableReference`,
  `ForgeHTTP.isLoopback`, `BuildkiteForge.split`, `BitbucketForge.platformMarker`, `WebhookSink.validate`, `FleetEngine.jobSlots`. They go to `kinhin-domain`.
- `outside` depends on `runtimes`; runtimes see it through the `OutsideRunning` trait.

## 3. Interfaces

Shapes only; names follow Swift so a reviewer can compare them side by side.

```rust
#[async_trait]
pub trait Runtime: Send + Sync {
    fn id(&self) -> RuntimeId;
    async fn health(&self) -> RuntimeHealth;
    async fn provision(&self, id: &InstanceId, route: &RepoRoute) -> Result<(), RuntimeError>;
    async fn await_ready(&self, id: &InstanceId, timeout: Duration) -> Result<Option<String>, RuntimeError>;
    fn require_verified_connections(&self, id: &InstanceId) {}
    async fn exec_registration(&self, id: &InstanceId, ip: Option<&str>, script: Secret<String>, timeout: Duration) -> Result<ShellResult, RuntimeError>;
    async fn stream_exec(&self, id: &InstanceId, ip: Option<&str>, script: &str, timeout: Duration, out: &dyn OutputSink) -> Result<(), RuntimeError>;
    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError>;
    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError>;
    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError>;
    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError>;
}
```

- **`Forge`** has the same required methods as Swift. Swift's optional protocols (`ForgeWithJITConfig`, `ForgeWithQueuedJobs`, `ForgeWithListeners`,
  `ForgeWithJobAcquisition`, `ForgeWithGuestJobs`, `ForgeWithHeldJobs`) are found by casting. In Rust each is a trait and `Forge` has one accessor
  per trait, such as `fn jit(&self) -> Option<&dyn JitForge> { None }`.
- **`Os`** is the seam for everything the machine can refuse: open, read, write, rename, fsync, chmod, lock, spawn, signal, statfs, clock, random.
  The real one is a set of one-line calls; the testkit one can fail any call. Only this trait has per-OS code in `kinhin-core`.
- **`Clock`** gives wall time, awake time (stops in sleep) and elapsed time (counts sleep). See the traps below.
- **`CredentialStore`**: get, set, delete, list, repair, and the errors "locked", "denied" and "timed out" as separate cases.
- **Errors.** One `thiserror` enum per crate. Each has `category()` (`config`, `auth`, `runtime`, `other`), which the CLI turns into the exit code, and a
  `Display` that equals the Swift message.

### Contracts it must satisfy

| Contract | Source of truth | Proved by |
|---|---|---|
| Wire protocol 1 | [rpc-protocol.md](../../rpc-protocol.md), [rpc.schema.json](../../schema/rpc.schema.json) | `Tests/Contract` against either daemon |
| `config.yaml`: accept, reject, messages, edits | [config schema](../../schema/README.md), `ConfigLoader`, the editors | Fixtures in `Tests/Fixtures/config-schema` plus editor golden files |
| Files and locks on disk | [state-format.md](../../state-format.md) | `Tests/Fixtures/state`; two-process lock tests, Swift with Rust |
| CLI output and exit codes | [scripts/golden](../../../scripts/golden/README.md) | The golden run on the Rust binary |
| Requests to forges | Recorded from the Swift tests ([04](04-forges.md) step 2) | Replay |
| Commands to `tart`, `container`, `docker`, `ssh` | `argv` and stdin recorded from the Swift fakes | Replay |
| Scripts sent to guests | Output of `RunnerBootstrap*` for a matrix of inputs | Byte comparison |

**Contract missing today:** `outside-runners/<id>/` (`spec.json`, `state.json`, `stopped`, the lock and the credential on stdin). A helper outlives its
daemon, so after a switch a Rust daemon has to watch and stop a helper that Swift started, and the reverse. [01](01-contracts.md) step 3 must
document it, with fixtures, before `kinhin-outside` starts. Both binaries stay on disk while such a helper runs.

### What the Flutter app adds

The Flutter app talks only to the daemon. The SwiftUI app does much of its work in its own process through `KinhinKit`, so the 29 RPC methods do not
cover it. Two additions to the daemon follow, both allowed by protocol 1 because they only add:

- **More methods**, for config edits, credentials, tasks, doctor and setup checks, toolchains, containers, installs, image builds and reset. The Flutter
  [design](flutter-design.md#what-the-rpc-lacks) drafts the list by page. Each method calls code that `kinhin-config`, `kinhin-images` or `kinhin-features` already has for the CLI, appears in
  `capabilities`, and is added to the schema and the contract suite first. Installs and builds are long, so they follow `bench_start`, `bench_status`
  and `bench_cancel`: start, poll, cancel. Credentials can be set, checked and deleted over the RPC, never read back.
- **Setup mode.** The Swift daemon exits when the config does not load or no account has a token, so a setup wizard could not reach it. The Rust daemon
  serves the RPC without an engine instead: fleet methods answer the documented no-engine error, setup methods work, and the engine starts once
  config and token are valid. This is a listed deviation from Swift. `daemon.lock` and the storage checks before any instance starts are unchanged.

### Queue ETA

Pull requests [283](https://github.com/RabinApps/kinhin/pull/283) and [284](https://github.com/RabinApps/kinhin/pull/284) add an estimate of
when the queue will be clear. Both are open drafts for `develop`, and 284 contains 283. Rust follows 284 at `919b18a2`; port what changes there before
they merge. The Rust parts:

| Part | Crate | Lands with | State |
|---|---|---|---|
| Typical times per runtime and step, queue and job estimates, confidence | `kinhin-plan`, module `eta` | 06 step 1 | Done |
| `eta:` settings, their limits and messages | `kinhin-config` | 03 step 4 | Done |
| `finishedJobs`, as the trait `FinishedJobsForge` behind `Forge::history`. GitHub, GitLab, Gitea 1.25 or newer, Buildkite, Azure DevOps and Bitbucket have it; Forgejo does not | `kinhin-domain`, `kinhin-forges` | 04 steps 3 to 5, Gitea first | Done, against mock servers |
| `eta.sqlite`, recording a finished job, merging histories in a rebuild | `kinhin-fleet`, module `eta` | 06 step 9 | Done |
| `eta_status`, `eta_clear`, `eta_rebuild`, and `estimatedDurationSeconds` on pipeline jobs and steps | `kinhin-schema`, `kinhin-daemon` | 06 step 9 | Done, in `rpc-rust.schema.json`: the pull requests do not add them to `rpc.schema.json`. Once they do, they move there |
| `kinhin eta status`, `clear` and `rebuild`, and `eta` in the status document | `kinhin-cli` | 08 step 2 | Done. `kinhin status --json` has `eta` while estimates are on |

- **Same database file.** Both engines read and write `eta.sqlite` with the tables Swift creates, so a switch keeps the history. `daemon.lock` already
  allows one engine at a time. The file joins [state-format.md](../../state-format.md) and gets a fixture once the pull requests merge.
- **`rusqlite` with its bundled SQLite.** Our crates stay free of unsafe code; the library wraps C code, as TLS does. Its calls block, so they run on a
  blocking thread, never while a lock of the engine is held.
- **The caller fills the gaps.** A record without a runtime is a Docker container, as the first builds of this engine
  wrote it. Swift takes one for a Tart VM. An unknown runtime in a sample is `None`.
- **Recording works with telemetry off**, and ETA off writes nothing.
- **Differences from Swift, on purpose:**
  - Every change is one transaction. Swift deletes the history before it writes the new one, and a crash in between loses it.
  - A rebuild adds what is missing and leaves the rest as it is, so columns of a newer version stay. It asks the forges first and then reads the file, so a job that
    ends meanwhile is not lost.
  - A step has the forge of its job, in a column `forge` that Swift does not use. Swift matches run and job id only, which two forges can share.
  - A job from a forge's history has the name of the account, as a recorded one. Swift gives it the forge's id, so with another account name a rebuild counts jobs twice.
  - A file that cannot be read or written is logged, once until the problem changes, and tried again later; `eta_clear` and `eta_rebuild` then answer with the
    reason. Swift answers `ok`.
  - `storeBuilt` says whether there is a job in the last `lookback_days`, also after a restart when all of them failed.
  - A job whose duration nobody knows is not recorded. An instance that was busy when the engine started has none, unless the forge gives the times.
  - Every job of an instance is recorded when it ends. Swift records the first one, and only when the instance ends because its jobs did.
- **As in Swift:** steps of a job without ids are not recorded; the log says so.
- **Tests:** the Swift cases for estimates and confidence are ported by hand. The store is tested with a locked and a damaged file, writes that
  fail half-way, and the SQL that Swift runs. The end-to-end slice runs jobs on Gitea until an estimate appears.

## 4. Rules for every crate

### No unsafe code

- Every crate starts with `#![forbid(unsafe_code)]`, and the workspace sets `unsafe_code = "forbid"` too. `forbid` cannot be switched off further down.
- An exception needs Alex's approval, a row in the [decision log](decision-log.md) and a crate of its own that holds nothing else. There are none.
- What Swift does with raw system calls goes through crates with safe interfaces. A probe on 2026-12-24 type-checked these under `forbid` for Linux,
  macOS and Windows:

| Need | Safe interface |
|---|---|
| `flock`, open flags, statfs, sessions, process groups, boot-time clock | `rustix`; `std::process::CommandExt` |
| Peer user of a socket, signals | `tokio` |
| Landlock (`__outside-runner-exec` restricts itself, then `exec`s, so no `pre_exec`) | `landlock` |
| End a whole process tree on Windows | `win32job` |
| Named pipe only its owner can open | `interprocess`: `tokio`'s own call for this is unsafe |
| Start time of a process | `/proc` on Linux, `ps` on macOS, `winsafe` on Windows |
| The per-user temporary folder on macOS (`confstr`) | `getconf DARWIN_USER_TEMP_DIR` |
| Windows Credential Manager | `windows-native-keyring-store`, behind the interface of `keyring-core` |
| macOS login keychain | `apple-native-keyring-store`, behind the interface of `keyring-core`; `security-framework` for the switch that keeps macOS from asking |
| `sandbox_check`, `csops` | The Swift helper |

- `std::env::set_var` is unsafe in edition 2024. Pass the environment as a value and set it only on child processes.

### Rust practice

- Edition 2024, a pinned toolchain, `rustfmt`, and `clippy` with `pedantic` on and warnings as errors. An `allow` carries a `reason`.
- No `unwrap`, `expect`, `panic!`, `unreachable!`, slice indexing or lossy `as` outside tests; `clippy` denies them.
- Types carry the rules: `InstanceId` and `AccountName` are checked on construction, states are enums with their data, and a `match` on our own enum
  has no `_` arm.
- Errors are typed and keep their source. No `anyhow` in a library crate and no `Box<dyn Error>` in a public signature.
- Items are private unless another crate needs them, and public items have a doc comment. Take references, return owned values, clone on purpose.
- Prefer a plain function to a trait. A trait exists when there are two real implementations, or a real one and a fake.
- A new dependency needs a reason in its commit. `cargo deny` checks licenses, advisories and duplicates.

### Threading

One Tokio multi-threaded runtime per process, created in `kinhin-cli`. Libraries never create a runtime or a detached thread.

| Crate | Model |
|---|---|
| `schema`, `domain`, `plan`, `bootstrap` | None. Plain synchronous code over values, so it is deterministic and callable from any thread |
| `core` | Async process and network calls. File work is synchronous and short; callers on the runtime use `spawn_blocking` for `fsync` and for locks that wait. One writer task for the log, fed by a bounded channel |
| `config` | Synchronous. Loading and editing run in `spawn_blocking` |
| `forges` | Async. At most a fixed number of requests at once per account; one listener task per scale set |
| `runtimes`, `images`, `outside` | Async around child processes. One task reads each output pipe. Image builds have a concurrency limit; hashing and archives run in `spawn_blocking` |
| `fleet` | One reconcile task, so no two passes overlap. One task per instance lifecycle and one per teardown (at most 8 at once), one for healing. All are in a `JoinSet` or `TaskTracker`, so none is lost |
| `features` | One scheduler task and one per task run; benchmarks run in the background with a cancel token |
| `daemon` | One accept task, one task per connection (at most 32), one queue that runs mutations in order |

- **Shared state** is behind small leaf locks (`std::sync::Mutex`), as in Swift: held only to copy data in or out, never across an `.await`, never two at
  once. `clippy::await_holding_lock` is an error. The lock table in `FleetEngine.swift` becomes the doc comment of the Rust struct.
- Prefer passing a value to sharing it, and a channel to a lock when one task owns the data. Channels are bounded, and a full one has a stated outcome.
- No blocking call on a runtime thread. No parallelism for its own sake: a loop over a few dozen records stays a loop.
- Every task has an owner that waits for it, and a panic in one is logged and handled as a failure of that task, not of the daemon.
- `loom` tests cover any structure that needs more than a mutex. Fleet tests also run with one worker thread and with many.

### Other rules

**Cancellation is explicit.** Swift cancels cooperatively: a cancelled lifecycle still runs its cleanup, and a cancelled command returns after its child is
gone. Dropping a Rust future skips both. So: pass a `CancellationToken`, never call `abort()` on engine work, never put a non-idempotent call in a
`select!` arm, and run teardown in its own task. `kill_on_drop` is a backstop, not the mechanism.
The `Runtime` calls that can take long get the token. `Forge` calls do not: each is a few short requests with a timeout, and the engine finishes the one it is in.

**Decisions take their inputs as values.** `kinhin-plan` has no clock, random source, environment or async. Its maps are `BTreeMap`: Swift's dictionary
order changes per process, so any result that depends on it is already unstable.

**Secrets** are a `Secret<T>` type with no `Debug` or `Display`, registered with the redactor when made. Scripts that hold one go over stdin, never `argv`.

### Traps where a direct translation is wrong

| Swift | Trap | Rule |
|---|---|---|
| `ContinuousClock` (81 mentions) | Counts time asleep. Rust's `Instant` is `CLOCK_UPTIME_RAW` on macOS and `CLOCK_MONOTONIC` on Linux, which do not | `Clock::elapsed()` over the boot-time clock where Swift uses `ContinuousClock`; plain `Instant` only for the drain lease (`SuspendingClock`) |
| `JSONEncoder` dates | Three encodings, by file | A type per encoding, so a wrong one does not compile |
| Pretty-printed task files | `"key" : value`, escaped slashes, empty arrays over several lines | One custom `serde_json` formatter |
| Synthesized enum coding (`TaskRunReason`) | Not serde's default shape | Fixture per case |
| `flock` in the ledger | Written in place on a locked file; two opens in one process conflict | `flock` through `rustix`, close-on-exec, no write-and-rename |
| ICU regular expressions (33 files use patterns) | `\d` and `\b` differ; four patterns use look-around, which `regex` refuses | `regex` by default, `fancy-regex` for those, redaction corpus compared |
| `String.count`, `prefix` | Count characters as a person sees them, not bytes or code points | Truncation helpers in `kinhin-core` with emoji and combining-mark tests |
| `error.localizedDescription` (342 uses) | Some text comes from Foundation, not kinhin | Kinhin's own messages match exactly; system text is compared by category and listed as a deviation |

### Libraries

Versions are the current stable releases on crates.io on 2026-12-24; 02 pins them.

| Need | Choice |
|---|---|
| Async, HTTP, TLS | `tokio` 1.55, `reqwest` 0.13, `rustls` 0.23 with `aws-lc-rs`, its default. `rustls-graviola` needs no C compiler, but panics on CPUs without AES instructions, such as a Raspberry Pi 4 |
| Data | `serde`, `serde_json`, `serde-saphyr` 3.1 (decided in [R4](research/R4-yaml.md)) |
| Types from schema | `typify` 0.11 for Rust; Dart generator chosen in 02 step 2 |
| Queue ETA history | `rusqlite` 0.44 with bundled SQLite |
| Local time in the log | `jiff` 1.1 |
| OS | `rustix` 1.1; `landlock` 0.4 on Linux; `win32job` 2.1, `interprocess` 2.4 and `windows-native-keyring-store` 1.1 on Windows |
| Crypto | `aes-gcm`, `hkdf`, and `aws-lc-rs` for Ed25519, which `rustls` brings along |
| CLI | `clap` 4.6 |
| Telemetry | Own code for OTLP and the Prometheus text, on `reqwest`. The `opentelemetry` SDK starts threads of its own and does not tell why an export failed, which `telemetry_status` shows; [07](07-features.md#telemetry-in-rust) |
| Tests | `cargo-nextest`, `cargo-llvm-cov` 0.9, `proptest`, `wiremock`, `insta` |

## 5. Traces and shadow mode

This answers most of [R5](research/README.md): record at the edges of pure functions, not every clock read.

1. The Swift engine writes one record per pass: `ScalePlan.Input` (which already holds `now`) and the `ScalePlan` it
   produced. Neither is `Codable` yet, so 02 step 4 adds that first.
2. Decisions made outside `ScalePlan` get the same treatment. Each becomes a pure function in `kinhin-plan`, with its own input and output record:

| Decision | Swift today |
|---|---|
| Demand folded from forge answers and routes | `pollDemand` |
| Adopt, hold or drop a recovered instance | `recoverIfNeeded`, `settleAdoptions` |
| Retire an instance that no longer meets its settings | `retireUnfitInstances` |
| Disk hold and shared slots before a spawn | `spawn`, `admitToSharedSlots`, `yieldToWaitingTask` |
| Which account may use which runtime under `strict` | `StrictRefusal`, `FleetReconcile+StrictRefusal` |
| Has the runner finished | `awaitRunnerExit` |
| Poll interval, backoff, idle reclaim | `PollCadence`, `SpawnBackoff`, `FleetEngine+IdleReclaim` |

3. Rust replays each record and compares outputs. Swift replays its own trace in several processes first, because each has its own hash seed; a record where Swift disagrees with itself is
   reported as unstable, not counted as a Rust diff.
4. Traces hold repository names and labels, so they are opt-in, stay on the machine and are scrubbed before one enters the repository.

### Recording and replaying

`KINHIN_TRACE_DIR=<folder>` in the environment of the Swift daemon makes its engine write `decisions-<id>.jsonl` there, a file for each start. Without it nothing is
recorded and nothing changes. Only the owner can read a file, and it stops growing at 256 MB. It holds names of accounts, repositories, jobs and labels, and no token
or config, so it stays on the machine.

A line is `{"v":1,"kind":…,"body":…}`. Dates are seconds since 2001, and what is empty or off is left out.

| Kind | What it holds | Replayed |
|---|---|---|
| `plan`, `disk`, `cadence`, `backoff` | The input and the output of the scaling plan, the disk check, the poll interval and the pause after failed starts | From any trace |
| `queue` | The jobs of each account, the runtime, image and pool each is to run on, and why `strict` refuses it | From the scenarios |
| `start`, `skip` | Each instance that starts, with its isolation, runners, guards, size and labels, or why a planned one does not | From the scenarios |
| `retire` | An instance deleted because it has less isolation than its account now needs | No |

- **A trace of a real fleet:** `KINHIN_REPLAY_DIR=<folder> cargo test -p kinhin-plan --test decisions -- --nocapture`.
- **What every test run compares:** `Tests/Fixtures/decisions/`. `plans.jsonl` has 500 random plans. `engine.jsonl` has 248 first passes of whole engines, with made-up queues for 31
  configs. `DecisionCorpusTests` fails when Swift no longer decides that, and `cargo test -p kinhin-plan --test decisions` and `cargo test -p kinhin-fleet --test engine decisions` when Rust does not.
- **After a change on purpose:** `KINHIN_UPDATE_DECISIONS=1 swift test --filter DecisionCorpusTests` records both again.
- **More of them:** `KINHIN_DECISION_CASES=6000 KINHIN_TRACE_DIR=<folder> swift test --filter testRecordsManyDecisionsWhenAsked`, then replay the folder, and its `engine-passes.txt` with
  `KINHIN_REPLAY_PASSES=<file>` and the test of `kinhin-fleet`.

Not compared yet: a pass of an engine that already has instances (only its plan), adoption, `retire`, when a runner counts as finished, and a trace of a live fleet. The scenarios for
a Mac use stand-ins for Tart and `container`. The labels `arm64` and `x64` are left out of them, because Swift names the machine that the test was built for.

**Engine switch.** The service file points at one binary, so the choice is made there: `kinhin daemon` and `kinhin start` read the engine setting before
taking `daemon.lock` and `exec` the Rust binary when it says `rust`. The process id and service entry stay the same.

## 6. Test plan

Baseline, tests in `Tests/KinhinKitTests` today: Core 366, Config 669, Forges 502, Runtimes 790, Images 758, Fleet 1,081. Each ports with its code.

| Crate | Ported from | New suites |
|---|---|---|
| `domain`, `schema` | Record, naming, capacity, catalog tests | Every fixture round-trips; unknown fields and enum values are tolerated |
| `plan` | The `ScalePlan*`, borrow, `min_idle`, placement and routing tests | Trace replay; `proptest`: never over a cap, never deletes a busy instance, no scale-down while a queue is unreadable |
| `core` | `Core/` | Two-process locks with Swift; redaction corpus; fault injection on every `Os` call; credential conformance |
| `config` | `Config/` | Fixture verdict parity; editor golden files; YAML 1.1 and CRLF cases; hostile YAML (depth, anchors, size) |
| `bootstrap` | `RunnerBootstrap*` tests | Byte comparison with Swift; `sh -n` and `shellcheck` on each script |
| `forges` | `Forges/` | Recorded HTTP replay, including 401, 403, 429, 5xx, truncated and oversized bodies |
| `runtimes`, `images` | `Runtimes/`, `Images/` | One conformance suite for every provider, fake and real; CLI output corpus |
| `outside` | Outside-runner and step tests | Swift-started helper stopped by Rust and the reverse; hostile step suite |
| `fleet` | Engine, reconcile, lifecycle, adoption | Scripted scenarios with a paused clock; kill the process at every state change, restart, compare |
| `daemon`, `cli` | RPC, daemon and `KinhinCLITests` | `Tests/Contract`; goldens; the socket limits |

### What a proper test is

- It names one behavior and asserts the result, the message and the state left behind. A test that only runs a line is rejected.
- Unit tests sit beside the code; tests of a public interface sit in `tests/`. Shared fakes live in `kinhin-testkit`, and each fake passes the same
  conformance suite as the real thing.
- Tests take time, randomness and the file system as inputs, run in parallel, use their own temporary directory and never sleep to wait for something.
- Rules that hold for every input get a property test. A fixed bug gets a test that failed before the fix.

### Reaching 100%

The [gate](test-strategy.md#coverage-100) is lines, functions and regions. Measured on 2026-12-24 with `cargo-llvm-cov` 0.9.4 on a throwaway crate whose
tests covered every line: **100% of lines and functions, 86% of regions**. The missing regions were the error side of `?` on a file sync, a `?` on
a parse, and an `unreachable!()`. Code from `derive` and `select!` was not counted. So the region gate is the one that forces unhappy-path
tests, and it is reachable only if the code is built for it:

- Every fallible system call goes through `Os`, so a test can fail it. The real `Os` has no `?` and no branches.
- The [practice rules](#rust-practice) ban `unreachable!()`, `unwrap()` and `expect()`. Make the state impossible in the types, or return an error a test
  can trigger.
- A daemon test that kills its process loses that process's coverage data. Cover the code in process as well.
- `#[coverage(off)]` is not available on stable Rust, so there is no per-function escape. The only exclusion is the reviewed file list.

### End-to-end

Run through `Tests/E2E` with the binary, host and runtime as inputs. Each case runs the happy path first, so an unhappy failure is not a broken setup.

| Path | Cases for the core |
|---|---|
| Happy | Queue one job, run it, see status and log, scale to zero, nothing left. Then several jobs at once, a warm instance claimed, `min_idle` kept, config reloaded during a job, daemon restarted during a job |
| Job | Fails; cancelled; times out; leaves processes and files |
| Forge | Bad token; missing scope; down at start; down during a job; rate limited; runner never registers |
| Runtime | Missing; stopped before start and during a job; image pull fails; instance killed from outside |
| Host | Disk full; sleep during a job; clock moved |
| Daemon | `SIGKILL` during each phase, then adoption; second daemon; corrupt `fleet.json`; socket path taken |
| Switch | Swift to Rust and back during a job, on the same state directory |

Every unhappy case checks the message shown, that other jobs are untouched, and that the fleet recovers without deleting state.

## 7. Build order

Within the README's order, the sub-plans start with a thin slice that runs a real job, then widen. The slice is **Docker with Gitea on Linux**: it needs no
Mac, runs in CI and in a cloud session, and Swift already serves it, so both engines can be compared on it.

| Step | Contents | Shows |
|---|---|---|
| 1 | Workspace, schema, `domain`, `testkit`, coverage gate (02) | CI on three OSes |
| 2 | `plan`, with replay of Swift traces (06 step 1) | Same decisions as Swift, before any I/O exists |
| 3 | `core` and `config` (03) | Reads a Swift user's files |
| 4 | Gitea, Docker, reconcile, lifecycle, daemon, only what the slice uses (parts of 04, 05, 06) | One real job, contract suite for the methods it serves |
| 5 | Other forges and runtimes, images, outside runner (rest of 04, 05) | Full matrix |
| 6 | Rest of the engine, shadow mode, acting mode (rest of 06) | G2 |
| 7 | CLI and features (08, 07) | G3, feeds G5 |

Step 2 only needs `domain`, so it can start before 03. Step 4 ships behind the engine switch and refuses a config it cannot fully serve.

## 8. Risks

| Risk | Mitigation |
|---|---|
| `kinhin-domain` becomes a dumping ground | No I/O, no async bodies, no dependency beyond `serde`; the edge check in CI enforces it |
| Swift keeps moving while it is ported | Each slice records the commit it was ported from; the Swift diff since then is ported before shadow mode |
| Fault injection makes tests assert the mock | Each injected failure asserts the message and the state left on disk, on a real temporary directory |
| Compile time | `plan`, `domain` and `bootstrap` have no async dependency and test in isolation |
