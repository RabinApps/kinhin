# Parity with the Swift product

> **Status:** compared on 2026-12-24, feature by feature, from the source of both; what was built since is corrected up to 2026-12-27.
> The replacement does everything the Swift app, daemon and CLI do; only the design of the app differs (Alex, 2026-12-24). This page lists what is missing and who
> closes it. Remove a row when it is done. The methods that the app needs are in [What the RPC lacks](flutter-design.md#what-the-rpc-lacks).

## 1. Updates and Shortcuts

| Feature | Built | Works with today's Swift daemon | Waits for |
|---|---|---|---|
| Updates of the macOS app (Sparkle, same feed and key) | Yes, not tried on a Mac | Yes, no daemon needed | A signed release build ([11](11-packaging-release.md#updates)); the build for tests exists |
| Restart of the old daemon after an update | Yes, not tried on a Mac | Yes | A run on a Mac: the packages put the CLI in the bundle ([11](11-packaging-release.md#the-packages-as-they-are-built-now)) |
| Updates on Linux and Windows. New: the Swift app has none there | Yes ([how](flutter-architecture.md#updates-on-linux-and-windows)). Tried on Linux with a stand-in for the CLI; not tried on Windows | No, it needs the Rust CLI beside the app | A signed release with the packages of both, and a CLI with the key ([11](11-packaging-release.md#linux-and-windows)) |
| Shortcuts and Siri: status, start, stop, pause, resume, delete a VM, diagnose a VM | Yes, not tried on a Mac | Yes | Nothing |
| Shortcuts and Siri: turn auto-resume on and off | Yes, with the Rust daemon; not tried on a Mac | No | Nothing |
| Shortcuts and Siri: run diagnostics | Yes, with the Rust daemon; not tried on a Mac | No | Nothing |

## 2. The app without a daemon

The Swift app installs, starts and repairs the daemon through the CLI in its bundle, and it checks the machine's health itself. The Flutter app does the first part in the
same way ([how](flutter-architecture.md#the-daemon-on-this-machine)); the packages put the CLI in the bundle ([11](11-packaging-release.md#the-packages-as-they-are-built-now)), and none is released yet.

| The app needs | From the CLI | In the app |
|---|---|---|
| Attach at launch, wait a minute for a daemon that starts, else install it; say why it failed | `daemon install` | Done |
| Restart a daemon of another version, also by itself after an update; `ping` tells its version | `daemon restart` | Done |
| Remove the daemon; reset | `daemon uninstall`, `reset` | Done with both CLIs. Not tried with the Swift one |
| Setup on a machine without a config | A daemon that starts in setup mode, which the Rust one does and the Swift one does not | Done: the app installs the daemon first, and its wizard makes the config, stores the tokens and starts the fleet. Tried on Linux with a real Gitea |
| Install a tool, build an image, start Apple's container service | Nothing | Done with the Rust daemon (`job_*`). A build with Docker was tried on Linux; installs, Tart and Apple container were not tried on a Mac. An install that asks for a password is a command to copy. For a daemon without `job_*` the wizard and Runtimes give the command for a terminal |
| Health check while the daemon is down | `doctor --json` | Done with the Rust CLI. The Swift one prints another document |
| The `kinhin` command in the user's path | Nothing | Done on macOS and Linux. On Windows the installer does it |

## 3. Work that no package had

[rust-open-work.md](rust-open-work.md) has a package for each of these now.

| Swift feature | Package |
|---|---|
| `daemon install`, `restart` and `uninstall` on the three systems | X1 |
| CPU and memory use in `status`; checks for newer images and their notice | X3 |
| `kinhin update`, with the check of the signature | Done, not tried with a real release |
| `issue`, and the support bundle (`doctor --bundle`) | Done |
| Sandbox: users for a job, the sudoers rule, running as your own user ([details](#4-isolation-and-sandboxes)) | X6 |
| `kinhin video record` | X7 |

- **Tasks:** New Task, the gallery and the change of a task (new: the Swift app has none) save with the Rust daemon, tried on Linux with a variable, a secret and every refusal. "Choose a File or Folder…" and "Check"
  use `task_analyze` and `task_check`, tried with folders, a script, checks on the machine itself, and a daemon that dies during one. A check in Docker is not tried. Neither app deletes a task; that is done in `config.yaml`.
- The Foundation Models healing advisor stays, as a call of the macOS helper, and Video and Mobile are part of the first release. The plan had left both open.

## 4. Isolation and sandboxes

Compared on 2026-12-24. The Rust daemon runs jobs in Docker, on a Mac in Tart VMs and Apple containers, on Windows GitHub's in Hyper-V VMs (never yet with a Windows in one), and for GitHub, GitLab, Gitea, Forgejo and Bitbucket on the machine itself. It refuses a config with a setting for anything else, such as
`projects` with `toolchains` or a cache where there is no Tart, or `container` where that does not run (`Unsupported`), so nothing runs there with less isolation than the file asks for.

### By feature

"Works" means tried on Linux with the Rust daemon, unless it says otherwise. The other pages run against the fake.

| Feature | In the Swift app | In the Flutter app | Rust daemon and CLI | Missing, and who closes it |
|---|---|---|---|---|
| Level of the fleet, each project and route (`isolation:`) | Shown, changed in the file | The same. The YAML editor can change it. Works | Has it, `projects` too | None |
| Level of each account | Picker on Isolation | The same; also on Accounts and in the setup when strict refuses the account. Works | Has it | Nothing |
| Runners per VM, and what holds it at 1 | Runtimes and Isolation | The same. Works for the setting | Keeps a strict container at one runner. Strict runners share only a macOS VM ([how](05-runtimes-images.md#tart-in-rust)), so far with stand-ins | Try it on a Mac |
| An account that strict cannot serve | Isolation and the alert on Fleet. The wizard and Accounts say nothing | The same, and the wizard and Accounts say it with the daemon's reason, also before the fleet runs. `shared` stands next to it and is never chosen for the user. It is not offered when a project or route asks for `strict`, or when the app does not know the code. Works | Sends the alert `isolation`, and says why in `strictRefusal` of `forge_probe` and in `doctor`. `isolation_status` names the accounts, each with a code and the reason (`accountRefusals`) | See [what strict refuses](#what-strict-refuses) |
| Pools that strict refuses: Docker on macOS and Windows, a container pool with Docker inside or with flags that widen it | The alert on Fleet, and `doctor` | The alert, with a button to Isolation | The alert and `doctor` name `docker` and the pool | None |
| Jobs on the machine itself: consent, badge "unisolated", what a sandbox would block | Add route, Fleet, Runtimes, Isolation, Diagnostics | The same words, and the consent is never ticked for the user. It is `consent: true` on the route in `config.yaml`. On Linux and Windows the consent and its warnings also say that a job can read kinhin's tokens, and use Docker if the user can. Works | Refuses a route without consent, and one with `shared` or `strict`. A strict fleet starts no host runner (alert `host-sandbox`). GitHub, Gitea and Forgejo have host routes, GitLab too unless it is strict, and Bitbucket on macOS and Linux. For other forges the refusal names the account, and the app shows it as it is | Nothing in the app |
| `runner_sandbox` | Shown | Shown | Uses it, in Linux Tart VMs only | Try it on a Mac |
| gVisor for strict containers (`docker.runtime_sandbox`) | A switch that cannot be used; it says that there is no such setting, though there is one | The switch shows what the file says, and whether `runsc` is there. Works | Uses it, starts no strict container without `runsc`, and says whether it is there | Nothing |
| Network of a strict container | `docs/isolation.md` | The same | Firewall for strict Docker on Linux and for strict Apple containers, probed from inside; Softnet for strict Tart VMs | A real strict job on a Mac |
| Toolchain cache: not mounted, a private copy, or writable | Text | The same text | Has it for Tart VMs ([05](05-runtimes-images.md#images-for-single-projects-in-rust)). Refuses `toolchain_cache` without Tart | Try it on a Mac |
| Where a task runs: VM, Docker, Sandboxed, None with its warning and consent | New Task, the list, the open task | The same words. The badge is the daemon's `place`, and a place that the app does not know is shown by its name. Works | Runs them in Docker and on the machine itself. On Linux and a Mac also in the sandbox, once its programs are there. A VM or an Apple container is `unavailable`: a run of it fails, and nothing starts | Tasks in Tart VMs and Apple containers. No package has them yet |
| Sandbox engine, profiles, read rules, hosts | Isolation: srt, Node.js, ripgrep | The same, on Linux with bubblewrap and socat. An older daemon: "Not checked". Works on Linux | `isolation_status`, with the command that installs what is missing. On a Mac the app runs it (`install_sandbox`); on Linux it takes root, so the app shows it | A Mac (X6) |
| Tasks in the sandbox as your own user | Switch; an administrator agrees each time | The switch only when `ping` lists `allow_own_user_sandbox`, else whether it is on. It waits up to six minutes and says that macOS asks; "cancelled" is no error. Not on Linux, where these tasks always run as the own user. Tried with a fake only | Has it (X6, [09](09-macos-helper.md)). Linux needs no consent | Try it on a Mac |
| Sandbox users: state, command to install or repair | Isolation, New Task, Settings | The same, else "Not checked". Tried with a fake only | `kinhin sandbox setup`, `status`, `uninstall` (X6, [09](09-macos-helper.md)) | Try it on a Mac |
| Remove the sandbox users | Settings, and a reset of everything after a question of its own | Settings, Isolation and the reset show the command for Terminal, with a button to copy it: `sudo "$(command -v kinhin)" sandbox uninstall` | `kinhin sandbox uninstall`, in a terminal. `reset` leaves them and says so | Try it on a Mac |
| Health of the sandbox | Diagnostics → Isolation | The same. Health also shows the sandbox users (`sandboxUser`), jobs on the machine itself and the tasks that cannot run. What `doctor` lists in `notChecked`, or an older daemon leaves out of `security`, shows "Not checked". Works; the sandbox users with a fake only | Checks `sandbox`, `sandboxUser`, `security`, `hostRuntime` and `blockedTasks`, with Softnet, shared guests and the shared toolchain cache in `security` | None |
| The hostile tests of the sandbox | "Tested live" on Isolation, a row on Diagnostics | The same for a Mac with sandbox users. On Linux both say that it held in a cloud container, and that no physical machine was tried | 18 of 18 held in a cloud container | Run them on a physical Linux machine (X6) |
| Hardening of the daemon's own process, runs without `launchd`, putting `launchd` back after an `xcode` run | In the daemon | Not the app's work | None | X6, [09](09-macos-helper.md) |

### While the daemon stops or changes

| What happens | Swift | Flutter app and Rust daemon |
|---|---|---|
| Restart, update, a daemon of another version | Waits for tasks and for instances that start, up to two minutes. Tasks that still run keep the old daemon | The same, also in the app, which then says how many tasks run |
| A job on the machine itself | Goes on | Goes on: a process of its own looks after the runner |
| Uninstall, reset | Asks, stops the fleet, cancels its jobs | The same questions |
| Quit of the app | The daemon and its jobs go on | The same |
| `cancel_tasks` | Cancels them | The same |

### By system

| | macOS | Linux | Windows |
|---|---|---|---|
| Strict jobs | Tart VM, Apple container. Not Docker. The Rust daemon has both; on a Mac their tests passed, but no strict job of a forge has run | Docker, with the firewall | None: Docker there has one VM for all |
| Jobs on the machine itself | With consent | With consent | With consent; not tried |
| Sandboxed tasks | Seatbelt; strict ones as a sandbox user | bubblewrap, as the own user only; `strict` is refused | None. The app shows no sandbox there |
| Permission for tasks as your own user | A file that only root can write | Not needed: these tasks always run as the own user | None |
| Tried with this app | No | Yes, also the sandbox: with its programs missing, and with all of them there | No |

### What strict refuses

A strict container cannot reach a private address. So a Gitea on the same machine or in the LAN gets no runner under `strict`, which is the default, and its jobs wait. In the Swift
app the setup ends well and only the alert on Fleet tells. The Flutter app says it in the account's card, in the last step of the setup and on Isolation, with the level to choose next to it. It never chooses for
the user.

The app takes this from the daemon's alert and works it out from the file (`IsolationOverview.refusedServers`, `privateHost`), because the setup has no fleet yet. Tests compare both with the daemon's source.

Both daemons serve an account on a private server when a route sends its jobs to the machine itself. Both also refuse, or serve in a container only, a Gitea older than 1.24 or Forgejo
older than 15; the Rust daemon names it with the code `noOneJobLimit` (`crates/kinhin-fleet/src/refusals.rs`).

### Methods the app needs

The types are generated from the schema. Every method fails as others do: `error` in English, and a `code`.

**`isolation_status`**, no parameters. The Rust daemon has it. It must fail, or leave a field out, when it could not look. It never guesses `true`.
The app already takes a missing `engine`, `profiles` or `ownUserAllowed` for "Not checked", once the schema allows it.

| Field | Type | Meaning |
|---|---|---|
| `engine` | list of `name`, `ok`, `detail`, `minimum?` | The programs of the sandbox. `detail` is the version, or why it cannot be used |
| `engineInstallCommand` | text | Installs what is missing. The app shows it only while a check fails |
| `profiles` | list of `name`, `writable`, `unreadable`, `hosts`, `opensSharedTemp` | `generic` and `node`, and `xcode` on a Mac; never empty. Paths with `<run>` and `~` |
| `users?` | `installed`, `ok`, `users` (`name`, `uid`, `busy`), `problems`, `toolProblems`, `fix?`, `perTaskUsers?` | Only on a Mac. `fix` is the command to install or repair them; the app shows it as it is. Without `perTaskUsers` nobody checked |
| `ownUserAllowed` | flag | On a Mac whether the file that only root can write is there. Always `true` on Linux |
| `gvisorInstalled?` | flag | Left out when not checked |
| `accountRefusals` | list | Accounts that get no runner, each with a `code` and a `reason`. Without it the app takes the names from `refusedAccounts`. The Rust daemon has it |

**`allow_own_user_sandbox`** with `allowed` (flag). It asks for an administrator each time and answers nothing. It may take five minutes. When the administrator says no, nothing changes and the error starts with `cancelled: `. The Rust daemon has it.

**Tasks:** `task_list`, `task_detail`, `task_log`, `task_run`, `task_cancel`, `task_set_enabled`, `task_save`, `task_preview`, `task_analyze`, `task_check` and `task_check_report`. The Rust daemon has them all. For isolation these matter:

| Method | Field | Meaning |
|---|---|---|
| `task_list`, `task_detail` | `place` | Where the task really runs: `virtualMachine`, `docker`, `sandboxUser`, `sandboxYou`, `unisolated` or `unavailable`. The badge shows this and not what the file asks for |
| `task_save` | `task.isolation`, `task.runtime`, `task.profile`, `task.network`, `task.inspectTls`, `task.allowRead` | The app sends `isolation: none` only after the user's consent. The daemon must refuse it when the file does not load with it |
| `task_run`, `task_save`, `task_preview` | `code` with the error | So that the app can say it in the user's language: sandbox users missing or broken, own user not allowed, engine missing, Docker under strict, a limit the sandbox cannot set |

`task_analyze` answers `warningReasons` beside `warnings`: the same warnings, each with a `kind`, its values and the English `message`. The app shows the `message` of a kind that it does not know, and `warnings` when an older daemon has no
reasons.

**`status`** has `runningTasks`, which every restart waits for. It must count each run, also those the scheduler starts.

**`doctor`** has `sandbox`, `sandboxUser`, `hostRuntime`, `security` and `blockedTasks` in the Rust daemon. `security` has `softnetEnabled`, `softnetRequired` and
`softnetInstalled` on a Mac with Tart VMs, and `storage`, `tart`, `tartBaseImage`, `container`, `imageTotalGB` and `imagePrune` are there too. Health shows them, each once: a row of `checks` that a section repeats is left out. `security` also has `sharedCacheWritable` and
`isolation.sharedGuestsWithoutRunnerUsers`, as in Swift. A daemon from before 2026-12-27 has neither and does not name them in `notChecked`, so the app then shows them as not checked.
`install` says how kinhin was installed. The Docker Hub cache is not in the report, because this engine has none: it refuses a config with `container.docker` and a cache.

**The CLI** creates and removes the sandbox users, since that needs `sudo` in a terminal. The app runs neither: it shows `fix`, and the command that removes them. For the Sandbox card in Settings, which must work without a daemon, it
needs `kinhin sandbox status --json`: `installed`, `ok`, `problems`, `fix`.

## 5. Small gaps in the app

None of these needs the daemon to change.

**Outside the window**

- The launch video still shows the Swift app. A recording of this app is ready beside it; [making-a-video.md](../../making-a-video.md#the-flutter-apps-clip) says how to switch when this app becomes the product.

**In the window**

- Why a task could not start comes in the daemon's English words: the reason `failed` of a run has no kinds of its own. The other reasons of a run, and the warnings about a file or folder (`warningReasons` of `task_analyze`), are translated.

What the app does differently on purpose is in [flutter-design.md](flutter-design.md#deliberate-differences).
