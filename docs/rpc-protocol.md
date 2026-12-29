# Daemon RPC protocol (version 1)

> **Status:** documents the protocol as implemented today, checked against a debug daemon by the contract suite in
> `Tests/Contract` (see [Verification](#9-verification)). It is the contract a second implementation (the Rust daemon, the Flutter app's client) must
> match byte for byte on the wire. Source of truth is the code: `Sources/KinhinKit/Fleet/RPC/` (`RPC.swift`, `RPCServer.swift`, `RPCServer+Socket.swift`,
> `RPCClient.swift`) and `Sources/KinhinKit/Fleet/Daemon/` (`Daemon+Handler.swift`, `Daemon+Requests.swift`). The shape of every
> message is in [docs/schema/rpc.schema.json](schema/rpc.schema.json), generated from those types. Part of the
> [Rust + Flutter plan](plans/rust-flutter/01-contracts.md). Where this page says **Proposed**, nothing is implemented.

## 1. Transport

| Property | Value |
|---|---|
| Socket | Unix domain stream socket `daemon.sock` inside the support directory (`RPCPaths.socket`) |
| Support directory | `~/Library/Application Support/Kinhin` on macOS; `KINHIN_SUPPORT_DIR` relocates it. On Linux Foundation resolves the platform's application-support directory |
| Path limit | The full socket path must be under 104 bytes (`sockaddr_un`); the daemon and client refuse longer paths |
| One request per connection | A client connects, writes one request line, reads one response line, and closes. No pipelining, no streaming, no push |
| Framing | One JSON object followed by a single `\n` (0x0A) per message. The daemon also accepts a request ended by the client closing its write side |
| Peer check | The daemon accepts only peers whose uid equals its own effective uid (`getpeereid` on macOS, `SO_PEERCRED` on Linux) |
| Windows | Rust daemon only: a named pipe that only the current user can open, with the same framing ([below](#the-named-pipe-on-windows)) |

### The named pipe on Windows
- Its name is `\\.\pipe\kinhin-` and the SHA-256, in lowercase hex, of the socket's absolute path in UTF-8, after every `/` became `\` and `A` to `Z`
  became `a` to `z`. For `C:\Users\Ann\AppData\Local\Kinhin\daemon.sock` it is `kinhin-50f2b2f2d832164f449dd30f80e7b0b6bcc99e54e7b347a84557e84b11986c35`.
- The current user owns it, and its access list names nobody else, not even administrators. Other machines are refused.
- Any user may take a name first. So the daemon only serves when it is the first to use the name, and a client has to check that the server's process
  (`GetNamedPipeServerProcessId`) runs as its own user before it sends anything. It should open the pipe with `SECURITY_IDENTIFICATION`.
- While every instance has a client, opening fails with `ERROR_PIPE_BUSY`: try again until the time limit of the call.
- The client closes first, once it has read the response line. A pipe that the daemon closed would lose what the client has not read, so the daemon waits
  for the client, for at most a minute.
- A daemon that runs with administrator rights cannot be reached by a client without them: the client cannot see whose process it is.

### The relay of the app
Dart cannot open the pipe and check whose it is, so on Windows the app starts the `kinhin.exe` in its bundle as `kinhin __app-relay PATH`, with the path of the socket, and talks to it
over standard input and output. The command is not in the help, and nothing else should use it: the app and the CLI in its bundle always have the same version.
- The app writes a line for each call: `NUMBER MILLISECONDS REQUEST`. The request is the JSON of section 2, which goes to the daemon as it is, on a connection of its own.
- The relay writes a line for each call, in the order in which they end:

| Line | Means |
|---|---|
| `NUMBER answer RESPONSE` | The daemon answered, maybe with a refusal |
| `NUMBER absent` | No daemon is there |
| `NUMBER late` | No answer came within the milliseconds. The operation may still complete |
| `NUMBER failed REASON` | The connection broke, or the pipe belongs to another user |

- It ends when its input or output closes, so also when the app is killed, and at a line that it cannot read.

### Socket and lock lifecycle
- The support directory must be a real directory (not a symlink) owned by the current user; the daemon sets it to mode `0700`.
- A stale socket is removed only if it is a socket owned by the current user that refuses connections. A live socket (`connect` succeeds or is busy),
  a symlink, a directory or any other file is never replaced.
- The socket is created, then `chmod 0600`, then `listen` (backlog 8), so it is never reachable with a looser mode.
- A Swift daemon stopped with `SIGTERM` leaves `daemon.sock` behind; the next start removes it as stale. The Rust daemon removes it as it ends.
- The socket appears only after the engine's first start attempt, which can take seconds when a forge is slow or unreachable. The socket checks above
  run at that point too, so a daemon that goes on to refuse the path has already started its fleet (the lock, taken first, is what keeps out a second daemon).
- The daemon holds an exclusive non-blocking `flock` on `daemon.lock` (same directory, mode `0600`, opened with `O_NOFOLLOW`) for its lifetime. The file
  contains the pid for diagnostics only; the lock is the source of truth. A second daemon fails with "already running".

### Limits and timeouts
| Limit | Value | Behavior when exceeded |
|---|---|---|
| Concurrent connections | 32 | The extra connection is closed without an answer |
| Listen backlog | 8 | A burst of connects can be refused (`ECONNREFUSED`): of 32 opened back to back, 7 were. A client must not read one refusal as "no daemon" without a retry |
| Request line | 1,000,000 bytes | The connection is closed without an answer |
| Time to deliver the whole request line | 10 s from accept | The connection is closed without an answer |
| Handler time | 120 s | Answered `{ok:false, error:"daemon timed out handling <method>"}`; the operation still runs to completion and its late reply is dropped |
| Client response size | 16 MiB | The client fails with "more data than a response may hold" |
| Client default deadline | 60 s per call; 2 s for `ping` and liveness checks | Client reports a timeout |

## 2. Message envelope

Request:
```json
{"id": 123456, "method": "status", "payload": "eyJpbmNsdWRlVXNhZ2UiOmZhbHNlfQ=="}
```
Response:
```json
{"id": 123456, "ok": true, "payload": "<base64>"}
```
A failed response has `"ok": false` and an `error` string, and no `payload`. An absent field is omitted, never `null`.

| Field | Type | Notes |
|---|---|---|
| `id` | integer | Chosen by the client (the Swift client uses a random value in 1...1,000,000); echoed in the response. A response to an undecodable request uses `-1` |
| `method` | string | One of the method names in section 4. An unknown name fails to decode (see "undecodable request" in section 6) |
| `payload` | string or absent | **Base64 text of a JSON document**, not a nested JSON object. Swift's `Data` encodes as base64 with the default encoder. Absent when the method takes or returns nothing; a method that takes none ignores one |
| `withoutCommands` | boolean or absent | Request only, Rust daemon only ([below](#messages-without-commands)). Swift's daemon ignores it |
| `ok` | boolean | Response only. `false` means `error` is set |
| `error` | string or absent | Response only, human-readable; set whenever `ok` is `false` |

The envelope is the `RPCRequest` and `RPCResponse` types of the [schema](schema/rpc.schema.json); `payload` is the `Base64JSON` type there.

Encoding quirks every implementation must reproduce when it writes, and tolerate when it reads:
- Optional fields that are nil are **omitted**, not written as `null`.
- The server writes the response envelope with sorted keys. Key order inside a payload is not stable. Clients must not depend on either.
- JSON strings may contain escaped slashes (`\/`); parsers must accept them.
- **Dates in payloads use Swift's default encoding**: a JSON number of seconds since 2001-01-01T00:00:00Z (the Foundation reference date), as a floating
  point value (`ReferenceDate` in the schema). The exception are `bench_status`, `bench_reports` and `bench_report`, which encode dates as ISO 8601 strings in UTC with whole seconds, such as
  `2026-12-20T16:41:32Z` (`ISO8601Date`). A new implementation reads and writes these exactly until the protocol version is bumped.
- Inner payload JSON is encoded with the default encoder (camelCase Swift property names such as `includeUsage`, `jobID`, `runID`), except where a
  `CodingKeys` rename applies (`protocol` in `ping`).

### Messages without commands
Many messages end with what to type, such as `the token was refused. Fix: kinhin auth set --account work`. A client that has buttons instead sends `"withoutCommands": true` with its
requests. The Rust daemon then leaves the part of the sentence with the command out of `error` and of the sentences in the answer (`message`, `problem`, `lastError`, `reason`, `detail` and the like). A member that
is a command on purpose, such as `fix` or `command`, stays, and so does everything the user wrote. `logs` and `task_log` never change. A message that is nothing but the command stays whole.

## 3. Versioning and compatibility

- `ping` answers `{"pong": true, "protocol": 1, "version": "<kinhin version>", "capabilities": [...]}`. `PingReply.currentProtocol` is `1`.
- `capabilities` lists what the daemon can do: today, the name of every method in section 4. A client checks for a name instead of comparing versions, and
  ignores names it does not know. A daemon that implements only some methods lists only those.
- A daemon that predates these fields answers a bare `pong` or omits some of them; clients treat `protocol`, `version` and `capabilities` as optional.
- Compatibility rule: **additive only within a protocol number**. New optional payload fields, new methods and new response fields are allowed; clients and
  daemons must ignore unknown fields. A removed or retyped field, or changed meaning, bumps `protocol`.
- Some clients detect old daemons by the exact error text, so these strings are part of the contract: `"undecodable request"` (unknown method or bad
  envelope) and an error containing `"no benchmark run"` (see section 6).
- **Proposed (protocol 2):** standard ISO 8601 dates, native JSON for `payload`, structured error codes. Not implemented.

## 4. Methods

"Gate" means the daemon runs the method through its FIFO serial gate, one at a time, so a mutation never overlaps an engine rebuild. Reads run concurrently.
A request whose `payload` is a nested JSON object, or that has no `id`, is undecodable. Payload and response types are Swift `Codable` structs. Their full field lists are the JSON Schema
[docs/schema/rpc.schema.json](schema/rpc.schema.json) (see [the schema](#the-json-schema) below): each type below is a definition in it, and its `x-methods` table
gives each method's request and response type. Types marked * are defined in the sources named in section 5.

| Method | Gate | Request payload | Response payload | Effect |
|---|---|---|---|---|
| `ping` | no | none | `PingReply` | Liveness and version |
| `status` | no | optional `{"includeUsage": bool}` (absent = true) | `FleetStatus`* | Current fleet snapshot; `includeUsage:false` skips CPU and RAM sampling; adds `runningTasks` |
| `start` | yes | none | none | Start the fleet. In the Rust daemon a start that came to nothing is an error that says why ([below](#a-start-that-is-tried-again)); Swift answers `ok` |
| `stop` | yes | none | none | Stop the fleet |
| `pause` | yes | none | none | Pause provisioning |
| `resume` | yes | none | none | Clear drain, resume tasks and fleet |
| `drain` | yes | none | none | Start no new instances or task runs until `undrain`; ahead of a restart |
| `undrain` | yes | none | none | Leave drain |
| `cancel_tasks` | no | none | none | Cancel task runs in flight |
| `delete_vm` | yes | `{"id": "<instance id>"}` | none | Delete one instance |
| `pipeline_detail` | no | `{"id": "<vm id>"}` | `PipelineDetail`* or none | Live jobs and steps on one VM; no payload when none runs. An unknown VM id is an error (`'<id>' is not a VM managed by kinhin`) |
| `pipeline_log` | no | `{"id", "jobID", "stepIndex"?}` | `PipelineLog`* or none | Output of a step, or the whole job when `stepIndex` is absent |
| `requeue_queued_jobs` | yes | `{"forge": "<forge id>"}` | none | Requeue the queued runs of the account named like the forge id. GitHub only, not with a scale set; otherwise an error |
| `skip_queued_jobs` | yes | `{"forge": "<forge id>"}` | none | Skip (cancel) them; same limits |
| `pin_queued_job` | yes | `{"id", "index"?}` | none | "Run next": pin a queued job (`queuedJobs[].id` or an unambiguous prefix of one); `index` is its 0-based place among pinned jobs, last when absent. No match or several is an error |
| `unpin_queued_job` | yes | `{"id"}` | none | Clear a pin; an unknown id still answers `ok`, an empty or ambiguous one is an error |
| `replace_token` | yes | `{"pat": "..."}` | none | Swap the GitHub PAT in memory; the caller already stored it in the Keychain |
| `replace_gitea_token` | yes | `{"token": "..."}` | none | Legacy alias; routes to account `gitea` |
| `replace_forgejo_token` | yes | `{"token": "..."}` | none | Legacy alias; routes to account `forgejo` |
| `replace_account_token` | yes | `{"account", "token"}` | none | Swap one account's token |
| `reload_config` | yes | none | none | Reload `config.yaml`: routing-only edits apply live; scope, bounds, VM shape, images or accounts rebuild the engine. On failure the running engine keeps its config |
| `logs` | no | none | array of `{seq, timestamp, level, component, message}` | The last 300 log entries |
| `bench_start` | yes | `BenchmarkOptions`* | `{"runID": "..."}` | Start a benchmark in the background; answers at once |
| `bench_status` | no | optional `{"runID"?}` (absent = most recent) | `BenchmarkRunStatus`* (ISO 8601 dates) | Progress, partial results, final report |
| `bench_cancel` | no | optional `{"runID"?}` | none | Cancel a run; it still removes what it created |
| `healing_status` | no | none | `HealingSnapshot`* | Healing policy and journal |
| `healing_approve` | yes | `{"id": "<event id>"}` | none | Carry out a fix waiting for approval; answers once it has started. An unknown id or an event not pending is an error |
| `healing_dismiss` | yes | `{"id"}` | none | Close a pending or surfaced event; any other id is an error |
| `telemetry_status` | no | none | `TelemetryStatus`* | What the telemetry pipeline is doing; never credentials |
| `eta_status` | no | none | `ETAStatus` | When the queue will be clear and how long each running and waiting job still takes, from how long finished jobs took. `enabled: false` without `eta:` in the config; no estimates below `minSamples` jobs |
| `eta_clear` | yes | `{}` | none | Forgets how long finished jobs took. Does nothing while `eta:` is off |
| `eta_rebuild` | yes | `{}` | `ETARebuildReply`: `{"enabled", "rebuilt"}` | Reads the finished jobs of every forge that lists them, and adds those that are missing. `rebuilt: false` when no job is known |

Only the Rust daemon has these. Their types are in [docs/schema/rpc-rust.schema.json](schema/rpc-rust.schema.json). All
also work when the daemon has no engine. `config_edit`, `container_start`, `container_stop`, `container_restart`, `container_delete`, `volume_delete`, `credential_set`, `credential_delete`, `task_save`, `task_set_enabled` and `shutdown` change something and take the gate; the others do not.

| Method | Request payload | Response payload | Effect |
|---|---|---|---|
| `host_info` | none | `HostInfoReply` | The machine, the version of the daemon, the runtimes it can use, and `setupComplete`: whether it has an engine. Without one, `setupProblem` says what is missing ([below](#why-there-is-no-engine)) |
| `shutdown` | none | none | Ends the daemon in order, as SIGTERM does. It answers first. The instances and their jobs stay for the next daemon. launchd and systemd start the daemon again at once; the task on Windows does not, which is what `kinhin daemon restart`, `uninstall` and `update` use there |
| `setup_status` | none | `SetupStatusReply`: `{"homebrew", "tools"}` | For the setup wizard: how far each tool that runs jobs is (`missing`, `stopped`, `installed`, `unsupported`), its image, and the ways to install it ([below](#tools-and-images)) |
| `runtimes_status` | none | `RuntimesStatusReply`: `{"homebrew", "tools"}` | The same for the page about the runtimes, with paths, labels and health |
| `pin_image` | `{"reference"}` | `PinImageReply`: `{"reference", "message"}` | Asks the registry which version a base image has now, and answers the reference with that digest. Saves nothing |
| `credential_status` | none | `CredentialStatusReply`: `{"place", "credentials"}` | Which tokens are stored: `present`, `missing` or `locked`, the last with a `problem`. Never a token |
| `credential_set` | `{"forge", "name", "token"}` or `{"webhook", "token"}` | `CredentialSetReply`: `{"problem"?}` | Stores a token and lets the fleet use it ([below](#tokens)) |
| `credential_delete` | `{"forge", "name"}` or `{"webhook"}` | none | Removes a stored token. One that is not there is no error |
| `credential_repair` | none | `CredentialRepairReply`: `{"environmentMode", "total", "restored", "blocked", "gone", "verified"}` | Reads every stored token, where macOS can ask the user for access, and once more in a new process ([below](#tokens)). Never a token |
| `alerts_test` | `{"name"}` | none | Sends a test message to the saved webhook of this name, also while alerts are off. An error says why it did not arrive, without the address of the webhook |
| `bench_reports` | none | `BenchReportsReply`: `{"reports"}` | The benchmarks that left a report, the newest first: each a `runID` and `startedAt` ([below](#benchmarks)) |
| `bench_report` | `{"runID"}` | `BenchmarkReport` | The report of one of them, as `bench_status` has it in `report`. Any other id is an error: it is only compared, never part of a path |
| `containers_list` | optional `{"runtime"?}` (absent = the first one that is installed) | `ContainersListReply`: `{"runtime", "installed", "containers", "volumes"}` | All containers and volumes of a runtime on this machine, not only those of kinhin ([below](#containers)) |
| `container_start`, `container_stop`, `container_restart`, `container_delete` | `{"runtime", "id"}` | none | Changes one container and answers once it is done. Deleting one that runs stops it first |
| `volume_delete` | `{"runtime", "name"}` | none | Deletes one volume. One that a container uses is an error |
| `forge_probe` | `{"forge", "name", "scope"?, "instance"?, "allowInsecureHTTP"?, "token"?}` | `ForgeProbeReply`: `{"problem"?, "code"?, "repositories"?, "visible"?, "check"?, "strictRefusal"?}` | What a token sees, and whether it can serve the scope ([below](#tokens)) |
| `config_get` | none | `ConfigReply` | `config.yaml` as `text` and as values (`config`), its path, a `revision` that changes with it, and the `problem` when it does not load. Without a file, or one that cannot be read, the `revision` is `none` |
| `config_validate` | optional `{"text"?}` (absent = the file) | `ConfigValidation` | Whether a config loads: the document of `kinhin config validate --json`. A config that is wrong is an answer with `valid: false`, not an error. `unsupported` names the settings that this engine does not have: with one of them a config is `valid`, but no fleet starts from it |
| `config_edit` | `ConfigEditRequest`: `{"revision", "edits"}` or `{"revision", "text"}` | `ConfigEditReply`: `{"outcome", "config", "reloadProblem"?}` | Changes `config.yaml` and reloads it ([below](#editing-the-config)) |
| `doctor` | optional `{"checkTokens"?}` (absent = false) | `DoctorReply` | The document of `kinhin doctor --json`. `checkTokens` asks the forges |
| `isolation_status` | none | `IsolationStatusReply` | What isolates jobs and tasks on this machine ([below](#isolation)) |
| `task_list` | none | `TaskListReply` | The tasks of the config in its order, each with its settings, where it runs here, its next and last run. Also how the runs of the last 24 hours went, and the time zones a schedule can use |
| `task_detail` | `{"name"}` | `TaskDetailReply`: `{"summary", "runs", "storedSecrets", "secretsProblem"?}` | One task with its last 50 runs, the newest first, and which of its Keychain items have a value |
| `task_log` | `{"id"}` | `TaskLogReply`: `{"lines", "truncated"}` | The newest 500 lines of a run, also while it goes on. Empty for a run that printed nothing |
| `task_run` | `{"name"}` | none | Runs a task now, or lines it up. Answers once that is decided. A task that is running and has `concurrency: forbid` is an error, and so is one that is `unavailable` here, with its `placeProblem` and without a run |
| `task_cancel` | `{"id"}` | none | Stops a run of this daemon and does not wait for its end. Any other id is an error |
| `task_set_enabled` | `{"name", "enabled"}` | none | Lets the schedule start a task, or not |
| `task_save` | `{"task", "replaces"?, "secretValues"?, "revision"?}` | `TaskSaveReply`: `{"outcome"}` | Adds a task to `config.yaml`, or puts it in the place of the one that `replaces` names ([below](#saving-a-task)) |
| `task_preview` | `{"task", "replaces"?}` | `TaskPreviewReply`: `{"problem"?, "nextRuns", "storedSecrets", "secretsProblem"?, "placeProblem"?}` | What saving it would come to. Changes nothing |
| `task_analyze` | `{"path"}` | `TaskAnalyzeReply`: `{"task", "languages", "tools", "warnings", "warningReasons"?}` | Proposes a task for the project in a folder of this machine. Reads files only and runs nothing, not even git. Saves nothing. `warningReasons` has the same warnings with a `kind` and its values, for a client that translates them; only the Rust daemon sends it |
| `workflow_read` | `{"path"}` | `WorkflowReadReply`: `{"path", "name", "folder", "jobs"}` | Reads a workflow file of this machine and runs nothing of it ([below](#a-workflow-file)). Each of `jobs`, in the order of the file: `id`, `name`, `steps` (how many), `runsOn`, and `unsupported?`: why a test skips it |
| `video_projects` | `{"repository"}` | `VideoProjectsReply`: `{"repository", "videos", "outputPath", "music", "savedTracks"}` | The videos of a project on this machine ([below](#videos-and-their-music)) |
| `video_create` | `{"repository", "video"}` | `VideoProjectsReply` | Writes a first version of a video, as `kinhin video init` does, and lists the videos with it. Overwrites nothing |
| `video_music_search` | `{"query", "allowAttribution"?}` | `VideoMusicSearchReply`: `{"tracks", "warning"?}` | Looks for free music in Openverse and in the video image. The words go to Openverse |
| `video_music_add` | `{"repository", "video", "track", "volume"?, "allowAttribution"?}` | `VideoMusicAddReply`: `{"file"?, "lines"?, "credit"?}` | Saves a track in the project and has the video play it |
| `library` | optional `{"workspace"?}` (absent = the first one) | `LibraryReply`: `{"server", "signedIn", "account"?, "workspace"?, "recipes", "usage"?, "images", "problem"?}` | The image library of a workspace, and the images in the config of this machine ([below](#the-image-library)) |
| `library_sign_in` | none | `LibrarySignInReply`: `{"code", "page", "seconds"}` | Starts a sign-in to Kinhin Pro. The person opens `page` in a browser and compares `code`. One that went on before ends |
| `library_sign_in_status` | none | `LibrarySignInStatusReply`: `{"state", "problem"?}` | How it goes: `idle`, `waiting`, `signed_in` or `failed` |
| `library_sign_in_cancel` | none | none | Stops waiting for it |
| `library_sign_out` | none | `LibrarySignOutReply`: `{"warning"?}` | Deletes the token of this machine and ends the sign-in at the server. `warning` says when only the first was possible |
| `library_image` | `{"name", "workspace", "version"?}` (absent = the newest) | `LibraryImageReply`: `{"version", "content", "versions", "activity"?}` | One recipe, its versions, and what happened to it. `activity` is there for owners and admins of the workspace |
| `library_delete` | `{"name", "workspace", "imageOfVersion"?}` | none | Deletes a recipe with all its versions, or only the finished image of one version. Nothing on this machine changes |
| `library_save_plan` | `{"source", "guest"?}` | `LibrarySavePlanReply`: `{"image", "content", "canUpload", "secrets", "notes"}` | What saving an image of the config would send. Sends nothing |
| `library_use_plan` | `{"name", "workspace", "version"?, "localName"?, "download"}` | `LibraryUsePlanReply` | What using a recipe would change on this machine. Changes nothing |
| `task_check` | `{"task", "replaces"?, "secretValues"?}` | `TaskCheckReply`: `{"id"}` | Tries a task that is not saved, isolated as a run of it would be. `task_cancel` stops it |
| `task_check_report` | `{"id"}` | `TaskCheckReportReply`: `{"report"?}` | How a check went. No `report` while it goes on. This daemon keeps the last 32 |
| `toolchains_overview` | none | `ToolchainsOverviewReply`: `{"problem"?, "projectImages", "repos", "repoFileImages", "baseImages", "catalog"}` | What the jobs of each entry of `projects:` find installed, the images with it, and all that can be installed ([below](#toolchains)) |
| `toolchains_inspect` | optional `{"project"?, "ref"?}` (absent = every repository that `projects:` names, at its default branch) | `ToolchainsInspectReply`: `{"repos"}` | Reads the files of these repositories on their forges, and says which tools they need and the config lacks |
| `job_start` | `{"kind", "runtime"?, "method"?, "image"?, "part"?, "arguments"?, "timeoutSeconds"?, "scope"?, "confirmation"?, "path"?, "job"?, "repository"?, "video"?, "fast"?}` | `JobStartReply`: `{"id"}` | Starts long work on the machine and answers at once ([below](#long-work-on-the-machine)) |
| `job_status` | optional `{"id"?, "afterLine"?}` (absent = the newest, from its first line) | `JobStatusReply` or none | How far it is, and its output after a line; no payload when there was no job yet. Any other id is an error |
| `job_cancel` | `{"id"}` | none | Asks it to end and does not wait. One that has ended stays as it is. Any other id is an error |

- **Tasks:** they need no engine, only a config that loads. While it does not load, the tasks of the last good one go on. A change of `tasks:` counts within seconds, without
  `reload_config`. `masked` in a task is true when something in `run` or `env` looked like a credential and is hidden, so do not save those texts back.
  `place` says where the task really runs on this machine. `unavailable` comes with a `placeProblem`. `attempts` of a run that goes on is the try it is at.
  `reason.message` is for the user, and `reason.kind` with its numbers for a client that has words of its own.
- **A run that waits:** a run in Docker starts when there is room beside the runners. Until then its `status` is `running`, as in every version, and `waitingFor` says why it does not
  work yet. The field is absent once it does. `waiting` in a task of `task_list` counts such runs; they are part of `running`, so `running - waiting` of them work. `runningTasks` in `status` counts both.
- **The first run in Docker** on a machine builds the firewall of the containers, which takes minutes. The log of the run says so.
- **`eta_*`:** they need an engine. An `eta.sqlite` that cannot be used is an error of `eta_clear` and `eta_rebuild` in the Rust daemon, where Swift answers `ok`;
  `eta_status` then has no samples.
- **`estimatedDurationSeconds`:** with `eta:` on, the jobs and steps of `pipeline_detail` that are not over also say how long they typically take.

- **Secrets in `config_get`:** the config holds no tokens, but the address of a webhook can be one. Only its scheme and host are sent, and everything else that
  looks like a credential is masked. While the config does not load, every address is cut. `[REDACTED]` stands for each of them, and `masked` is then true. Values and comments
  are masked one by one: under a key such as `password` or `api_token` a value is hidden to its end, and so is all that is in it.
- **`config` in `ConfigReply`:** what the file says, by the keys of [config.schema.json](schema/config.schema.json); `docs/schema/README.md` says how the YAML is read. It holds
  only what is in the file: a key that is left out, and so has its default, is absent. Its strings are masked as in `text`. It is there beside a `problem` too, as long as the
  file is YAML with a value of the right kind under each key, so that a setup or a repair can go on from it. Otherwise it is absent, and in one rare case without a `problem`: when what has to be hidden is not one value, such as a known secret that goes on over two items of a list. Then only `text` can be shown.
- **What `doctor` leaves out:** `notChecked` names the parts of Swift's document that the Rust daemon does not check. They are absent, and `ready` says nothing
  about them. Parts that only a Mac has, such as `container`, are named on a Mac only. The check `daemon` is new: it fails while the daemon has no engine, and says why.
  On a Mac whose jobs run in Tart VMs there are the checks `tart` (or `tart-rollback`), `softnet` when it is missing and needed, `image`, `base-image` when `base_image` is set, and `image-NAME` for each of `images:`.
  On Windows there is `daemon-task` for the task that starts the daemon at logon. It fails when that is registered but does not run, is switched off or is gone.
  On every Mac there is `clt` for Apple's Command Line Tools. It fails only while Tart is used and does not work, and `detail` also says otherwise what is wrong with them.
  Each script that the config names for images has a check with the `action` `repair_provision_script`: `docker-provision-script`, `container-provision-script`, `container-provision-script-POOL`,
  `tart-macos-provision-script`, `tart-linux-provision-script` and `image-provision-script-NAME`. `host-agent` is there when a route needs host mode, with the `action` `install_host_agent` while an agent is missing.
  A check `room-POOL` fails when not one instance of that pool can ever fit on this machine, and `storage-KEY` when a folder that the config names cannot be used.
  `setupProblem` is the same reason as in `host_info`.
  `security.warnings` also says when a network of VMs shares addresses with another one of the Mac, seen only while a VM runs.
- **`hostRuntime`, `sandbox` and `security` in `doctor`:** the routes to the machine itself, the task sandbox, and what weakens isolation: a runtime or kernel with a known escape, plain http, and
  accounts that `strict` refuses. `hostRuntime` is absent when no route needs it.
- **More sections of `doctor`, as in Swift's document:** `storage` (`ok`, and `paths` with `key`, `path`, `mountPoint`, `ok`, `problem` and `fix`) when the config puts a folder elsewhere. On a Mac `tart` (`state`: `healthy`, `missing`,
  `killedOnLaunch`, `timedOut` or `broken`), `tartBaseImage` (`state`: `known`, `local` or `unknown`) and `container` (`state`: `ready`, `missing` or `broken`; `pools` when the config names some, each with `fits`), each only when the config
  uses it. `imageTotalGB` has the GB of the images for `tart`, `container` and `docker`, and `imagePrune` what `kinhin image prune` could remove. When a runtime could not list its images, both are named in `notChecked`, and what the others said is
  there. `security` has `softnetEnabled`, `softnetRequired` and `softnetInstalled` where jobs run in Tart VMs.
  `security.sharedCacheWritable` is true when a project has `share_cache` with `isolation: none`, and `security.isolation.sharedGuestsWithoutRunnerUsers` names the accounts whose runners share an instance and can read each other's
  credentials there. Both are absent in the answer of an older daemon: show them as not checked then.
- **`install` in `doctor`:** the copy of kinhin that answers: `source` (`deb`, `rpm`, `managed` for the archive, `msi`, `app`, `formula` or `unmanaged`), `path` and `version`. `missingDaemonBinary` is the program of the installed
  service when it is gone, and `pathCopies` the `kinhin` commands on the daemon's `PATH` when they lead to more than one program. `warnings` says both for the user. It is advice, so `ready` does not depend on it. Unlike Swift's it
  does not say whether there is a newer version, because `doctor` would have to ask the network: `kinhin update --check` does that. `notChecked` names it when the daemon does not know its own program.
- **`blockedTasks` in `doctor`:** the tasks that cannot run on this machine, and why. `ready` is false while there is one, or while an account can get no runner.
- **`toolchainCache` in `doctor`:** the folder with the downloads of `projects` that have `share_cache` (`root`), its size (`totalBytes`), and whether any project uses it
  (`sharedWithRunners`). Only on a Mac whose jobs run in Tart VMs; elsewhere it is absent.
- **`alerts` in `doctor`:** whether each webhook has the token that it names. Absent while `alerts.enabled` is off. `kinhin doctor --json` prints the whole document
  without asking a daemon.
- **Labels in `config_validate`:** without `labels:` in the config they are those of the machine: `macos` and its architecture on a Mac, the labels of the Linux
  instances elsewhere. The note about a missing macOS image comes on a Mac only.

### Why there is no engine
`setupProblem` in `host_info` and `doctor` is absent while there is an engine. The sentence for the user is the `startup` alert of `status`.

| `setupProblem` | Meaning |
|---|---|
| `config_missing` | There is no config file |
| `no_accounts` | The config names no account |
| `config_invalid` | The config cannot be read, or something in it is wrong |
| `unsupported` | The config asks for something that this engine does not have yet |
| `no_token` | No account has a stored token |
| `other` | Anything else, such as a token store that cannot be opened. Treat a value you do not know as this one |

When the file breaks while an engine runs, the engine goes on with the config it has. `status` then has an alert with the source `config`, until the file is good again or
the change is undone. `lastError` stays that of the engine if it has one. This alert is not sent to the webhooks.

A changed file that is good is not taken over by itself, as in Swift: whoever edits by hand saves more than once, and half of a change can be a valid config too. `configChanged` in `status`
is true as long as the file is not the one that the engine took over last, also when only a comment changed. Offer `reload_config` then. It ends no running job: the new engine goes on with the instances of the old one.
Only `tasks:` counts without it.

### A start that is tried again
When no account can connect, the fleet does not run, and the Rust daemon tries again by itself: after 30 seconds, then after twice as long each time, up to 5 minutes. This goes for a start at
boot and for one that a client asked for. Swift gives up after the first attempt.

- `running` is false meanwhile. `startRetryAt` in `status` is the time of the next attempt, and `lastError` and the alerts say what went wrong with the last one. It is absent when nothing is tried again.
- `start` tries at once, and so does a new token for an attached account. `stop` ends the attempts.
- `reload_config` and `config_edit` take the changed config over in any case, as there is no fleet to keep, and try with it at once. They answer `ok`; `status` says how the attempt went.

### Tools and images
`setup_status` and `runtimes_status` look at the machine each time. Both work without a config; then the image and the labels are the usual ones, or empty.

`pin_image` needs no config either. It asks without an account, so an image that is not public is an error, and so are a reference that already has a digest and a
registry that does not answer. `message` is for the user: `Pinned to sha256:…`.

- **`tools`:** one entry per tool this engine can use on this system. That is `docker`, and on a Mac also `appleContainer` and `tart`. Jobs on the machine itself need no tool before the first one, so they have no entry.
- **`image`:** the image of the runners. `ready`; `missing`, also when the one that is there is for another processor, which `problem` then says; `unclear` when nobody could
  look, always with a `problem`. That of `tart` is a VM on this Mac or an image in a registry. An answer never shows what is not known as fine.
- **`blocked`** and `unsupported`: the tool cannot run on this machine, and the text says why.
- **`options` and `installOptions`:** the same ways to install the tool, the best one first. `method` is what `kinhin setup repair docker --method` takes. `command` is absent when only the user can
  install it, from `manualURL`. `needsHomebrew` belongs to `command`; `homebrew` in the answer says whether it is there. `needsTerminal`: it asks for a password.

### Toolchains

`toolchains_overview` asks no forge. It answers without an engine too.

- **`repos`:** a `ToolchainsProject` for each entry of `projects:` in its order, and a last one without a `pattern` for every other repository. `source` says what the jobs
  get: `repoFile` for what the repository's own file says at the branch or tag of the job, `project` for the `specs`, `brew` and `stacks` of the entry, `none` for the plain
  `baseImage`. An entry with `repoFile` can have `specs` too: they count for a repository without such a file.
- **`images`:** each has a `name`, its `contents` and a `state`: `ready` (with `sizeGB` when Tart says it), `building`, `missing` (made before the first job that needs it),
  `failed` with a `problem`, or `unclear` with one when Tart did not say which images there are. An entry with `shareCache` has an image
  for each repository, so it lists none before the first job.
- **`repoFileImages`:** images that no entry has by itself, which is what a repository's own file asked for.
- **`projectImages`:** false where no job runs in a Tart VM. Then no image is made for a project.
- **`catalog`:** `category` is `languages`, `javascript`, `build`, `cloud` or `stacks`. `spec` is what to write into the config, and `defaultVersion` the version it then has.
- **`problem`:** the config does not load. Only `catalog` has something in it then.

`toolchains_inspect` takes seconds, or minutes for many repositories.

- **Who is asked:** only accounts whose scope covers the repository, with their stored tokens. `account` is the one that read it.
- **Bounds:** 100 repositories, 120 files of 256 KiB for each, and 100 seconds for all of it. What is left out has a `problem` and can be asked for by its name in `project`.
- **What comes out of a file:** names of the catalog, versions, and quotes on one line for `findings` and `unmatched`. Whoever can push to a repository wrote them: show them as text.
- **`recommended` and `missing`:** what the files need, and what of it `declared` does not have in any version. `recommendedYaml` is a file for the repository, empty when it needs nothing.
- **`problem`** is why a repository was not read; the others are there all the same. `repoFileProblem` is what is wrong in its own config file. `advice` is about Xcode, which is no toolchain.
- **An error** is only a config that does not load, a `project` that no entry is about, or a `ref` that is no name.

### Long work on the machine
A request may take 120 seconds and an image build takes up to an hour, so `job_start` answers with an id and `job_status` tells the rest. A job here is work on this machine, not a CI job.

| `kind` | Parameters | What it does |
|---|---|---|
| `install` | `runtime`: `docker`, `appleContainer` or `tart`. `method?`: one of the `options` of `setup_status`; absent = the best one | Installs the tool with Homebrew. For a Tart that is there without Softnet it adds Softnet |
| `start_container_service` | none | Starts the service of Apple's `container`, with the kernel that its makers recommend, and looks whether it works |
| `prepare_image` | `runtime`: `docker`, and on a Mac also `tart` or `appleContainer`. `image?`: a name in the config; absent = the main one | Makes the image of the runners again, as `kinhin image prepare` does |
| `install_sandbox` | `part?`: `engine`, the programs that sandboxed tasks need, or `users`, the sandbox users of a Mac; absent = `engine` | Installs what is missing and looks whether the sandbox works. When that takes root it installs nothing, and ends `failed` with the `command` for a terminal: always on Linux, and for `users`. On Windows and for what no installation helps with there is no `command` |
| `run_command` | `arguments`: the program and its arguments, one string each. `timeoutSeconds?`: 1 to 21600; absent = 1800 | Runs one command in a sandbox of its own ([below](#one-command-in-the-sandbox)) |
| `reset` | `scope`: `config`. `confirmation?`: the word `reset` | Deletes the config, the tokens, the logs and the state ([below](#a-reset-over-rpc)) |
| `test_workflow` | `path`: the full path of a workflow file. `job?`: the id or name of one job, which then runs without those that it needs; absent = all | Runs the jobs of the file in Docker, as `kinhin workflow test` does ([below](#a-workflow-file)) |
| `make_video` | `repository`: the full path of the folder of a project. `video`: a name from `video_projects`. `fast?`: `true` for a quick preview | Builds the video in a container, as `kinhin video build` does ([below](#videos-and-their-music)) |
| `save_library_image` | `save`: `{"source", "name", "workspace", "guest"?, "withImage", "allowSecrets", "force"}` | Saves the recipe of an image in the library, and with `withImage` the image too, as `kinhin recipe save` does ([below](#the-image-library)) |
| `use_library_image` | `use`: `{"name", "workspace", "version", "localName"?, "download", "build", "confirmation"}` | Writes the config and the setup script of a recipe. `download` fetches the finished image first, and `build` makes the image afterwards ([below](#the-image-library)) |

- **What a client can choose** is in this table. It never sends an address, a command only to `run_command`, and a path only to `test_workflow` and `make_video`. An image of the library is named, and the daemon knows the server.
- **A `kind` that this daemon does not have** is an error that names it: `this version of kinhin has no job 'dance': it does not know such work`.
- **One at a time.** A second `job_start` is an error that names the work that goes on. So is one that cannot work here: no Homebrew, a way to install that asks for a password, an image that the
  config does not have. What goes wrong later is a job with `state: failed`.
- **`state`:** `running`, then `succeeded`, `failed` or `cancelled`. Ask again until it is not `running`; treat a value you do not know as ended. `endedAt` is there from then on.
- **`lines` and `nextLine`:** send the last `nextLine` as `afterLine` to get only what is new. Lines are masked and have no escape sequences; of a progress bar the last state is one line. The daemon
  keeps the newest 2,000 lines, at most 256 KB. `droppedLines` says how many of those after `afterLine` are gone.
- **`problem`** says why it failed, and `command` what the user can run in a terminal instead. An image has no `command`.
- **After `job_cancel`** the commands end with all that they started, and what an image was being made in is removed. The image from before stays. The state is `running` until that is done. What Homebrew
  had installed by then stays. Work that was finished just before is `succeeded`.
- **An ended job** can be asked for as long as it is among the last 8. They end with the daemon and are forgotten: an id of an earlier daemon is an error.
- **A restart:** `machineJob` in `status` has the `kind` while a job goes on. `kinhin daemon restart` waits for it and then refuses, as for tasks; `--force` cancels it. During a drain `job_start` is an error.
  When the daemon ends, it cancels the job and gives it 8 seconds to clean up.

### Benchmarks
- **Reports:** `bench_reports` and `bench_report` read the files that `kinhin bench` and the app keep, also those of the Swift product: the newest 20 of this machine, with or without a daemon.
- **Dates** in both are ISO 8601 strings, as in `bench_status`.
- **While one runs**, `machineJob` in `status` is `benchmark`, so `kinhin daemon restart` waits for it. With `--force` it cancels the benchmark first and waits until the fleet goes on, so that the new daemon
  does not take its pause for one of the user. `job_start` does not take this kind: `bench_start` starts one.
- **`projectPath`** has to be a full path or begin with `~`: the daemon has a working directory of its own.
- **During a drain** `bench_start` is an error. When the daemon ends, it cancels the benchmark and gives it 8 seconds to remove what it made. The next benchmark removes what is left even then.

### One command in the sandbox
- **Where:** in the sandbox of a task with `isolation: shared` and `runtime: sandboxed`, with the profile `generic`: an empty folder that goes with the command, no network, and nothing of the
  user's home. `isolation_status` says what that allows, and whether it works here. Where it does not, on Windows for example, the job is `failed` and nothing has run. It never runs without.
- **`arguments`** are no text for a shell: `;`, `$` and `*` are plain characters, and the first one is a program, never a command of the shell. Send `["/bin/sh", "-c", "..."]` for a script. They
  have at most 65,536 bytes together. The daemon does not log them.
- **The end:** `succeeded` is exit code 0. Any other one is `failed`, with `the command ended with exit code 3` as the `problem`, and so is a command that took too long. After that, and after
  `job_cancel`, all that it started is gone before the state changes. Both outputs are in `lines`.
- **On a Mac** whose administrator has not allowed tasks to run as the user, `command` is what allows it.
- It leaves no run in the history of the tasks.

### A workflow file
`workflow_read` and `test_workflow` take the path of a file on the machine of the daemon. The rules are the same for both, and a file that breaks one is an error at once:

- **Whose file:** the file and the folder of its project have to belong to the user of the daemon. A link counts as the file that it leads to. Windows does not tell kinhin the owner, so there only what the
  user can read counts.
- **Which folder is read:** the nearest folder around the file with a `.git`, or the one that the file is in. `folder` in the answer of `workflow_read` names it. The root of a disk, the home folder
  and whatever holds it are refused, and so is a folder with more than 1,000,000 files or 16 GB.
- **What is mounted: nothing.** Each job gets a new Docker container with a copy of that folder at `/kinhin-workspace`. The copy has all of it, also `.git` and files that git ignores, such as `.env`. A link
  is copied as a link, so what it leads to outside the folder is not there. What a step writes stays in the container, which is removed after the job. **Tell the user:** the scripts of the file can read
  the copy and reach the internet.
- **How closed:** as the container of a `strict` runner: no access to this machine or its network, no tokens. If the fleet or any account of the config is `strict`, which is what counts without a word
  about it, Docker also needs a kernel of its own for its containers. Docker on macOS and Windows has none, so the job then ends `failed` and nothing has run. `isolation: shared` for all of them allows it.
- **The image** is `docker.image` of the config, or `kinhin-ci-linux`. One that is not there ends the job.
- **The file** has at most 1 MiB and 500 jobs, and its nesting has a limit too.

`workflow` in `JobStatusReply` is there for this `kind` only, also while the job goes on:

| Member | Meaning |
|---|---|
| `path` | The path as `job_start` had it |
| `jobs` | The jobs that were asked for, in the order in which they run: `id`, `name`, `state` (that of a pipeline step: `pending`, `running`, `succeeded`, `failed`, `skipped`, `cancelled`) and `durationSeconds?` once one ended |
| `outcome?` | `succeeded`, `partial`, `failed` or `skipped` once all jobs are done. Absent before, after `job_cancel`, and when a job got no container |
| `notices` | What the test left out or did in another way than a forge, in words. At most 200 |
| `unsupportedSkips` | Each job or step that was skipped because kinhin cannot run it, with the reason |

- **The end:** the job is `succeeded` only when `outcome` is. `partial` proves less than a pass, so it is `failed` too, and `problem` says so. A client that takes a partial result looks at `outcome`.
- **The output** of the steps is in `lines`, masked, as `kinhin workflow test` shows it.
- **After `job_cancel`** the container with all that runs in it is gone before the state changes.
- What a test runs and what it skips: [workflow-testing.md](workflow-testing.md#kinhin-in-rust).

### Videos and their music
`video_projects`, `video_create`, `video_music_add` and `make_video` take the full path of a project's folder on the machine of the daemon. The rules are the same for all of them, and a folder that breaks
one is an error at once:

- **Whose folder:** it and what is used in it have to belong to the user of the daemon, and a link must not lead out of it. Windows does not tell kinhin the owner, so there only what the user can read counts.
- **How large:** the root of a disk, the home folder and whatever holds it are refused. A file of a video has at most 1 MiB, and at most 20,000 entries of `.kinhin/videos/` are looked at.

| Member of `VideoProjectsReply` | Meaning |
|---|---|
| `videos` | The names in order, such as `launch` and `social/vertical` |
| `outputPath` | The folder that finished videos go to. It may not be there yet |
| `music` | For each video `video`, `track` (a file, a name, `off`, or `none` when its file does not say) and `volume?` |
| `savedTracks` | Each track that the project keeps: `file`, `title`, `creator?`, `license`, `source`, `page?` and `usedBy` (names of videos) |

- **Searching:** each of `tracks` has `id`, `title`, `creator?`, `license` as people write it, `source`, `builtIn` (it is in the image, and nothing is downloaded), `durationSeconds?` and `page?`, where a
  person can hear it. Only CC0 and public domain are found, and CC BY with `allowAttribution: true`. When Openverse does not answer, `warning` says why and only the built-in tracks are there.
- **Adding:** `track` is an `id` from the search, never an address: the daemon asks Openverse for the track again, and looks at its licence again. `volume` is 0 to 1.5. The file comes over HTTPS from a
  server on the public internet, has at most 50 MB and is saved with a `.json` that says where it is from. `file` names it, from the folder of the project.
- **`lines`** is there when kinhin did not change the file of the video, because it is JSON or not laid out in a way that it understands. Show them: the user adds them by hand. `credit` has to be shown
  with the video.
- **What a build mounts:** the folder of the project at `/project`, only to read, and two folders of it to write to, `.kinhin/videos/out` and `.kinhin/videos/.cache`. **Tell the user:** the container
  sees the whole folder, also `.env` and `.git`, runs the adapters of the project and can reach the internet. It gets no tokens. In Docker it has seven capabilities instead of the usual ones and cannot
  get more, and at most 4 processors, 6 GB and 4,096 processes. It shares the kernel, also when the fleet is `strict`.
- **The image** is that of this version of kinhin, or `KINHIN_VIDEO_IMAGE` of the daemon. It is pulled when it is missing. A client cannot choose it.
- **The end:** `lines` have the output of the tool, and the last one says where the video is. After `job_cancel` the container is gone before the state changes.

### The image library
The library keeps recipes for images in a workspace of Kinhin Pro, and finished images of Docker and Apple's `container` with them. The daemon talks to the service and keeps the token. A client never sees
the token, and cannot choose the server.

- **`library` answers without a sign-in too:** `signedIn` is then false, and `images` has what the config of this machine says. When the service does not answer or the sign-in ran out, `problem` says so
  and the rest is there as far as it is known.
- **`state`** of a recipe and of an image compares the two: `absent` (the config has no such image, or the library has no such recipe), `current`, `outdated` (the library has a newer version), or `changed`
  (the config has something else than the newest version). `localVersion` and `version` say which version this machine has.
- **`problem` of a recipe** says why this machine cannot use it, and that of an image why it cannot be saved.
- **`source`** names an image of the config, as `images` had it: `runtime`, and `name` for an entry of `images:` or a pool of `container:`.
- **`guest`** is only needed when kinhin cannot tell from the name of a Tart base whether it is `macos` or `linux`. The problem of that image says so.
- **`content`** is what a recipe has in it: `base`, `isPinned`, `tools`, `labels`, `script?`, `platform?` and `dockerInside`. In `script`, characters that a window would hide are spelled out. **Show it before
  the recipe is used:** it is a program that somebody else may have written, and it runs when the image is made.

**Saving:** show `secrets` of the plan. A job that finds any ends `failed` unless `allowSecrets` is true. `canUpload` is false for Tart, whose images are never uploaded, and an image that has software of
Apple in it is refused with `allowSecrets` too. `force` saves over a version that this machine has not seen.

**Using:** first `library_use_plan`. In its reply `config`, `script?` and `imageChange?` say what happens to the config, the file of the script and the local image: `add`, `replace`, `keep` or `by_hand`.
With `by_hand` the config stays as it is, and the person adds `configText`. Then `job_start` with the `version` and the `confirmation` of that plan, and the same `localName` and `download`. When the job
would do something else by then, it changes nothing and ends with the reason `changed`. The job does not reload the config:
send `reload_config` once it `succeeded`, so that a running fleet gets the new entry when its image is there.

`library` in `JobStatusReply` tells more about the two jobs:

| Member of `LibraryJobStatus` | Meaning |
|---|---|
| `phase?` | `reading`, `checking`, `uploading`, `downloading`, `loading` or `building`. Absent until the first of them |
| `doneBytes?`, `totalBytes?` | How far an upload or a download is |
| `version?` | The version that was saved. It is there also when the upload of the image failed afterwards |
| `refusal?` | Why the job ended `failed`, for a client that offers a way on: `reason`, `findings` and `latestVersion?` |

| `reason` | What a client can offer |
|---|---|
| `secrets` | `findings` says where they are. Take them out, or save with `allowSecrets` |
| `apple_software` | Save without the image |
| `conflict` | Somebody saved `latestVersion` meanwhile. Look at it, or save with `force` |
| `storage_full` | Delete a finished image of the workspace, or save without the image |
| `changed` | Show a new plan |

### A reset over RPC
- **First the plan:** without `confirmation` the job changes nothing. Its `lines` are what `kinhin reset` shows before it asks, and it ends `succeeded`. Show them, and have the user type the word.
- **Then the reset:** with `"confirmation": "reset"` the job shows the plan as it is by then and does it. Any other word is an error, and nothing starts. The daemon stays, without a fleet, and waits
  for a new setup. When something is left behind the job is `failed`, `lines` say what in those that start with `warning: `, and `command` is the one for a terminal. Once it deletes,
  `job_cancel` does not stop it.
- **Other scopes** of `kinhin reset` are an error that names the command: the daemon cannot remove itself (`daemon`, `all`), and the users of a Mac need an administrator (`sandbox`).

### Tokens
A token goes in and never comes out: no answer, error or log line has one, not even its first characters.

- **Whose:** an account, by its forge and name, or the webhooks with a `headers_keychain`, by that name. The account need not be in the config yet. `credential_status` lists the tokens of
  every account and webhook in the config, and for each forge that of the account with the forge's own name.
- **`credential_set`:** white space around the token is cut off. One that is empty or has white space in it is an error, and so is a store that does not take it. `problem` says that
  the token is stored but not in use, for example because the forge refused it. Do not call `replace_account_token` after it. A daemon without an engine tries to make one.
- **`credential_delete`:** an account that the fleet has attached goes on with the token it has until the fleet starts again.
- **`forge_probe`** stores nothing, and a token that does not work is an answer. Without `token` it takes the stored one. `problem`: the token is of no use at all, or nothing can be said
  about it. `repositories`: at most 300 names, and `visible` how many there are; both are absent when the forge did not list them. `check` comes with a `scope` only: whether the
  account could serve it, by the rules of the config file and then by connecting as the engine does.
- **`code`** in the answer of `forge_probe`: the kind of problem, for a client that has words of its own. Absent when the token works. Treat a value you do not know as `other`.

  | `code` | Meaning |
  |---|---|
  | `unreachable` | No answer came from the server: a wrong address, no network, a certificate that is not trusted |
  | `token_refused` | The server does not accept the token (401) |
  | `missing_permission` | The token is good, but may not do all that kinhin needs |
  | `not_found` | There is no such scope, or the token does not see it. Only with a `scope` |
  | `rate_limited` | Too many requests came |
  | `server_error` | The server failed itself (5xx) |
  | `no_token` | There is no token to try: none is stored, or it is empty or has white space in it |
  | `insecure_address` | The address is plain http. Nothing was sent |
  | `other` | Anything else, with the sentence in `problem` or `check` |

  Without a `scope` a list that fails takes a second look at the server to find the code.
- **Plain http:** without `allowInsecureHTTP` a server at an `http` address gets no token. `problem` then names `allow_insecure_http`. A server on this machine needs no consent.
- **`strictRefusal`:** why `isolation: strict` would give this account no runner here. A setup that ignores it ends with a fleet that runs no job, so offer `isolation: shared`.

- **`credential_repair`:** `total` counts the tokens that are still stored, `restored` those of them that can be read, and `blocked` names the others. `gone` names those that were there at
  the first look and not at the second. A name that starts with `legacy:` is an item of an older version. `verified`: the numbers are those of a new process, so the access stays. Without it only the
  daemon has read them, and the user may have to choose "Always Allow". With tokens from the environment `environmentMode` is true and there is nothing to repair. A repair can wait for the user
  for longer than an answer may take: it then goes on in the daemon, and a second one is an error until the first is over.

### Containers
Runtimes are `docker` and `appleContainer`. Nothing here touches Tart VMs.

- **`containers_list`:** `installed` can be empty, and `runtime` is then `docker` with empty lists. A container has `id`, `name`, `image`, `state` and `managed`, and where they are known `status` (Docker's
  words for it), `pool` and `usage` (only while it runs). `usage` of Apple's `container` has no CPU load at the first look, because that is a difference between two.
- **`managed`:** kinhin has a record that it made this container. Its name alone says nothing. When the records cannot be read, nothing is marked and nothing can be changed.
- **What an `id` is:** the whole `id` from the list. A name or a short form of an id is an error, and so is one that is not there any more, except while it is being deleted.
- **What is refused:** an instance of the fleet, with a text that names `delete_vm`, which also ends its job and removes its runner. And the container of a task or check that goes on, with a
  text that names `task_cancel`. One that a killed daemon left can be deleted.
- **Volumes** stay when a container is deleted, also those without a name. `volume_delete` is the only way to remove one.

### Isolation
`isolation_status` looks at the machine and at `config.yaml` each time. It also works without a config. A part that is absent was not checked, or is nothing that this system has: say so, and do not guess.

- **`engine`:** what the [task sandbox](tasks.md) needs, one check each, with the version that is there and the oldest that works. `engineInstallCommand` installs all of it, and is absent where there is no sandbox.
- **`profiles`:** what a task may reach with each profile: where it can write, what it cannot read, and which hosts it reaches. Absent on Windows, which has no sandbox.
- **`refusedAccounts`:** the names of the accounts that get no runner here, because `strict` cannot hold for them.
- **`accountRefusals`:** the same accounts, each with the `reason` in words and a `code`: `privateServer` (a strict container cannot reach the server), `sharedVirtualMachine` (all
  containers here share one), `noOneJobLimit` (the server lets a runner take more than one job), `widenedContainer` (the config gives its containers more than strict allows) or `outsideRunner` (its runner has to stay outside its guest, which is not served here). Absent when `config.yaml` does not load, as nobody knows the accounts then.
- **`gvisorInstalled`:** absent where gVisor cannot run.
- **`users`:** the sandbox users of macOS, what is wrong with them, and with the programs they need. Absent elsewhere. `doctor` has the same as `sandboxUser`, with `required` when a task runs as one.
- **`ownUserAllowed`:** whether a task may run in the sandbox as the user themselves. Always true on Linux, the consent of an administrator on a Mac, and absent on Windows.
  `allow_own_user_sandbox` changes it, and `capabilities` names it on a Mac only. macOS asks for an administrator each time, so give the call five minutes. A refusal that starts with
  `cancelled: ` means that the person did not agree, and nothing has changed.

### Saving a task
`task` has the shape of a task in `task_list`, with every field that is required there.

- **All or nothing:** the task is checked first, then the values of its secrets are stored, then the file is written. When one step fails, the values that were there before are back.
- **`revision`:** the one of the last `task_list` or `task_detail`. When `config.yaml` has changed since, `outcome` is `conflict` and nothing was saved: read the tasks again and ask the user.
  Without it, a change that someone made meanwhile is overwritten. The other outcomes are `saved` and `unchanged`.
- **`secretValues`:** `{"item", "secret"}` for each value, by the name of its Keychain item. The task has to name the item. A value is never sent back; `storedSecrets` says which items have one.
- **What was hidden:** a `run` or a value in `env` that comes back just as `task_list` showed it, with `[REDACTED]`, keeps what the file has. Anywhere else the mask is an error.
- **The file:** only the keys that say something else now are written, so comments stay. `reload_config` is not needed.
- **A new name:** a task that was switched off stays off. Its earlier runs stay under the old name.
- **`problem`** in a preview is why `task_save` would refuse it. `placeProblem`: it can be saved, but not run on this machine. `nextRuns` has the next three times at most.

### Editing the config
`config_edit` changes the file that `revision` names, the one of the last `config_get`. It takes either `edits`, which are made in order and saved all together or
not at all, or `text`, the whole new file.

| `action` | Fields | Effect |
|---|---|---|
| `set` | `values` | Sets keys from the top level: `{"action": "set", "values": [{"key": "docker.max_slots", "number": 4}]}` |
| `add` | `list`, `name`, `values`? | Adds an entry at the end of the list |
| `update` | `list`, `name`, `newName`?, `values`? | Changes an entry, or its name |
| `remove` | `list`, `name` | Removes an entry |

- **Lists:** `accounts`, `images`, `containerPools`, `routes` (their name is the `pattern`) and `webhooks`.
- **Values:** a `key` as in `config.yaml`, with dots between the levels, and one of `flag`, `number`, `text`, `list` and `shares`. Without a value the key is removed.
  Which keys can be edited is in `crates/kinhin-config/src/edit/keys.rs`; any other is an error.
- **What stays:** comments, order, quotes, line ends and unknown keys. An edit that cannot be made without changing something else is an error.
- **No file:** with the `revision` `none` the edits are made in the file that `kinhin config init` writes, and the result becomes the first `config.yaml`, which only its owner can
  read. A `text` is saved as it is. When a file has appeared meanwhile the answer is a `conflict`. With any other `revision` a missing file is a `conflict` too.
- **A file that is refused already**, such as one without `docker:` on Linux, can be mended or filled step by step. A change of it is saved when it brings in no new problem, although
  others stay: `config.problem` in the answer then says what is still wrong, and `reloadProblem` that it is not in use. A section that the change touches and that is still
  wrong is refused, because it could hide a second mistake.
- **`outcome`:** `saved`; `unchanged` when the file already says so; `conflict` when the file is no longer the one that `revision` names, and then nothing was
  written. `config` is always the file as it is now, in the form of `config_get`.
- **Errors:** a file that loads is never replaced by one that does not. A new value in `edits` with `[REDACTED]` is refused as well: it stands for a secret that `config_get` cut out.
- **`text` with `[REDACTED]`:** the text of `config_get` can be changed and sent back with its masks. The daemon puts each secret back where it was, or refuses the
  whole text with an error that names the place. A mask has to be:
  - under the same keys, and in a list in the entry with the same `name` or `pattern`. Other entries can come, go and change places;
  - in the same value as it was shown, with its host and its quotes. To change it, type all of it;
  - for a comment, in the same comment and the same section. It can be deleted.

  A list whose entries have no name must not change at all while it holds a mask. A mask under an anchor (`&`) that an alias (`*`) names is refused, as it would
  copy the secret; only the unchanged text is accepted then. So is a change that would show the secret, such as removing the webhook whose address a comment repeats. A file that is
  not YAML cannot get its masks back. No error quotes a hidden value.
- **`reloadProblem`:** the file was saved, but the daemon could not reload it and goes on as before. Do not call `reload_config` after `config_edit`.

Special cases:
- **Token methods** answer `ok` for an account the engine does not have (`replace_token` with no GitHub account included); the token is ignored and logged.
- **No engine** (defined in the handler, but the Swift daemon cannot reach it: a rebuild that fails keeps the previous engine): `cancel_tasks`, `drain`, `undrain` and `resume` still succeed when the task scheduler exists. `status` succeeds only
  while a task is running, answering `running:false` with a `startup` alert. Every other method answers
  `error: "no engine (rebuild failed) — fix the config and edit again"`.
- **`status` top-level fields** (nil fields omitted): `running`, `paused`, `draining`, `runningTasks`, `autoResume`, `pollInterval`, `currentPollInterval`,
  `configChanged`, `startRetryAt` and `machineJob` (Rust daemon only), `pollSlowdown`, `rateLimitResetAt`, `queuePolledAt`, `queueDepth`, `desired`, `capacityCap`, `jobCapacity`, `queueByRepo`, `queueByForge`, `queuedJobs`,
  (each `id` is there once and stays the same between two answers; when a server gives several jobs the same id, or none, the later ones end with `~2`, `~3` and so on, in the order of the queue; `image` is the image of the VM that a job gets, and `unservable` says why nothing starts for a job: in Swift only for a pinned one that no VM can run, in the Rust daemon also for any other one whose labels are not all on the runners of one pool),
  `runningByRepo`, `records` (array of `VMRecord`), `alerts` (array of `{source, message}`), `lastError`, `updatedAt`, `runtime`, `imageNotice`, `diskPressureNotice`,
  `host`, `capacityByRuntime`, `healing`, `forges` (array of `{account, forge, attributesByRepo}`, sorted by account: the
  forge accounts the engine serves; `attributesByRepo` is true when requeue and skip cover the whole forge rather than one repository). `host` (`{memoryUsedGB, memoryTotalGB}` and other usage) is omitted with `includeUsage:false`.

### The JSON Schema

[docs/schema/rpc.schema.json](schema/rpc.schema.json) (JSON Schema 2020-12) holds the envelope, every request and response type as a `$defs` entry, and
`x-methods`: for each method whether the daemon gates it (`gated`), its `request` type (`requestOptional` when the payload may be left out), and its `response` type
(`responseOptional` when the method may answer `ok` with no payload). A method with no `request` or `response` takes or answers nothing. A port generates its
types from it, or validates against it with `{"$ref": "#/$defs/<Type>"}`. Rules for reading it:

- A key is `required` exactly when the Swift property is not optional, so a nil field is absent from the payload and not required by the schema.
- Objects are open (no `additionalProperties: false`): a reader ignores keys it does not know (section 3). The contract suite checks them closed.
- `ReferenceDate` is a number and `ISO8601Date` a string (section 2). `Base64JSON` is text, not a nested object.
- `LogEntries` is the `logs` answer, an array of `LogEntry`. The daemon answers `bench_status` with the types under `BenchmarkRunStatus`, all with ISO 8601 dates.
- Enumerations (`VMPhase`, `ForgeID`, `RuntimeID` and the others) list every raw value of the Swift enum. A reader should treat a value it does not know as unknown, not as an error: a newer daemon may add one.

It is generated from the Swift types by `RPCSchemaExport` and never edited by hand; regenerate it as [docs/schema/README.md](schema/README.md) says. `RPCSchemaTests`
fails when the file is stale or does not match what the Swift encoders write, and `Tests/Contract` checks every request the daemon accepts and every answer it gives against it.

## 5. Where each payload type is defined
| Type | Source |
|---|---|
| `RPCRequest`, `RPCResponse`, `PingReply`, `TokenReplaceRequest` and the token variants | `Fleet/RPC/RPC.swift` |
| `StatusRequest`, `VMDeleteRequest`, `PipelineLogRequest`, `QueuedJobRequest`, `ForgeJobsRequest`, `HealingEventRequest`, `BenchStartReply`, `BenchStatusRequest` | `Fleet/Daemon/Daemon+Requests.swift` |
| `FleetStatus`, `FleetStatusAlert` | `Fleet/FleetStatus.swift` |
| `VMRecord` | `Fleet/VMRecord.swift` |
| `PipelineDetail`, `PipelineLog` | `Forges/Pipeline/` |
| `BenchmarkOptions`, `BenchmarkRunStatus` | `Benchmarks/` |
| `HealingSnapshot` | `Fleet/Healing/HealingSnapshot.swift` |
| `TelemetryStatus` | `Telemetry/` |
| `LogEntry` (the `logs` answer) | `Core/Log.swift` |

## 6. Errors
| Situation | Response |
|---|---|
| Unknown method, bad JSON, bad envelope | `{id:-1, ok:false, error:"undecodable request"}` |
| Known method, required payload absent or malformed | `ok:false` with the method's hint, below (a decode failure is logged server-side) |
| Optional payload malformed (`status`, `bench_status`, `bench_cancel`) | Read as absent |
| Operation failed | `ok:false`, `error` is the error's localized description (for example `reload failed: ...`, `restart failed: ...`) |
| Benchmark run or report unknown, or none running | `ok:false`, error contains `no benchmark run` (clients treat `bench_cancel` with this text as "nothing to cancel") |
| Handler exceeded 120 s | `ok:false`, `daemon timed out handling <method>` |
| Server cannot answer (limits in section 1) | Connection closed with no bytes; clients report a timeout or connection failure |

| Method | Hint |
|---|---|
| `delete_vm`, `pipeline_detail`, `pin_queued_job`, `unpin_queued_job`, `healing_approve`, `healing_dismiss` | `expected {"id": "..."}` |
| `pipeline_log` | `expected {"id": "...", "jobID": "..."}` |
| `requeue_queued_jobs`, `skip_queued_jobs` | `expected {"forge": "github"}` |
| `replace_token` | `expected {"pat": "..."}` |
| `replace_gitea_token`, `replace_forgejo_token` | `expected {"token": "..."}` |
| `replace_account_token` | `expected {"account": "...", "token": "..."}` |
| `job_start` | The seven forms that it takes |
| `job_status` | `expected {"id"?: "...", "afterLine"?: 0}` |
| `job_cancel` | `expected {"id": "..."}` |
| `bench_start` | `expected benchmark options` (every non-optional `BenchmarkOptions` field is required) |
| `bench_report` | `expected {"runID": "..."}` |

Client-side errors (not on the wire): socket missing ("is `kinhin daemon` running?"), path too long, timeout, response too large.

## 7. Behavior notes a port must keep
- Mutating methods are serialized in arrival order through one gate (the order of replies on their separate connections is not defined); `reload_config` holds the gate while it swaps the engine, so an overlapping mutation can
  never act on a detached engine.
- A timed-out request is **not cancelled**: stop, token swaps and deletes run to completion; only the late reply is discarded.
- `status` with no payload samples usage exactly as the first protocol version did; clients that omit the payload must keep working.
- `resume` also clears a drain, even one whose waiter has gone.
- `pipeline_detail` and `pipeline_log` answer `ok:true` with no payload when there is nothing to show; that is not an error.
- Token methods carry secrets in the payload. They are never logged; the socket's `0600` mode and the uid check are the only protection, which is why the
  transport must not be widened without an authentication scheme ([plan R6](plans/rust-flutter/research/README.md)).

## 8. Conformance checklist for another implementation
A new daemon or client passes when, against a temporary support directory:
1. `ping` returns `pong`, `protocol` 1, a version and the capability list, and a client with a 2 s deadline treats it as alive.
2. Every method in section 4 gives the documented payload shape and `ok` value, including the no-payload cases and the no-engine cases.
3. Unknown methods and malformed envelopes return `id:-1` and `undecodable request`; malformed payloads return the documented hint.
4. The 32-connection, 10 s request, 1 MB request and 120 s handler limits behave as in section 1.
5. A stale socket is replaced; a live socket, symlink or foreign file is refused; the directory and socket modes are `0700` and `0600`; a foreign uid is dropped.
6. A second daemon on the same directory fails on the lock.
7. Dates, base64 payloads, omitted optionals and `protocol` key naming round-trip with the Swift client and daemon in both directions.
8. Mutations are serialized; `reload_config` failure leaves the running engine and its config unchanged.

## 9. Verification

`Tests/Contract` (Node, no dependencies; [how to run it](../Tests/Contract/README.md)) starts a debug daemon in a temporary support directory with a
fake `tart` or `docker` and fake forges (Gitea and GitHub Enterprise) on 127.0.0.1, and checks sections 1 to 4, 6 and 7 and the checklist above. Every call it makes is also checked
against [the schema](schema/rpc.schema.json): a request the daemon accepts and an answer it gives must both fit their types (objects closed, so a field the schema
lacks fails). `scripts/check.sh` and CI run it against the Swift daemon, and the `Rust` workflow against the Rust daemon: with Docker on Linux and with Tart on macOS.

Not covered:

| Item | Why |
|---|---|
| Peer-uid check | Needs a second user account |
| No-engine answers | Unreachable in the Swift daemon (section 4) |
| `pipeline_log` with a payload | Needs a forge job log or a guest streaming output |
| Benchmark progress and reports | No fake guest answers, so a run is only started, read and cancelled |
| `delete_vm`, `stop` on runtimes other than Tart and Docker | The suite has a stand-in for these two only |
