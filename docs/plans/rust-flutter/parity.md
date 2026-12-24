# Parity with the Swift product

> **Status:** compared on 2026-12-24, feature by feature, from the source of both.
> The replacement does everything the Swift app, daemon and CLI do; only the design of the app differs (Alex, 2026-12-24). This page lists what is missing and who
> closes it. Remove a row when it is done. The methods that the app needs are in [What the RPC lacks](flutter-design.md#what-the-rpc-lacks).

## 1. Updates and Shortcuts

| Feature | Built | Works with today's Swift daemon | Waits for |
|---|---|---|---|
| Updates of the macOS app (Sparkle, same feed and key) | Yes, not tried on a Mac | Yes, no daemon needed | The release build ([11](11-packaging-release.md#updates)) |
| Restart of the old daemon after an update | No | No | The CLI in the app's bundle |
| Updates on Linux and Windows. New: the Swift app has none there | No | No | `kinhin update` in the Rust CLI (X4) and packages ([11](11-packaging-release.md#linux-and-windows)) |
| Shortcuts and Siri: status, start, stop, pause, resume, delete a VM, diagnose a VM | Yes, not tried on a Mac | Yes | Nothing |
| Shortcuts and Siri: turn auto-resume on and off | Yes, on the fake | No | `config_get` and `config_edit` (X2) |
| Shortcuts and Siri: run diagnostics | Yes, on the fake | No | `doctor` (E5) |

## 2. The app without a daemon

The Swift app installs, starts and repairs the daemon through the CLI in its bundle, and it checks the machine's health itself. The Flutter app only talks to a daemon that already runs, so on a
clean machine it can do nothing. This is the largest gap.

**The way to close it:** the bundle contains the CLI, as the Swift app's does, and the app runs it for what a daemon cannot do. The app gets one interface for this, with a fake.

| The app needs | From the CLI |
|---|---|
| Attach at launch, wait a minute for a daemon that starts, else install it; say why it failed | `daemon install` |
| Restart a daemon of another version, also by itself after an update; `ping` tells its version | `daemon restart` |
| Remove the daemon; reset of the daemon or of everything | `daemon uninstall`, `reset` |
| Setup on a machine without a config: today the wizard asks a daemon that is not installed yet | A daemon that starts in setup mode, which the Rust one does and the Swift one does not |
| Health check while the daemon is down | `doctor --json` |
| The `kinhin` command in the user's path | `BundledCLI.swift` and `CommandLineTool.swift`, ported to the app |

## 3. Work that no package had

[rust-open-work.md](rust-open-work.md) has a package for each of these now.

| Swift feature | Package |
|---|---|
| `daemon install`, `restart` and `uninstall` on the three systems | X1 |
| The app's config methods, setup methods, credentials and jobs over RPC | X2 |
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

- Old preferences (launch mode, auto-start) are not taken over from the Swift app. The login item belongs to the bundle id.
- No alert when the app fails, and no log of its own; the Swift app shows its lines beside the daemon's.
- The menu shows one line of status without the reason or warnings, hides VMs of a stopped fleet and hides Start when the daemon does not answer.
- Opening the menu or waking the machine does not ask the daemon at once.
- The menus have "Settings…" or "Setup…", not both.
- `KINHIN_DEMO` does not play the scripted demo that records the launch video.
- `Info.plist` lacks the languages, the display name and the reason for using the local network.

**In the window**

- Return does not press the default button, and errors and commands cannot be selected.
- Setup step 2 has no choice of the image and of the Docker architecture.
- No visible button for the sidebar, and its shortcut does nothing in a narrow window.
- Narrow task rows have no "Run now", and a check does not say when it ran.
- Screen readers hear "Stop" without the name of what stops.
- Fleet rows lack the runner, the place in the queue, the forge and the kind of isolation.
- A refused token must be pasted again, and a label with a space becomes two.
- The values of a task's environment are shown.
- Smaller: the format of a webhook, "(workflow)" on routes, the terminal command after a failed install, the interval in the auto-resume note, find in the log.
