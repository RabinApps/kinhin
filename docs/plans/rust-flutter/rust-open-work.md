# Open work on the Rust core

> **Status:** in progress since 2026-12-24.
> Everything the review of missing cases on 2026-12-24 found, cut into packages that one subagent can finish. The
> [README](README.md) sets the gates, and the sub-plans have the details. This page only says who can work at the same time.

## 1. How a package is done

1. One agent has one package, and no two agents change the same crate at the same time.
2. The agent ports the Swift tests first, then the code, with [the rules for every crate](rust-core.md#4-rules-for-every-crate).
3. The agent runs `scripts/rust-check.sh --package NAME`, and lints for Windows and macOS with `scripts/rust/cross-clippy.sh`.
4. The main thread reads the change, runs the whole gate, commits, pushes and waits for CI on the three systems. An agent
   does none of these.
5. A package that touches a job, a container or a file on disk is also tried for real, on its happy and its unhappy path.
6. A difference from Swift goes into the table of suspected bugs in the sub-plan of that part.

At most three agents work at once: each needs its own share of four cores and of the disk.

## 2. Done

| Case | How it was tried |
|---|---|
| A live log could show a secret on its unfinished line | Tests, and the log of a real job |
| A corrupt `fleet.json` could end a job that runs | A real job outlived `SIGKILL` and a corrupt file |
| A daemon forgot after a crash on macOS and Windows that its fleet ran | Tests; the real one ran on Linux |
| `healing` and `image:` were not served, and nothing said so | Tests, and the log of the daemon |
| `isolation: strict` for the whole fleet was refused | Two real jobs in two containers, neither reached the host |
| A live log could show a token that ends with its own first character | Tests, and the live log of a real job |
| A daemon that started on a full disk never started a runner | A real disk without a free byte, then with room again |
| Gitea hangs or is down while a job runs | A paused and a stopped Gitea; the job and the fleet went on |
| A clock that was a day ahead and is put back held runner starts, and repairs, for that day (Swift does too: `SpawnBackoff.swift`, `HealingBudget.swift`) | An engine with a date that jumps |

## 3. Wave 1: what exists, tried for real

| Package | Work | Exit | Crates |
|---|---|---|---|
| W1 Live suite, done | `scripts/rust/live-test.sh`: crashes, a server and a Docker that go away, a full disk, greedy jobs, `strict`, live output | One command runs all of it against a throwaway Gitea on Linux | `kinhin-fleet`, `kinhin-cli` |
| W2 Files shared with Swift, done | Build the Swift daemon on Linux. Each engine takes over the other's `fleet.json`, token file, ledger, run stamp and a job that runs | Both directions pass, and their files are kept as fixtures | tests only |
| W3 Tokens and pipe on Windows, done | A token store that only the user can read, and a named pipe that only the user can open | `kinhin daemon` and `status` talk on Windows in CI | `kinhin-core`, then `kinhin-daemon` |
| W4 Loose ends, done | Token errors keep their category, and tokens are read off the async threads. A job that ended is no longer shown on its instance | Tests in both crates | `kinhin-fleet`, `kinhin-daemon` |
| W5 Long run, done | Hours of jobs with a daemon that is stopped and continued, and a clock that jumps, as after sleep | No growth of memory, open files or containers | tests only |
| W6 Forgejo, done | The live suite on Forgejo 11 and 15 | Same results as Gitea, apart from what Forgejo 11 cannot do: it keeps every runner, and `strict` needs the runner that kinhin builds | tests only |

- The tests of W3's pipe and token store pass on Windows in CI, and the MSI's test talks to the installed daemon there. Nobody has tried it on a PC.
- Docker on macOS and Windows needs a real machine: GitHub's hosted ones cannot run Linux containers there. W1 has to run on
  both before [G6 and G7](README.md#7-gates).
- The macOS Keychain is [done](09-macos-helper.md#who-may-ask-for-a-token), in Rust. A debug build still takes tokens from the
  environment only.

## 4. Wave 2: forges and runtimes

First one agent makes room in the shared parts: the HTTP cache and the long poll in `kinhin-forges`, and more than one
runtime in `kinhin-fleet` (routes, budgets, the warm pool, projects). Then these can go side by side:

| Package | Work | Crates |
|---|---|---|
| F1 GitHub, written | Done in Docker and in host mode, with classic runners and with [scale sets](04-forges.md#scale-sets-in-rust), against a mock server. Still to do: a real GitHub | `kinhin-forges`, `kinhin-bootstrap`, `kinhin-fleet` |
| F2 GitLab, Buildkite, written | Done in Docker. GitLab runs real jobs with GitLab CE (2026-12-26); Buildkite was tried against a mock server only. Still to do: gitlab.com and a real Buildkite ([what is left](04-forges.md#the-other-forges-in-rust)) | `kinhin-forges`, `kinhin-bootstrap`, `kinhin-fleet` |
| F3 Azure DevOps, Bitbucket, written | Done in Docker, against a mock server. Bitbucket also in host mode, not on Windows. Still to do: both on a real server, also Bitbucket under `strict`, which is written ([what is left](isolation-parity.md#what-is-left-of-package-9)) | `kinhin-forges`, `kinhin-bootstrap`, `kinhin-fleet` |
| F4 Kinhin Relay, usable | A machine signs in, takes jobs and has its commands, tested against a stand-in server; GitLab's jobs also with a real Relay. Still to do: caches, `local-network`, the connection in `status`, the app, and a try with GitHub's jobs from a real Relay ([what is left](04-forges.md#kinhin-relay-in-rust)) | `kinhin-fleet`, `kinhin-cli`, the app |
| R1 Host mode, done for Gitea, Forgejo, GitHub, GitLab and Bitbucket | GitLab's runner was downloaded by the command and ran a real job on Linux (2026-12-26). Still to do: a real download of the other agents by the command, a real job on macOS and Windows, and one of GitHub and Bitbucket on any system ([what is left](04-forges.md#the-other-forges-in-rust)) | `kinhin-runtimes`, `kinhin-bootstrap` |
| R2 Apple container, Tart | Real `shared` jobs of a Gitea ran in Tart VMs and Apple containers on a Mac on 2026-12-25 ([results](macos-windows-test-plan.md#513-results-of-tart-and-apple-container-with-the-rust-engine)). Several strict runners share a macOS VM, so far only with stand-ins. Strict Bitbucket keeps its runner outside both, so far with stand-ins. Still to do: a real strict job of any forge, and that on a real Mac ([what is left](isolation-parity.md#what-is-left-of-package-9)) | `kinhin-runtimes`, after R1; `kinhin-bootstrap`, `kinhin-fleet`, `kinhin-daemon` |
| R3 Images, done for Docker, Tart and Apple container | The bakes passed on a Mac on 2026-12-25. Still to do: toolchain installs and GitHub's agent on a network that reaches their downloads, and a first bake of an image for a project, also with `share_cache` ([Docker](05-runtimes-images.md#docker-images-in-rust), [Tart](05-runtimes-images.md#tart-images-in-rust), [Apple container](05-runtimes-images.md#apple-container-images-in-rust)) | `kinhin-images`, after R2 |
| R4 Windows containers, written | Jobs of every forge but Bitbucket through Docker with Hyper-V isolation, images and a switch in the app. Real Gitea jobs and the real runners of the others pass on GitHub's Windows machine. Still to do: a real job of the other forges, Windows 10 and 11, the license of the images, a firewall so that `strict` can run them, tasks and benchmarks ([Windows containers](14-windows-host.md#windows-containers)) | `kinhin-runtimes`, `kinhin-bootstrap`, `kinhin-fleet` |
| R5 Hyper-V VMs, started | The VMs are written, and a fleet runs GitHub jobs in them. CI makes, restarts and removes a real one without a Windows in it, and attacks the network rules from inside a small Linux. `kinhin image prepare --hyperv` makes a base disk. Still to do, on a Windows 11 Pro PC: a base disk, a VM with a Windows in it, a real job, and the attack. `strict` also waits for a fix: a strict VM can pose as the PC to other VMs with forged ARP. Also the Flutter app and the license ([steps](14-windows-host.md#hyper-v-vms)) | `kinhin-runtimes`, then `kinhin-domain`, `kinhin-config`, `kinhin-fleet`, `kinhin-images` |

The exit of each is in [04](04-forges.md) and [05](05-runtimes-images.md).

## 5. Wave 3: features, config and commands

| Package | Work | Crates |
|---|---|---|
| E1 Healing, written | Done: checks, repairs, approval over RPC, Ollama. What it cannot do yet is in [07](07-features.md#healing-in-rust). Still to do: a real Ollama, and a real download of the agent | `kinhin-fleet`, `kinhin-features` |
| E2 Queue ETA, written | Done: the history file, recording, rebuild, the estimates and the RPC methods. Each forge lists its finished jobs ([rust-core](rust-core.md#queue-eta)) | `kinhin-forges`, `kinhin-cli` |
| E3 Tasks | Done: the schedule, the runs on the host and in Docker, secrets, alerts, and the RPC methods to look at tasks and run them ([what differs](07-features.md#tasks-in-rust)). Also done: `task_save`, `task_preview`, `task_analyze`, `task_check`, `task_check_report`, the `task` commands, and `isolation: none` on Windows. Still to do: the templates, and real runs on a Mac and on Windows (Linux with a real Docker works) | `kinhin-features`, `kinhin-daemon`, `kinhin-cli` |
| E4 Telemetry and alerts | Same names as Swift. Done: the webhooks, `kinhin alerts` and [telemetry](07-features.md#telemetry-in-rust). A real OpenTelemetry Collector gets all of it over HTTP and gRPC, also after it hung during a job (2026-12-26). Still to do: a commercial backend | `kinhin-features`, `kinhin-cli` |
| E5 Doctor, caches, benchmarks | Same reports as Swift. `doctor` is done: `notChecked` names only what it could not look at this time. Benchmarks are done ([what differs](../../benchmarks.md#kinhin-in-rust)); still to do: a real run of the suites `xcode`, `toolchains` and `video` | `kinhin-features` |
| E6 Config | Done: the migrator, and editing `config.yaml` and the music of a video. Nothing of Swift's editors is missing: `Edit::SaveTask` adds a task and also changes one, and the only editor of workflows belongs to `workflow route` (E7) | `kinhin-config` |
| E7 Commands | Every command of `kinhin`, with the same output. Done: all but `video record` ([what differs](08-cli.md#what-exists)) | `kinhin-cli`, after the feature of each |

These came from the [comparison with the Swift product](parity.md). X1 and X2 come first, because the Flutter app cannot be used on a clean machine without them.

| Package | Work | Crates |
|---|---|---|
| X1 Daemon as a service | `daemon install`, `restart` and `uninstall`: LaunchAgent, systemd user unit, Windows. Waits for the daemon's answer and prints why it failed. Done; on [Windows](08-cli.md#the-daemon-on-windows) the MSI brings the launcher, and its test installs, restarts and removes the task on GitHub's machine. Still to do: a logon on a real PC | `kinhin-cli` |
| X2 Methods of the app | In this order: `host_info`; `config_get`, `config_edit`, `config_validate`; `credential_*`; `setup_*`; `job_*`; the rest of [What the RPC lacks](flutter-design.md#what-the-rpc-lacks). An edit also reloads the engine, and its answer tells "saved but not applied" from "refused". Done: the daemon carries out every method of the schema, and the app calls all it needs. `allow_own_user_sandbox` is for a Mac only. Still to do: [the tries on real machines](#the-methods-for-long-work). The app finishes the setup with `config_edit` and `start`, so it needs no `setup_finish` | `kinhin-daemon`, after E6 |
| X3 Usage and image notices | Done: the CPU and memory in use by the machine and the containers, in `status`. And newer versions of the image, as the alert `image-update`, a repair or a bake of its own. `imageNotice` says which images for projects are being made, or why one could not be | `kinhin-fleet`, `kinhin-daemon` |
| X4 Update | Done against a stand-in server: `kinhin update`, as [11](11-packaging-release.md#linux-and-windows) says. The app has the button. Still to do: a release that lists and signs the packages, and a run on Windows | `kinhin-core`, `kinhin-cli` |
| X5 Support | Done: `issue`, the support bundle as `doctor --bundle`, `config export` and `import`, `keychain-verify`, and `setup repair` for Docker, Apple container and Tart ([what differs](08-cli.md#what-exists)). `setup status` has every row of Swift's. Still to do: a run of `auth repair` and `setup repair` on a Mac | `kinhin-config`, `kinhin-cli` |
| X6 Sandbox | Done: the policy side of `Sandbox/`, with the rest in the helper ([09](09-macos-helper.md)). Its attacks held on Linux in a container and in a VM with macOS. Still to do: [hiding kinhin's own environment](09-macos-helper.md#the-environment-of-kinhin-itself) on a Mac, and the Swift tests that are not ported | `kinhin-features`, after R2 |
| X7 Workflow, Mobile, Video | [07](07-features.md). Done: the test of a workflow file, as `kinhin workflow test`, `workflow_read` and the job `test_workflow`. `kinhin workflow route` and `kinhin mobile init`. And `kinhin video` but for `record`, the `video_*` methods and the job `make_video`. Still to do: `record`, which needs the helper on macOS, and a run with the real video image | `kinhin-features`, after E5 |

### The methods for long work

Built: `job_start`, `job_status` and `job_cancel`, as [rpc-protocol.md](../../rpc-protocol.md#long-work-on-the-machine) says. Swift's app does this work itself, one action at a time, with a Cancel
button and no way to run one again but to start it anew. The names stay `job_*`, although a job is also one of a forge: the design and the code of the Flutter app use them.

- **Where:** `machine_jobs` in `kinhin-daemon`. It has the state, the output and the work, which goes through the same code as `kinhin setup repair` and `kinhin image prepare`.
- **`install`** only works where a choice has a command and does not say `needsTerminal`, so on a Mac with Homebrew.
- **`prepare_image`** makes the images of Docker, Tart and Apple's `container`.
- **`install_sandbox`, `run_command` and `reset`** are built too. The command runs through the executor of sandboxed tasks, because the CLI has no command for a single one, and a reset is only
  that of the config: the daemon cannot remove itself. The app lets the CLI beside it do all resets, which also works without a daemon.
- **`test_workflow`** is built, with `workflow_read` for the sheet of the app. The app calls both.
- **`make_video`** is built, with `video_projects`, `video_create`, `video_music_search` and `video_music_add` for the sheet of the app, which calls them.
- **`prepare_image`** passed on a Mac with a real Tart and Apple `container` (2026-12-25). **Not tried yet:** `install` with a real Homebrew, and `start_container_service`.
- Running a CI job again or cancelling it is the forge's work. Neither app offers it: `cancel_tasks`, `task_cancel` and `delete_vm` are what there is.

`doctor` of E5 answers over RPC with the fields of `kinhin doctor --json`, among them `ready` and `checks`: the app's Shortcuts read them. `replace_token` replaces the token of
the GitHub account, as in Swift.

E1 and E2 share `kinhin-fleet`, and E3 to E5 share `kinhin-features`, so each group is a line of its own. After this wave the
engine can run next to Swift in shadow mode, which is what [G2](README.md#7-gates) asks for.
