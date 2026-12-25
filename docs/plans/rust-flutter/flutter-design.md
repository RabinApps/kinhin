# Flutter app design

> Supporting doc for [10 Flutter app](10-flutter-app.md): what the app looks like at every window size, how you move through it, and how it talks to the
> Rust core. Look and copy: [`design/kinhin-flutter.fig`](../../../design/kinhin-flutter.fig), exported to `design/exports/flutter/`.
> Order and gates stay in the [README](README.md). The code is in `app/`; its rules and gaps are in [flutter-architecture.md](flutter-architecture.md).

## 1. Summary

- **A replica.** The same eight sections, setup wizard, sheets, dialogs and tray menu as the SwiftUI app. No new pages.
- **Minimum window 350 × 500**, on every OS. The SwiftUI app stops at 650 × 480, so this adds a third, narrow layout.
- **Five width classes:** Narrow (350 to 649), Compact (650 to 859), Regular (860 to 1239), Wide (1240 to 1727) and Extra wide (1728 and up). Compact and Regular are the
  SwiftUI app's own. Wide and Extra wide show two and three columns of cards, where the SwiftUI app leaves the sides empty.
- **The daemon does the work.** The app sends requests and draws answers. It never reads `config.yaml`, the Keychain or state files itself.
- **The RPC is not enough yet.** Its 29 methods serve the Fleet page, the pipeline sheet and part of Diagnostics. The SwiftUI app does the rest in its own process, by calling
  `KinhinKit`. [Section 6](#6-talking-to-the-rust-core) lists what the Rust daemon must add.

## 2. Screens

| Section | Holds | SwiftUI source (`Sources/kinhin-app/UI/SwiftUI/`) | Frames |
|---|---|---|---|
| Fleet | Status, start, stop, pause, banners, instances per runtime, current jobs, queued work | `Fleet/` | `Fleet`, `Fleet / …` |
| Tasks | List, gallery of ready-made tasks (drawn in `design/exports/task-gallery.png`), task detail (check, history, log, artifacts, settings) | `Tasks/` | `Tasks`, `Tasks / …` |
| Runtimes | Capacity, split, a card per runtime, routes, Apply bar | `Runtimes/`, `Capacity/`, `MacTools/` | `Runtimes` |
| Accounts | Forge picker, a card per forge, more accounts | `Accounts/`, `Connect/` | `Accounts`, `Accounts / …` |
| Toolchains | Guide, repos, base images, catalog (read-only except rebuilds) | `Toolchains/` | `Toolchains` |
| Isolation | Levels, CI jobs, runners per VM, profiles, sandbox engine and users | `Isolation/` | `Isolation`, `Isolation / …` |
| Diagnostics | Health, Logs, Benchmarks, Containers, Tools, Isolation | `Diagnostics/`, `Logs/`, `Benchmarks/`, `Containers/`, `Shell/ToolsPane.swift` | `Diagnostics / …` |
| Settings | Launch, updates, command line tool, files, telemetry, alerts, daemon, reset, support | `AppSection/`, `Sponsor/` | `Settings`, `Settings / …` |
| Setup wizard | Connect your code, get this machine ready, review and start | `Wizard/` | `Setup wizard / Step 1` to `3`, `Step 1 refused`, `Step 3 refused` |

Over a section:

- **Sheets:** pipeline (jobs, steps, output), workflow test, make a video, support, new task, run a command, add route, container pool, edit config,
  webhook, install tool, choose a Linux runtime, Homebrew missing.
- **Dialogs:** every confirmation, the reset scope and the typed `reset`.
- **Outside the window:** the tray menu (seven states) and notifications.

A card for something this OS cannot do is left out, not disabled: Tart, Apple container and the sandbox users are macOS only, and Windows shows Docker and
Host. The daemon says what the host supports ([section 6](#6-talking-to-the-rust-core)); the app has no list of its own.

Every page is also drawn at 350 (`Narrow 350 / …`), 650 (`Compact 650 / …`, `Fleet / compact 650`) and 1440 (`Wide 1440 / …`), and Fleet, Tasks, Runtimes and Settings at 1920
(`Wide 1920 / …`). For Diagnostics, 650 and 1440 cover Health and Logs.

### Fleet: runtime icons and Queue ETA

**Runtime icons.** Each runtime card, and each current or queued job, starts with a tinted tile: a laptop for macOS, a penguin for Linux, stacked containers for
Docker, a desktop screen for Host. Runtimes has the same tiles on its cards, routes and capacity split, and the split bar uses their colors. They are our own
drawings, not vendor logos, and always stand beside the runtime's name, so screen readers skip them. The tile follows the guest OS: a Linux VM on Tart gets the
penguin.

**Queue ETA.** Taken from [PR 283](https://github.com/RabinApps/kinhin/pull/283) (engine, CLI, RPC) and [PR 284](https://github.com/RabinApps/kinhin/pull/284) (the SwiftUI card). Both are
open drafts against `develop`; if their wording changes before they merge, these frames follow it.

- **Card:** under the queue summary. Four states: ready (time to clear the queue, mean and median, job slots, confidence), building samples, store empty, off.
  With an empty queue, ready says "Queue is empty — nothing to clear". It is left out when the daemon has no `eta_status`.
- **Info button:** opens "How Queue ETA works", a popover, or a dialog in Narrow.
- **Time left:** "≈ 48s left" on current jobs, queued jobs, and the pipeline sheet's jobs and steps. Without an estimate, or once a job runs past it, nothing is shown.
- **Two small differences from PR 284:** the building state has a progress bar, and confidence is a badge instead of a line of text.

Frames: `Fleet`, `Fleet / Queue ETA states`, `Narrow 350 / min window ETA …`, `Sheet / Job detail`, `Sheet / Job steps`.

### When the daemon cannot say or cannot do

The Rust daemon does not check or save everything yet. The app then says "Not checked" and never shows an unknown as ready. When the `strict` level refuses an
account, the reason stands under that account's level picker.

| State | Frames |
|---|---|
| Sandbox not checked | `Isolation / Not checked`, `Settings / Sandbox not checked`, `Sheet / New Task users not checked` |
| Reset asks about sandbox users it could not look for | `Confirm / Remove sandbox users too` |
| Account refused by `strict` | `Isolation / Account refused`, `Accounts / Account refused`, `Setup wizard / Step 1 refused`, `Setup wizard / Step 3 refused`, `Fleet / Isolation alert` |
| Health checks the daemon does not have (grey row) | `Diagnostics / Health not checked` |
| Tasks the app cannot save: "Edit YAML…" replaces New Task | `Tasks / Edit YAML` |
| A task that cannot run here, with the reason | `Tasks / Cannot run` |
| The sandbox of Linux, with programs missing and with all of them; what it leaves open | `Isolation / Linux sandbox missing`, `Isolation / Linux sandbox ready`, `Sheet / Sandbox reach on Linux` |
| Jobs on the machine itself on Linux: the consent and the warning | `Sheet / Add Route host on Linux`, `Runtimes / Host on Linux` |
| Account refused by `strict`, in the daemon's words | `Accounts / Refused by the daemon` |
| What `doctor` finds on Linux | `Diagnostics / Health on Linux`, `Diagnostics / Isolation tab on Linux` |
| Apple container beside Docker, installed without its Linux kernel; the sandbox users in Health | `Runtimes / Apple container`, `Diagnostics / Health with Apple container` |
| macOS waits for an administrator; a refused account for which another level changes nothing | `Isolation / Waiting and removal` |
| The command that removes the sandbox users | `Isolation / Waiting and removal`, `Settings / Remove sandbox users`, `Confirm / Reset with sandbox users` |
| A tool the daemon does not have; how many lines of the log match | `Diagnostics / Tools unavailable`, `Diagnostics / Logs matching` |
| A paused fleet with a missing token and an empty queue | `Fleet / Paused and empty` |
| A `config.yaml` that does not load, in the wizard | `Narrow 350 / Setup broken config` |
| Words on Linux and Windows | `Settings / Words on Linux` |
| A start that is tried again by itself, with the time | `Fleet / Tries again by itself` |
| A `config.yaml` that was changed outside the app and is not in use yet | `Fleet / Changed config` |
| A run that waits for a slot, in the list, the task and its log | `Tasks / Waiting for a slot` |
| A server that cannot be reached, and a token that is refused | `Accounts / Address or token` |
| Tart is installed, but kinhin cannot make its images | `Runtimes / Tart without images`, `Setup wizard / Step 2 without images`, `Diagnostics / Health with Tart` |
| Updates on Linux and Windows, in every state, with their two questions | `Updates by command / States 1000` and `350`, `Confirm / Install an update`, `Confirm / Restart kinhin` |

Most of these frames are also drawn at 350 (`Narrow 350 / …`).

## 3. Navigation

- One window, one selected section. The selection rules are those of `MainTabsModel`: choosing Tasks again returns to its list, and "Setup…" opens Accounts
  once setup is done.
- While setup is unfinished the wizard is the whole window: no sidebar, no sheets.
- The app is one route with a state object that holds section, Diagnostics pane, task and open sheet. It is not a stack of pushed pages, so resizing across a
  breakpoint never loses the place or what was typed.
- The section shortcuts and menu items of the SwiftUI app stay, with Ctrl for Cmd on Linux and Windows. The sidebar shortcut (Cmd-Opt-S) folds the
  sidebar in Regular, does nothing in Compact, and opens the drawer in Narrow. A button at the top of the sidebar and of the rail does the same; in Compact it is disabled and its tooltip says why.
- Escape closes the top layer: menu, dialog, sheet, then drawer.

| | Narrow, 350 to 649 | Compact, 650 to 859 | Regular and larger, 860 and up |
|---|---|---|---|
| Sections | Drawer (264 wide), opened by the menu button | Icon rail (56) with tooltips | Sidebar (208), can fold to the rail |
| Page title | In a 48 px header, with the status badge | In the page | In the page |
| Task detail | Replaces the list; back button in the header | Same, back link in the page | Same up to 1239; from 1240 the list stays and the task opens beside it |
| Diagnostics panes | Drop-down menu | Segmented control | Segmented control |

**Why a drawer and not a bottom bar:** eight sections do not fit a 350 px bar, so three or four would hide behind "More". A bar would also take about 56 of the
500 px on every page. The cost is one extra click to change section.

## 4. Responsive rules

**Pick the class once.** The shell reads the window width (`MediaQuery.sizeOf`) and passes the class down. Cards that only depend on their own room use
`LayoutBuilder`. Nothing asks for the OS or the device type to choose a layout.

| Element | Narrow | Compact and larger |
|---|---|---|
| Page padding / card padding | 12 / 12 | 24 / 16 |
| Page column | Full width | One column, at most 744; more columns from 1240, see [desktop widths](#desktop-widths) |
| Page actions (Pause, Stop, New Task…) | Own line under the header | Beside the title |
| Row (instance, job, route) | Name and badge, details below, buttons on the last line | One line; in Compact a long detail moves under the name |
| Tables (tasks, run history) | One block per row; the column names go into the text | Columns |
| Steppers | Two per line | Three or four per line |
| Capacity split | Name and share, then slider and Lock | One line |
| Isolation levels, toolchain examples | Stacked | Three columns; stacked in Compact |
| Form fields | One per line | Side by side |
| Log filter | Search, then a level menu and Follow | Same in Compact; one line with level segments when the card is 700 or wider |
| Sheet | Fills the window: back button, scrolling form, pinned actions | Centered, at most 600 wide |
| Dialog | Window width less 32, buttons stacked, Cancel last | Centered, 360 to 420 wide |
| Popover | Dialog over the dimmed page, with Close | Popover |

Rules in every class:

1. **Only the page body scrolls**, and only vertically. The header, the Apply bar, the wizard's buttons and a sheet's actions stay visible. Benchmark tables and
   code blocks may scroll sideways inside their own box.
2. **Text wraps by word.** Names, paths and labels stay on one line, shortened in the middle, with the full text in a tooltip. Error messages are never shortened.
3. **Buttons keep their natural width** and wrap to the next line as a group (`Wrap`).
4. **Click targets are at least 24 × 24**, and 40 × 40 for the header's icon buttons.
5. **Crossing a breakpoint keeps state:** scroll position, unapplied capacity changes, form text and focus. A sheet that is open changes shape, it does not close.
6. **The folded-sidebar choice is saved only in Regular.** Narrow and Compact never overwrite it, as today.

### Desktop widths

Extra width adds columns, not longer lines. A column is never narrower than 480.

| Class | Window | Card columns | Page width |
|---|---|---|---|
| Regular | 860 to 1239 | 1 | At most 744, centered |
| Wide | 1240 to 1727 | 2 | Full |
| Extra wide | 1728 and up | 3 | At most 1680, centered |

| Page | Two columns | Three columns |
|---|---|---|
| Fleet | Runtimes with their instances; queue and jobs | Tart; other runtimes; queue and jobs |
| Tasks | List; the open task | Same, wider task |
| Runtimes | Capacity, split, routes; runtime cards | Capacity, split; VM runtimes; Docker, host, routes |
| Accounts | One card per account, filled in order | Same |
| Toolchains | Guide, catalog; repos, base images | Guide; repos; base images, catalog |
| Isolation | Levels, CI jobs, runners; sandbox, cache, host | Levels, CI jobs; runners, profile, cache; engine, users, host |
| Diagnostics | Health; healing, credentials. Logs is one full-width card that fills the height | Health; healing; credentials |
| Settings | App; telemetry, alerts, daemon, reset | App; telemetry, alerts; daemon, reset, support |

- Title, page actions, banners and the Apply bar span all columns.
- Each card has a fixed column per class, so cards do not jump when their content changes. Keyboard and screen-reader order is column by column.
- The page scrolls as one. Only Tasks scrolls its two sides separately.
- With no task open, the right side of Tasks says "Select a task".

### Height

500 px leaves about 414 for the page under the macOS or Windows title bar (38) and header (48), and 408 on Linux (title bar 44). At that size all eight sections and the
drawer's footer fit without scrolling. Each frame named `min window` in the `.fig` is a full 350 × 500 window.

## 5. Window size

| | Value | Today (SwiftUI) |
|---|---|---|
| Minimum | **350 × 500** | 650 × 480 |
| Default | 1000 × 680, reduced to fit the screen, never below the minimum | Same |
| Remembered | Size, position and maximized state; moved back on screen if a display is gone | No |

Sizes are logical pixels for the whole window with its title bar. On Linux they are without it, because its height is not known before the window is on screen. Set the minimum in each native runner, not from Dart, so it holds
before the first frame and needs no plugin:

| OS | Where | How |
|---|---|---|
| macOS | `MainFlutterWindow.swift` | `minSize` |
| Windows | `runner/win32_window.cpp` | `WM_GETMINMAXINFO`, scaled by the monitor's DPI and updated when the window changes monitor |
| Linux | `runner/my_application.cc` | GTK geometry hints (minimum size) |

**Remembering it:** the place is kept half a second after the user stops moving or resizing, and before the window hides or the app quits. A move that the system makes while the window
opens is not kept. A maximized window keeps the size it goes back to; a minimized or full-screen one keeps what it had. At the start a window stays where it was if at least 100 × 20 of its
title bar is on a screen; otherwise it moves to the main one. Wayland tells no position, so only the size comes back there. The window is placed before it is first seen.

**When it opens and what closing does:**

| Launch mode | At launch | Closing the window | Dock icon (macOS) |
|---|---|---|---|
| Window + menu bar | Opens | Hides it; quits where no tray can be seen | Always |
| Window only | Opens | Quits | Always |
| Menu bar only | Stays hidden; opens while setup is unfinished, and where no tray can be seen | As in the first row | While the window is open |

A tiling window manager may ignore the minimum. Below 350 × 500 the app keeps its 350 × 500 layout and clips it; it must not throw or overflow.

**Text size:** the page must work at 350 × 500 with the system text at 200%. Rows grow taller and buttons wrap; nothing is cut off.

## 6. Talking to the Rust core

```
 widgets -> page models (Dart) -> KinhinClient (Dart) -> socket -> Rust daemon -> config, credentials, forges, runtimes
                                        \-> bundled `kinhin` CLI: install, restart or remove the daemon only
```

### Decisions

| # | Decision | Why |
|---|---|---|
| 1 | The app uses the RPC for everything, and links no Rust code | One owner for config, credentials and locks; a UI crash cannot stop a job; the CLI and the app cannot disagree |
| 2 | The daemon must start with no config or token ("setup mode") | Today it refuses to, so setup could not run over the RPC. In setup mode it answers setup, config, credential and health methods and starts no fleet |
| 3 | The bundled CLI is used only for the daemon itself: `kinhin daemon install`, `restart`, `uninstall` | They must work when nothing is listening |
| 4 | New methods are additive in protocol 1 and announced in `ping`'s `capabilities` | The wire rule of [rpc-protocol.md](../../rpc-protocol.md); a page whose methods are missing says "Update the daemon", it does not fail |
| 5 | Polling, no push | The protocol allows one request per connection. Same pace as today: status every 3 s while a window or menu is open, 12 s otherwise, and at once after wake |
| 6 | Dart types are generated from [`docs/schema/rpc.schema.json`](../../schema/README.md) | Already planned in [02](02-workspace-harness.md); no hand-written models |

### What the RPC lacks

"Has" is answered by today's Swift daemon, or where it says so by the Rust daemon only. "Needs" is proposed; names are drafts for the owners of [03](03-core-config-state.md), [06](06-fleet-engine.md) and [07](07-features.md).

| Page | Has | Needs |
|---|---|---|
| All | `ping`; Rust: `host_info` with `setupProblem` | Nothing |
| Setup wizard | Rust: `setup_status`; it finishes with `config_edit` and `start` | Nothing |
| Fleet, pipeline sheet | `status`, `start`, `stop`, `pause`, `resume`, `delete_vm`, `pipeline_*`, `pin_queued_job`, `unpin_queued_job`; Rust: `eta_status`, `eta_clear`, `eta_rebuild`, `estimatedDurationSeconds` on pipeline jobs and steps | Nothing |
| Tasks | `cancel_tasks` (cancels all); Rust: `task_list`, `task_detail`, `task_log`, `task_run`, `task_cancel`, `task_set_enabled`, `task_save`, `task_preview`, `task_analyze`, `task_check`, `task_check_report` | Nothing |
| Runtimes, Isolation, most of Settings | `reload_config`; Rust: `config_get`, `config_edit`, `config_validate` | Nothing |
| Runtimes | Rust: `runtimes_status`, `pin_image` | Nothing |
| Isolation | The settings, from `config_get` and `config_edit`; Rust: `isolation_status` with a code for each refused account, `allow_own_user_sandbox` | Nothing |
| Accounts | `replace_account_token`; Rust: `credential_set`, `credential_delete`, `credential_status`, `forge_probe` (is the token good, which repositories does it see, why would `strict` refuse the account) | Nothing |
| Toolchains | Rust: `toolchains_overview`, `toolchains_inspect` (the app does not call them yet) | Nothing |
| Diagnostics | `logs`, `bench_*`, `healing_*`; Rust: `logs`, `healing_*`, `doctor` | What `doctor` lists in `notChecked`, `credential_repair`, `containers_list`, `container_start`, `container_stop`, `container_restart`, `container_delete`, `volume_delete`, `bench_reports`, `bench_report`; workflow file and report. Video projects and music: `video_projects`, `video_create`, `video_music_search`, `video_music_add` |
| Settings | `telemetry_status`, also in Rust | `alerts_test` |
| Installs, image builds, workflow test, videos | Rust: `job_start`, `job_status`, `job_cancel` for installs, the service of Apple container, images, the sandbox, one command in it, a reset of the config, a workflow test, with `workflow_read`, and a video. The app does not use the last three: its CLI does the resets, and it does not call the workflow test and the video yet | Nothing |

- **Done in the Rust daemon and in the app:** `host_info`, `config_get`, `config_edit`, `config_validate`, `doctor`, `healing_*`, `eta_status`, `setup_status`, `runtimes_status`,
  `isolation_status`, `job_*`, `credential_*`, `forge_probe`, `telemetry_status`, and `task_*` as far as the table says. Their types are in
  [rpc-protocol.md](../../rpc-protocol.md#4-methods), and the app uses the generated ones. `config_edit` takes a whole text too, so there is no `config_replace`; it puts masked
  values back that come unchanged.
- **Tasks:** `config_edit` has no keys for them, only the whole text, and `credential_set` stores no secret of a task. So a form in the app needs `task_save`. Until `ping` names it, the page
  leads to the YAML editor instead of New Task and the gallery; without `task_check` and `task_analyze` the form says that a check and a source need a newer daemon.
- **Setup:** `config_get` also gives the settings of a file that is refused, and `config_edit` makes the first file and saves a setup step by step
  ([rpc-protocol.md](../../rpc-protocol.md#editing-the-config)). With a daemon without `job_*` the wizard and Runtimes say what to run in a terminal.
- **Config:** `config_get` returns the settings the pages show and a `revision`. `config_edit` takes typed edits and that revision; if the file changed since, it answers a conflict and
  the app reloads and keeps what you typed. The daemon changes only the keys that an edit names, so comments survive. An edit names a list entry by its name, not by
  its place.
- **Credentials:** a token goes in and never comes back. `credential_status` answers present, missing or locked.
- **Long work:** a request may take at most 120 s and an image build takes up to an hour, so `job_start` answers at once with an id. `job_status` returns its state and
  the output after a given line. This is the `bench_start` and `bench_status` pattern. Closing the app does not stop the job.
- **What building the pages showed:** the last methods in the table have no final names; `app/lib/schema/` has the types that the app expects. `runtimes_status` and
  `setup_status` offer the same ways to install a tool, so an install job takes the `runtime` and the `method` of one.
- **Not the daemon's work:** installing, restarting and removing the daemon, installing the command line tool, every reset, and the health check while no daemon runs. The daemon cannot
  finish a job that removes it, so the app runs the CLI for these. It cannot remove the sandbox users, because `sudo` needs a terminal: Settings, Isolation and the reset show the command to copy.
- **Errors:** answers gain an optional `code` beside the English `error` text, so the app can translate it and offer the right button. Without a code it shows the text.

**They land in the Rust daemon only** (decided 2026-12-24). Until then Fleet and part of Diagnostics run against the Swift daemon and the other pages against the fake, so the
app's macOS beta waits for the Rust daemon.

### Connection states

| State | The app shows |
|---|---|
| Looking for the daemon (at most a minute at launch), or installing it | Last section with placeholders, and a calm "Connecting…" or "Installing the daemon…" |
| Setup mode | The wizard |
| Connected | The page |
| No answer in time | The last data, greyed, with "Fleet not responding", the reason and Restart daemon. Actions are off |
| Not running | The same with Start daemon, and why the last try failed |
| Not running, and the app cannot install it (disk image, no CLI in the build) | The same without a button, and what to do |
| Different version | A banner on Fleet and Settings with Restart daemon or "Use this app's copy"; pages without their methods say "Update the daemon", with the same button |

These banners are drawn in `connection-banners-states-*.png`, the Settings card in `settings-daemon-states-*.png`. The tray says the same, and its Start brings up the daemon and then the fleet.

A refused connection is retried once before it counts as no answer, because the daemon's listen queue is short. An action is never retried by itself: a timed-out
stop or delete still completes in the daemon.

### Transport per OS

| OS | Plan |
|---|---|
| macOS, Linux | The Unix socket `daemon.sock`, straight from `dart:io` |
| Windows | **Open.** The Rust daemon serves a [named pipe](../../rpc-protocol.md#the-named-pipe-on-windows). Proposed before that: the same Unix socket. Dart supports `AF_UNIX` on Windows since [3.11](https://github.com/dart-lang/sdk/blob/main/CHANGELOG.md); current stable Flutter (3.50.4) ships Dart 3.14.4 |

[14](14-windows-host.md) plans a named pipe, and [R10](research/R10-all-dart.md) says `dart:io` has no Unix sockets on Windows. The changelog says otherwise (Dart's API page still
has the old text). Neither has been run on Windows here. A named pipe would need hand-written Win32 calls in the app. R6 must settle how the daemon checks
that the caller is the same user, before this replaces the pipe.

On macOS, Flutter's app template turns the App Sandbox on. It must be off, as in the SwiftUI app, or the app cannot reach the socket or run the CLI.

### What stays in the app

Window, tray, notifications, keeping the machine awake during jobs, opening files and links, the launch mode, login item and the update prompt ([11](11-packaging-release.md)). App
preferences (section, sidebar, window size, launch mode) are the app's own file, not `config.yaml`.

## 7. App structure

Layers, state (provider), text (slang), packages and the rules for adding a page are in [flutter-architecture.md](flutter-architecture.md). What the design asks of the tests:

- **Layout tests:** every page, sheet and dialog at 350 × 500, and on both sides of every breakpoint (649/650, 859/860, 1239/1240, 1727/1728) and 2560 wide, in English, German and right-to-left, light and dark, and at 200% text. A layout
  overflow fails the test.
- **Goldens** compare with the exports: 350, 650, 1000, 1440 and 1920 wide.

### Deliberate differences

Where the app does not do what the Swift app does, on purpose:

- **Return and danger:** Return never presses a red button; the Swift alerts accept it. A focused button gets Return before the default one, and typing `reset` and
  pressing Return still works.
- **Install without Homebrew:** an option that needs a missing Homebrew offers "Get Homebrew" instead of starting an install that fails.
- **VMs kept ready:** the stepper shows 0 instead of "Off", and saves with each press instead of 600 ms after the last one.
- **Fleet counters:** "checking every 5s" shows whenever the fleet is not paused, not only when the daemon has slowed down. The line does not call the queue's age stale, because the age and
  the interval stand side by side.
- **Spinner:** Pause and Resume show it too, not only Start and Stop.
- **Webhooks:** a row also has the least severity ("warning+").
- **Find in the log:** a new text starts at the newest match, and lines that arrive do not move the view while the bar is open. It looks in the component and the
  message, not in the time and level.
- **What strict cannot serve:** an account whose server strict cannot reach says so in its card and in the last step of the setup, with the level next to it. Swift says it only on Isolation
  and as an alert after the fleet started.
- **Not checked:** where nobody could look at the sandbox, its users or gVisor, the page says "Not checked". Swift goes on checking, or shows nothing.
- **The sandbox of Linux:** Isolation and Diagnostics say that it held in a cloud container and that no physical machine was tried. "Tested live" is only for a Mac whose daemon knows the sandbox users.
- **Jobs on the machine itself:** on Linux and Windows the consent, Runtimes and Isolation also say that a job can read kinhin's tokens, and use Docker if the user can. On a Mac the words are Swift's.
- **Health:** it also has a row for jobs on the machine itself and one for tasks that cannot run. The Isolation pane counts every host route as unisolated.
- **gVisor:** the switch shows `docker.runtime_sandbox`. Swift says that there is no such setting.
- **Sandbox users in a reset of everything:** the question comes after the plan was made and whenever the plan names them, so a CLI that cannot remove them does not lead to it. The app shows the command that removes them instead of asking for a password.
- **Consent for tasks as the own user:** while macOS asks for an administrator, the switch waits and says so, and the rest of the app goes on. Someone who says no sees no error.
- **Empty queue:** no Requeue and Skip. Swift shows them all the time.
- **A source in New Task:** when it replaces something that the user had set, the form names it and has "Put mine back". It also takes back the consent for a task without isolation. Swift replaces both without a word.
- **Checks:** a running check has "Cancel check", and closing the form asks and then stops it. In Swift it goes on unseen. The values of secrets stay in the form after a check, because the daemon does not store them for one.
- **Missing token:** the banner on Fleet has a button to Accounts.
- **Words on Linux and Windows:** "instance", "container" or "machine" instead of "VM" and "Mac", "terminal" instead of the app Terminal, "system tray" instead of "menu bar". A Mac keeps Swift's words.
  In the code these are the keys that end in `Machine`.
- **Labels for screen readers:** buttons in rows that Swift leaves as "Remove" or "Edit" name their target.

## 8. Open questions

| Question | Default until answered |
|---|---|
| Launch mode "Menu bar only" on Linux | Built: Settings asks the desktop whether it shows tray icons ([architecture](flutter-architecture.md#6-native-code)). Where it does not, as on GNOME without the AppIndicator extension, "Menu bar only" is not offered and a hint says why. A stored "Menu bar only" then shows as "Window + system tray" and is kept |
