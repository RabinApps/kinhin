# Parity with the Swift product

> **Status:** compared on 2026-12-24, feature by feature, from the source of both.
> The replacement does everything the Swift app, daemon and CLI do; only the design of the app differs (Alex, 2026-12-24). This page lists what is missing and who
> closes it. Remove a row when it is done. The methods that the app needs are in [What the RPC lacks](flutter-design.md#what-the-rpc-lacks).

## 1. Updates and Shortcuts

| Feature | Built | Works with today's Swift daemon | Waits for |
|---|---|---|---|
| Updates of the macOS app (Sparkle, same feed and key) | Yes, not tried on a Mac | Yes, no daemon needed | The release build ([11](11-packaging-release.md#updates)) |
| Restart of the old daemon after an update | Yes, not tried on a Mac | Yes | The release build, which puts the CLI in the bundle ([11](11-packaging-release.md#the-cli-in-the-bundle)) |
| Updates on Linux and Windows. New: the Swift app has none there | No | No | `kinhin update` in the Rust CLI (X4) and packages ([11](11-packaging-release.md#linux-and-windows)) |
| Shortcuts and Siri: status, start, stop, pause, resume, delete a VM, diagnose a VM | Yes, not tried on a Mac | Yes | Nothing |
| Shortcuts and Siri: turn auto-resume on and off | Yes, with the Rust daemon; not tried on a Mac | No | Nothing |
| Shortcuts and Siri: run diagnostics | Yes, with the Rust daemon; not tried on a Mac | No | The parts that `doctor` of the Rust daemon does not check yet (E5) |

## 2. The app without a daemon

The Swift app installs, starts and repairs the daemon through the CLI in its bundle, and it checks the machine's health itself. The Flutter app does the first part in the
same way ([how](flutter-architecture.md#the-daemon-on-this-machine)); it waits for a release build that puts the CLI in the bundle ([11](11-packaging-release.md#the-cli-in-the-bundle)).

| The app needs | From the CLI | In the app |
|---|---|---|
| Attach at launch, wait a minute for a daemon that starts, else install it; say why it failed | `daemon install` | Done |
| Restart a daemon of another version, also by itself after an update; `ping` tells its version | `daemon restart` | Done |
| Remove the daemon; reset | `daemon uninstall`, `reset` | Done with both CLIs. Not tried with the Swift one |
| Setup on a machine without a config | A daemon that starts in setup mode, which the Rust one does and the Swift one does not | Done: the app installs the daemon first, and its wizard makes the config, stores the tokens and starts the fleet. Tried on Linux with a real Gitea |
| Install a tool, build an image | Nothing | Waits for `job_*` in the daemon (X2). Until then the wizard and Runtimes give the command for a terminal |
| Health check while the daemon is down | `doctor --json` | Done with the Rust CLI. The Swift one prints another document |
| The `kinhin` command in the user's path | Nothing | Done on macOS and Linux. On Windows the installer does it |

## 3. Work that no package had

[rust-open-work.md](rust-open-work.md) has a package for each of these now.

| Swift feature | Package |
|---|---|
| `daemon install`, `restart` and `uninstall` on the three systems | X1 |
| The rest of the app's methods over RPC: `job_*`, `pin_image` and what `setup_status` and `runtimes_status` do not cover (macOS) | X2 |
| CPU and memory use in `status`; checks for newer images and their notice | X3 |
| `kinhin update`, with the check of the signature | X4 |
| `config export` and `import`, `issue` and the support bundle, `keychain-verify` | X5 |
| Sandbox: users for a job, the sudoers rule, running as your own user | X6 |
| Mobile, Video, Workflow | X7 |

- `replace_token` and `cancel_tasks` answer "ok" in the Rust daemon and do nothing. They must refuse until they are ported.
- The Foundation Models healing advisor stays, as a call of the macOS helper, and Video and Mobile are part of the first release. The plan had left both open.

## 4. Small gaps in the app

None of these needs the daemon to change.

**Outside the window**

- The launch video is still recorded from the Swift app: `video/adapters/kinhin/record-app.sh` must start this app, which plays the same scripts, when it becomes the product.

**In the window**

None known. What the app does differently on purpose is in [flutter-design.md](flutter-design.md#deliberate-differences).
