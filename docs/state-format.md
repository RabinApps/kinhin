# On-disk state format

> **Status:** describes what the Swift implementation writes today, read from the code and partly checked against a running daemon (see
> [Verification](#11-verification)). It is a contract: during the
> [Rust + Flutter migration](plans/rust-flutter/01-contracts.md) either engine must be able to read and write the other's state. The wire protocol is in
> [rpc-protocol.md](rpc-protocol.md).

## 1. Where things live

The support directory is `~/Library/Application Support/Kinhin` on macOS (the platform's application-support directory on Linux), or
`KINHIN_SUPPORT_DIR`. A pre-rename `Application Support/Orchard` directory is moved to the new name once, only when the new one does not exist.

```
<support>/
  config.yaml (and config.yaml.bak)     configuration (schema: not covered here)
  daemon.sock, daemon.lock              see rpc-protocol.md
  restart-handoff.json                  daemon restart hand-off
  fleet-running                         set while a fleet runs
  tokens-<service>.json (.lock)         token file backend
  token-key.cred (.lock)                sealed token key (systemd-creds)
  logs/kinhin.log[.1..]                 rotating log
  eta.sqlite                            how long finished jobs took
  toolchain-cache/                      download cache, default permissions (mounted into guests)
  state/
    fleet.json                          VM records
    instances/                          instance ledger (leases, waiting tickets, ledger.lock)
    tasks/                              task scheduler state
    baked-images.json, project-images.json
    healing.json
    scaleset-session-<account>-<set>.json
    one-job-unenforced/<account>        marker files
    known-hosts/, ssh-hostkey-unpinned, tart-last-pull, image-update-check
  outside-runners/<id>/                 runners kept outside the guest (Bitbucket under `isolation: strict`)
  host-runner/, host-instances/, registry-cache/, bench/, telemetry-queue/
```

The support, `logs/` and `state/` directories are mode `0700`. `config.yaml`, its `.bak` and the log files are tightened to `0600` at startup.

## 2. Rules that apply to every file

**Dates differ per file.** Getting this wrong silently corrupts scheduling and expiry:

| Encoding | Files |
|---|---|
| Seconds since 2001-01-01T00:00:00Z as a JSON float (Swift default) | `fleet.json`, `restart-handoff.json` |
| Milliseconds since 1970 | `state/instances/**` |
| ISO 8601 string | `state/tasks/**`, `baked-images.json`, `project-images.json`, `healing.json`, `scaleset-session-*.json` |
| Plain text, seconds since 1970 | `state/tart-last-pull` |
| File modification time | `state/image-update-check` |

- Nil optional fields are omitted from JSON.
- **Reading** (`StateFile`): regular files only, at most 64 MiB, opened non-blocking. An unreadable or undecodable file is renamed to
  `<name>.corrupt-<yyyyMMdd'T'HHmmss'Z'>` (with `-2`, `-3` on collision) and the component starts empty. Never overwrite a corrupt file in place.
- **Private writes** (`Paths.writePrivateFile`): the parent directory must be owned by a trusted user; write to `.<name>.<uuid>.tmp` created `O_EXCL` with
  mode `0600`, then rename over the target.

## 3. Locking

| Lock | Mechanism | Protects |
|---|---|---|
| `daemon.lock` | `flock` exclusive, held for the daemon's life | one daemon per support directory |
| `state/instances/ledger.lock` | `flock` exclusive, blocking, around each ledger operation | leases and tickets |
| each lease or ticket file | `flock` exclusive, held while its owner is alive | **liveness: a file whose lock is free is dead** |
| `state/tasks/store.lock` | `flock` exclusive, blocking | history and disabled-list updates |
| `state/tasks/locks/<task>.lock` | non-blocking | one run of a task at a time |
| `state/tasks/running/<run id>.lock` | non-blocking, held during a run | tells an abandoned run from a live one |
| `state/container-image.lock` | exclusive, held during a bake (Rust only) | the build folders `state/container-bake-*`: one that is there while the lock is free is a leftover |
| `tokens-<service>.json.lock`, `token-key.cred.lock` | `flock` exclusive | token updates and key sealing |

A port must use `flock` semantics (not `fcntl` record locks) on the same paths, or Swift and Rust processes will not see each other's locks. Windows has no
`flock`: that host needs its own primitive and never shares a state directory with Swift.

`fleet.json` has only an in-process lock of its own. What keeps it single-writer is `daemon.lock`: every host of an engine (the daemon, the app and
`kinhin start`) claims it before the engine starts, so a Rust engine **must take the same lock on the same file**. CLI commands that read `fleet.json`
(image and toolchain commands, doctor) do not write records, though loading an undecodable file moves it aside.

## 4. `state/fleet.json`

A JSON array of VM records, rewritten whole on every change (atomic write, then `0600`).

| Field | Type | Notes |
|---|---|---|
| `id` | string | instance name, `kinhin-<unix seconds>-<8 hex>`; `orchard-` names are still ours. Valid IDs match `^kinhin-[A-Za-z0-9._-]+$` and contain no `..` |
| `phase` | string | `cloning`, `booting`, `registering`, `warm`, `ready`, `busy`, `deleting`, `failed` |
| `createdAt`, `updatedAt` | date | `updatedAt` changes only when a field changes |
| `runnerName`, `ip`, `platform`, `runtime`, `job`, `image`, `pool`, `isolation`, `unattributedReason` | string? | |
| `pooled`, `awaitingJob`, `softnet`, `sandbox`, `runnerSudo` | bool? | |
| `retiring` | bool? | its job is done and it stays online only until its replacement is |
| `outsideRunner` | bool? | its runner stays on the host and gets a fresh instance, under this id, for each step |
| `cpus`, `memoryGB`, `runners` | int? | |
| `repos` | string array? | |
| `runningJobs` | array? | `{runner, job, repo?, enqueuedAt?, startedAt?}` |
| `usage` | object? | `ResourceUsage` |
| `error` | string? | redacted before storing |

## 5. Instance ledger: `state/instances/`

Used to count instances across processes (the daemon, tasks and the CLI).

- `leases/<name>.json`: `{name, runtime, isMacOS, since}`.
- `waiting/<name>.json`: `{name, isMacOS, total, since}`; the fleet's tickets are prefixed `fleet-`.
- The owner keeps the file open with its `flock`. It is rewritten **in place** (`pwrite` then `ftruncate`), not renamed, so the lock stays on the same inode.
  A port must not use write-and-rename here.
- A reader treats a locked file as live and an unlocked one as dead. An unreadable dead file is removed; a dead lease can be taken over.

## 6. Task state: `state/tasks/`

All JSON is pretty-printed with sorted keys (`"key" : value`, escaped slashes, empty arrays over several lines), ISO 8601 dates without fractions, written
privately (`0600`).

| Path | Content |
|---|---|
| `schedule.json` | map of task name to schedule state: `{fingerprint, nextRun?, lastRunID?, lastStatus?, lastRunAt?, lastSuccessAt?, lastReason?}` (a legacy `lastMessage` string is read) |
| `queue.json` | map of task name to pending runs `{trigger, scheduledFor?}` |
| `disabled.json` | sorted array of task names |
| `history/<task>.json` | array of run records, oldest first, capped at 50; dropping one also removes its log and artifacts |
| `logs/<run id>.log` | plain text |
| `locks/<task>.lock`, `running/<run id>.lock`, `store.lock` | lock files; `locks/` and `store.lock` stay, the running marker is removed |
| `artifacts/<task>/<run id>/` | files |
| `triggers/<uuid>.json` | `{id, task, requestedAt}`; consumed and deleted by the scheduler |

Run record: `{id, task, trigger, scheduledFor?, startedAt, endedAt?, status, attempts, exitCode?, reason?, artifacts}`. `id` is 8 hex characters.
`trigger` is `schedule`, `manual`, `catch-up` or the check-run case; `status` includes `running`, `succeeded`, `failed`, `timedOut`, `cancelled`,
`skipped`, `missed`. A run in progress has `attempts: 0` and no `endedAt`. `reason` is a tagged enum (`TaskRunReason`) whose encoding is Swift's synthesized enum form; a legacy `message` string is read. At
startup, `running` records whose marker lock is free become `failed` with an interrupted reason.

## 7. Other state files

| File | Content and rules |
|---|---|
| `baked-images.json` | array of `{image, source, digests (newest first, at most 3), bakedAt, toolchains?}`; atomic write |
| `project-images.json` | array of `{name, key, base, summary, createdAt, lastUsedAt, toolchains: {specs, brew, stacks, releases?}, shareCache}`; atomic write |
| `healing.json` | array of healing events, capacity 100 (closed events are dropped first); open events from a previous run are closed as expired on load; private write |
| `scaleset-session-<account>-<set>.json` | `{scaleSetId, sessionId, ownerName, createdAt}`; characters outside letters, digits, `-`, `_`, `.` become `_`; removed when the session ends |
| `restart-handoff.json` | `{paused, stopped, writtenAt}`; read once then deleted; ignored after 300 seconds |
| `fleet-running` | text: the boot id (`kern.bootsessionuuid`; `boot_id` on Linux) while an engine runs a fleet; removed once a stop has torn the fleet down. A daemon starting in the same boot starts the fleet despite `autostart: false` |
| `one-job-unenforced/<account>` | empty marker (account name percent-encoded); presence means one job per runner is not enforced |
| `known-hosts/<instance>.known_hosts` | one line, `<instance> ssh-ed25519 <key>`, at most 4096 bytes; the pinned host key of a guest. Read back after a restart, and by the CLI, only from a private regular file (no symlink) of the same user; anything else is ignored with a warning |
| `eta.sqlite` (in the support directory) | SQLite: `job_timings`, one row for each finished job, and `step_timings`, one for each of its steps. Only written with `eta:` on; rows older than `eta.lookback_days` are deleted. The Rust engine adds a column `forge` to `step_timings`, which Swift leaves alone. A damaged file is reported and not replaced |
| `ssh-hostkey-unpinned` | text: why the last guest connection was unverified |
| `logs/kinhin.log` | rotates at 5 MiB into `.1`, `.2`, `.3`; lines carry levels such as ` [error] ` which the restart code parses |

### Outside runners
Under `isolation: strict` the runner of Bitbucket stays outside the guest, behind a helper process (`kinhin __outside-runner <folder>`) that outlives the daemon. So either engine
watches and stops a helper that the other one started. `outside-runners/<instance>/` in the support directory exists exactly as long as the instance:

| File | Content |
|---|---|
| `spec.json` | What the helper needs, written before it starts: `{id, image, cpu, memoryMB, diskGB?, reserveDiskGB?, bootTimeout (seconds), program, environment?, tartPath?, containerPath?, platform?}`. Without `environment` a step runs in a Tart VM. The Rust engine adds `tartHome` and `containerRuntime`, which Swift ignores. No secret |
| `state.json` | Written by the helper: `{helper: {pid, startSeconds, startMicroseconds}, runnerSince?, ended?}`. `runnerSince` is in seconds since 2001 and there once Atlassian's runner was started; `ended: true` says that it ended by itself. A process is the helper only if its number and its start both fit. On Linux the start is in clock ticks since the machine started, and the microseconds are 0 |
| `stopped` | Empty. Written before the helper is asked to end (`SIGTERM`, after 20 seconds `SIGKILL`). A helper that finds it does nothing |
| `lock` | Held by the helper with `flock` while it lives |

The helper reads two lines from its standard input: the name of the runner, and its credential as `workspace|repository|runner|client id|secret`, with an empty repository for a runner of
the whole workspace. The credential is in no file, no argument and no environment.

## 8. Secrets

### Keychain (macOS)
Generic password items, service `com.kinhin.runner` (deliberately not the bundle id; `com.orchard.runner` is the legacy service).

| Account | Secret |
|---|---|
| `<forge>-pat` (for example `github-pat`) | the single or default account of a forge |
| `<forge>-pat:<name>` | a named account |
| `alerts:<name>`, `telemetry:<name>` | webhook and collector tokens |
| `task:<item>` | task secrets |

### Token file (Linux)
`tokens-<service>.json` is a JSON object of account to token, using the account names above, written privately. When a key is available it is wrapped:

```json
{"v": 1, "alg": "AES-256-GCM", "data": "<base64 of nonce (12 bytes) + ciphertext + tag (16 bytes)>"}
```

- The AES key is HKDF-SHA256 over the key material, empty salt, info `kinhin token file v1`, 32 bytes.
- Key material, first match wins: `KINHIN_TOKEN_KEY` (its bytes), the file named by `KINHIN_TOKEN_KEY_FILE`, `$CREDENTIALS_DIRECTORY/kinhin-token-key`
  (trailing newlines stripped from files), then `token-key.cred`, unsealed with `systemd-creds` (made with `KINHIN_TOKEN_SEAL=systemd-creds`, or when the user accepts encryption at the
  prompt), then `~/.config/kinhin/token-key` (made at the same prompt where `systemd-creds` cannot seal; trailing newlines stripped).
- An encrypted file without a key is an error; it is never replaced by a plaintext one.

### Windows Credential Manager
Only the Rust engine runs on Windows. It stores one generic credential per token, with local persistence, so it does not follow the user to other computers.

- The target name is `<account>@com.kinhin.runner`, with the account names above. Each byte of the account that is not a small letter, a digit or one of
  `-._:` is written as `%` and two hexadecimal digits, because the store may not tell capitals from small letters.
- The content is the token in UTF-8, at most 2,560 bytes, the limit of Windows.

## 9. Not covered yet
- `config.yaml` keys, validation and how it is written: the JSON Schema step of sub-plan 01.
- Sandbox-user state outside the support directory, which stays with the macOS helper.
- The other files in `outside-runners/<id>/`, which only the helper itself uses.
- Internal layouts of `host-runner/`, `host-instances/`, `registry-cache/`, `bench/` and `telemetry-queue/`.
- Music and video caches.

## 10. Conformance checklist
1. Each file in sections 4 to 8 written by Swift loads in the new implementation and the reverse, with equal values (dates to the millisecond).
2. A corrupt file is moved aside with the naming above and nothing is lost.
3. A lease held by one implementation reads as live to the other, and as dead after the owner is killed.
4. Private files are `0600` and their directories `0700` at every instant.
5. A token file written by one implementation decrypts in the other with each key source.

## 11. Verification

Checked on 2026-12-18 with a debug daemon on a temporary support directory: directory layout and modes, `restart-handoff.json` being consumed, the task
files (`schedule.json`, `disabled.json`, `history/`, `logs/`, locks) around one sandboxed run, and the empty instance-ledger directories.

Not checked in that run, because no VM was started and no such file was written: `fleet.json`, ledger leases and tickets, token files, `healing.json`, the image
records, scale-set sessions and the marker files.

Sample files are in `Tests/Fixtures/state`: `fleet.json`, the image records, `healing.json`, `restart-handoff.json`, the task files, one ledger lease and ticket, both forms of the token
file, a scale-set session, a `one-job-unenforced` marker, and the spec and state of an outside runner. `StateFixtureTests` loads each with the Swift store and writes it back unchanged (the
ledger samples are read only, and an encrypted token file is compared by its tokens). The Rust tests read the same samples. The marker files `fleet-running`, `ssh-hostkey-unpinned` and `stopped`
have no sample: their text is of one machine, or there is none.
