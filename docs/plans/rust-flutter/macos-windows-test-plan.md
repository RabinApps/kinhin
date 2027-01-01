# Test plan for macOS and Windows

> **Status:** Written 2026-12-24 from the code at `50aaf3eb`. The first round on a Mac was done the same day: see [5.11](#511-results-of-the-first-round-on-a-mac). Nobody has tried Windows by hand. Sections 2, 6 and 7 were compared with the code again on 2026-12-27. It covers the Flutter app and the Rust daemon that replace the Swift app. The layers and the coverage rule are in [test-strategy.md](test-strategy.md); gates are only in the [README](README.md#7-gates).

- [1. How to read it](#1-how-to-read-it)
- [2. What stops us today](#2-what-stops-us-today)
- [3. What is automated](#3-what-is-automated)
- [4. Machines and preparation](#4-machines-and-preparation)
- [5. macOS](#5-macos)
- [6. Windows](#6-windows)
- [7. Gaps to close](#7-gaps-to-close)
- [8. Order of work](#8-order-of-work)

## 1. How to read it

Each check has steps, an expected result, and what covers it. `+` is a happy path, `−` an unhappy one.

| "Covered by" says | Meaning |
|---|---|
| **CI** | A job does the real thing on a real macOS or Windows runner |
| **CI, stand-in** | A job tests our code against a stand-in, such as a fake `launchctl`. The real system still needs the hand check |
| **Script** | A person starts a script on a real machine; the script decides |
| **Hand** | A person does the steps and looks |

| "Now" says | Meaning |
|---|---|
| Ready | Can be tried today |
| Blocked by B*n* | Cannot pass until that point of [section 2](#2-what-stops-us-today) is solved |
| Refused | The refusal is the expected result today |

Rules for every run:

- A check passes only if nothing is left behind: no runner at the forge, no container, no process, no temporary folder.
- Write down the commit, the system version, the machine and the result. A failed check gets an issue and, where possible, an automated test.
- New Rust and Dart code has 100% coverage in CI. Native code that only a real system can run is listed in `app/coverage-exclusions.json`; each entry there needs a hand check here.

## 2. What stops us today

| # | System | Problem | Effect on testing |
|---|---|---|---|
| B1 | macOS | The Rust engine had no Keychain. Solved on 2026-12-24: [it asks the Keychain itself](09-macos-helper.md#who-may-ask-for-a-token). A debug build still has none, on purpose | None |
| B2 | macOS | The sandbox for tasks needs the same helper. Solved on 2026-12-24: `sandbox.check` and `detach` are made, and the hostile tests passed with them | None |
| B3 | macOS | The Rust engine made no images for Tart VMs. Solved on 2026-12-25: `kinhin image prepare` makes them ([5.13](#513-results-of-tart-and-apple-container-with-the-rust-engine)) | None |
| B4 | Windows | The app looked for a Unix socket, the daemon serves a named pipe. Solved on 2026-12-27: `kinhin.exe` [carries the app's calls](../../rpc-protocol.md#the-relay-of-the-app) | None. Nobody has tried it by hand yet |
| B5 | Windows | There was no daemon service. Solved on 2026-12-25: [a task of the Task Scheduler](08-cli.md#the-daemon-on-windows), which `package (windows)` installs, restarts and removes | None. Nobody has tried a logon by hand yet |
| B6 | Windows | The app runs `kinhin update`, but no release offers the MSI, and the CLI needs the update key when it is built | An update means installing the next MSI by hand |
| B7 | both | No machine for end-to-end tests is known to work. The last three listed `e2e.yml` runs were cancelled, and `e2e.sh` drives only the Swift CLI | No real job is run automatically by the Rust daemon on macOS or Windows |

## 3. What is automated

| Job | Runs | Proves on macOS and Windows | Does not prove |
|---|---|---|---|
| `Rust` → `check (macos-latest)`, `check (windows-latest)` | push to the branch, pull requests | Format, lints, licenses, all Rust tests, 100% coverage; on Windows also the real named pipe and Credential Manager | A real forge, runtime, `launchctl`, sandbox |
| `App` → the same two | the same | Format, lints, all Dart tests, 100% of `app/lib`, a debug build; on macOS that every Shortcuts action is in the built app in 7 languages | Native windows, tray, notifications, login item |
| `App packages` → `package (macos)`, `package (windows)` | see `app-packages.yml` | Builds the DMG and the MSI, installs or mounts them, starts the app; on Windows also that the app reaches the daemon, upgrade, rollback and removal | Signing, Gatekeeper, SmartScreen, a user's own machine |
| `CI` → `test`, `tsan` | main, develop, pull requests, nightly, by hand | The **Swift** daemon, CLI and install script | Anything of the Rust daemon |
| `e2e.yml` | by hand; needs a Mac with the label `kinhin-e2e` | The **Swift** CLI with real forges and runtimes | Anything of the Rust daemon, the app, Windows |

Results on 2026-12-24, before midnight UTC:

| Job | macOS | Windows |
|---|---|---|
| `Rust` | Newest complete run (`6640a3c3`): 2,913 tests passed, the coverage gate failed on one region. The next run was cancelled | Fails: 3 tests in `581c2e0d` |
| `App` | Last green at `4c90507f`; later runs were cancelled | Green at `581c2e0d` |
| `App packages` | First run (`50aaf3eb`) not finished when this was written | The same |
| `CI` (Swift, `c21cc446`) | Failed, among others `testUninstallAsksStopsTheFleetThenRemovesTheAgent` | Does not run there |

### 3.1 Results on Linux

2026-12-26, on Linux x86_64 with 4 cores and 15 GB of memory, as root, with the code of this commit unless a row names another. **Nothing here counts as a macOS or Windows check:** it shows the engine and the forges, which are the same code, and not what those systems do.

| Check | Result |
|---|---|
| `scripts/rust-check.sh` | 4,671 tests passed. The coverage gate named one spot in the new code; with a test for it, the crate `kinhin-bootstrap` passed alone, and the rest was not run again |
| `scripts/app-check.sh --build` | Passed: 2,038 tests, coverage, a debug build for Linux |
| `scripts/rust/cross-clippy.sh` for `x86_64-pc-windows-msvc` and `aarch64-apple-darwin` | No findings, before the last of the fixes below. It only lints, and runs nothing |
| `scripts/rust/live-test.sh`, real jobs | Gitea 1.26.4 and Forgejo 15: 19 of 19 each. Forgejo 11: 20 of 20, with the new telemetry scenario. On Gitea one scenario had to be repeated alone, because another check on this machine had stopped its daemon. The scenario that runs for hours was not repeated |
| Telemetry with a real OpenTelemetry Collector 0.167.0 (new scenario) | Passed over HTTP and gRPC: metrics, a trace and logs of a real job, also those from while the collector hung |
| `scripts/rust/gitlab-live-test.sh` (new), GitLab CE 19.7.0 | **Failed at first:** a cancelled job lost its container while its `after_script` ran, and stayed `canceling`. Fixed; then every part passed, with a job in host mode |
| The same, GitLab CE 16.11.10 | Passed. That version ends a cancelled job at once and has no scope `manage_runner`, so the token needs `api` |
| `kinhin setup repair host-agent`, a real download | GitLab: **installed 19.5.6 at first, although 19.7.0 was the newest.** Fixed; then 19.7.0. Gitea and GitHub could not be tried: the network of this machine does not let them through |
| `scripts/rust/outside-test.sh`, without the attacks | 5 of 5, after the machine allowed `user_allow_other` for FUSE and had enough free disk |
| `app/tool/live_setup.sh`, the app's setup against real servers | **Failed at first:** the test expected older texts of the app. The test was updated, then it passed |
| `app/tool/real_daemon_test.dart`, the app with the real daemon | 54 of 54 |
| `scripts/app-package-test.sh` | 89 of 89. The packages themselves were not built here, because they have to be built on an older Linux: `App packages` does it. At `265cb96a` it built, installed and removed them on Linux, macOS and Windows, all green |

Found, and open: a GitLab job that is over within seconds makes kinhin log "its runners vanished before they took a job". The job is fine, only the warning is wrong.

Not run again: the attacks of `sandbox-test.sh` and `outside-test.sh`, which passed on 2026-12-25 and 2026-12-26.

## 4. Machines and preparation

| Machine | Needed for |
|---|---|
| Mac with Apple silicon, macOS 15 | The oldest system we support |
| Mac with Apple silicon, macOS 26 or later | Apple container, everything else. Prepare it as in [e2e-runner-mac.md](../../e2e-runner-mac.md) |
| Windows 11 x64 on real hardware or a VM with nested virtualization, Docker Desktop, at least 8 GB of memory | Docker jobs. GitHub's hosted runners cannot run Linux containers |
| Windows 10 x64 | The installer and the app |
| Windows 11 on ARM | Optional: the x64 package under emulation |

Preparation for all of them:

1. Use a test machine and a new user account. Several checks remove config, tokens and sandbox users.
2. Use a throwaway Gitea or Forgejo, and a test repository with one short job, one job that fails and one job of ten minutes. Never call a test container `kinhin-*`: the daemon would adopt and delete it.
3. Take the packages from the artifacts of `App packages` for the commit under test.
4. To test on a Mac without its Keychain, run the Rust daemon from a debug build: `cargo build -p kinhin-cli`, then `target/debug/kinhin daemon` with `KINHIN_TOKEN_STORE=env` and one `KINHIN_TOKEN_<NAME>` per account. That daemon cannot be installed as a service.
   It uses the same socket, so the installed app connects to it. If a banner asks to replace it, do not: the app would install its own CLI, which uses the Keychain.
5. To look at the app without a daemon, use a debug build with `KINHIN_DEMO`. It shows made-up data, so it proves windows and menus, not the fleet.

## 5. macOS

### 5.1 Install and uninstall

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M1 | + | Open the DMG, drag the app to Applications, open it | The window opens; the setup starts because there is no config | CI: `package (macos)` mounts the image, checks the signature and starts the app. Hand: the drag and the first window | Ready |
| M2 | − | Download the DMG with a browser and open the app | With a Developer ID and notarization it opens after one question. Today macOS blocks it, because the app is only signed ad hoc | Hand | Fails until it is signed |
| M3 | − | Start the app inside the DMG and install the daemon | Refused: "move kinhin.app to Applications, open it from there and try again" | CI: `package (macos)` | Ready |
| M4 | + | Accept the offer of a command-line link, then run `kinhin --version` in a new terminal | The version of the app. A `kinhin` that something else put there is not replaced | CI, stand-in; Hand | Ready |
| M5 | + | Put the Flutter app over the last Swift release | Config, fleet state, launch mode and "Start the fleet at login" stay as they were; there is one app and one daemon | CI, stand-in: `old_preferences_test`, `autostart_migration_test`. Hand | Ready, not run |
| M6 | + | Settings → Uninstall daemon, then move the app to the Trash | The daemon and `~/Library/LaunchAgents/com.kinhin.daemon.plist` are gone; config and history stay | CI, stand-in; Hand | Ready |
| M7 | + | `kinhin reset --scope all`, answer the questions | It lists what goes, asks, and removes config, tokens, daemon files and sandbox users | CI, stand-in: `reset.rs`. Hand | Ready, not run |
| M8 | − | Start a reset and answer no; start it again while a job runs | Nothing is removed; the running job is named in the plan | CI, stand-in; Hand | Ready |

### 5.2 Daemon: start, stop, restart

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M9 | + | Open the app with no daemon | It installs the LaunchAgent and connects; `launchctl print gui/$UID/com.kinhin.daemon` shows it running | CI, stand-in: `installed/agent.rs`, `daemon_controller_test`. Hand | Ready |
| M10 | + | Log out and in | The daemon runs again. The fleet starts only if "Start the fleet at login" is on | Hand | Ready |
| M11 | + | Start, pause, resume and stop the fleet from the app, then from the CLI | App, menu bar and `kinhin status` agree within a few seconds; stop removes every instance | CI, stand-in; Hand | Ready; real jobs not run |
| M12 | + | `kinhin daemon restart` while a job runs | The job goes on and is adopted; a pause or a stop survives | CI, stand-in: `installed/restart.rs`. Hand | Ready with a release build, not run |
| M13 | − | `kill -9` the daemon while a job runs | launchd starts it again; it adopts the job; no second runner appears at the forge | Hand | Ready with a release build, not run with a job |
| M14 | − | Start a second `kinhin daemon` | "a daemon is already running", exit code 4; the first goes on | CI; Hand | Ready |
| M15 | − | Damage `fleet.json`, start the daemon | It starts without its records, keeps the damaged file aside and says so | CI: Rust tests. Hand | Ready |
| M16 | − | Restart while a task runs, then with `--force` | First refused with the reason; with `--force` the task is cancelled | CI, stand-in; Hand | Ready with a release build, not run |
| M17 | − | Remove the CLI from the app bundle, open the app | An error that says what is missing; no endless "Connecting" | CI, stand-in; Hand | Ready |
| M18 | − | Install with a debug build | Refused: "install a release build" | CI, stand-in | Ready |
| M19 | − | Run the daemon of another version, open the app | The banner with Restart daemon or "Use this app's copy"; it works after the click | CI, stand-in: `daemon_launch_test`. Hand | Ready |

### 5.3 Setup and jobs

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M20 | + | Go through the setup with a new account, store the token, finish | The fleet starts and the runner is at the forge | CI, stand-in: `setup_controller_test`. Hand | Ready, not run |
| M21 | + | Push the short job (Docker) | It is picked up, runs and is green; status and log show it; the instance is gone; the fleet is back at zero | Hand | Ready, debug build |
| M22 | − | Push the job that fails; cancel the long job at the forge | One red, one cancelled; both instances are gone | Hand | Ready, debug build |
| M23 | − | Give a wrong token, one without rights, one that was revoked during a run | The account shows the reason and what to do; other accounts go on | CI, stand-in; Hand | Ready, debug build |
| M24 | − | Stop the forge for five minutes, start it again | An alert, waits that get longer, then normal work without a click | CI, stand-in; Hand | Ready, debug build |
| M25 | − | Stop Docker while a job runs; start the fleet without Docker | The reason is on Health and in Diagnostics; it goes on when Docker is back | CI, stand-in; Hand | Ready, debug build |
| M26 | − | Close the lid for ten minutes during a job; change the network; fill the disk | No double runner, no lost instance; the full disk is reported | Hand | Ready, debug build |
| M27 | + | `kinhin doctor` on a good machine, then with one thing missing | Exit code 0, then 1 with the missing thing. Tart and Apple container have their rows | CI, stand-in; Hand | Ready |

### 5.4 Updates (Sparkle)

Use an older signed build, a local feed (`KINHIN_UPDATE_FEED`) and a newer build signed with the same key.

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M28 | + | Check for updates with a newer version in the feed; install it | The app starts again as the new version; the daemon of its bundle is restarted; a running job goes on | CI, stand-in: `channel_updater_test`, `updates_card_test`. Hand | Needs a build with a key |
| M29 | + | Repeat M28 in each launch mode | In "Menu bar only" the update window comes to the front | Hand | Needs a build with a key |
| M30 | + | Check with nothing newer | "is up to date" with the time of the check; no window stays open | CI, stand-in; Hand | Needs a build with a key |
| M31 | − | Check offline; use a feed that is not XML | An error with a reason; the next check works | CI, stand-in; Hand | Needs a build with a key |
| M32 | − | Offer an update with a wrong signature | Refused; the old version stays and works | Hand | Needs a build with a key |
| M33 | − | Open a build without a key | The card says that this copy does not update itself; no check happens | CI, stand-in; Hand | Ready |
| M34 | + | Update from the last Swift release through its own updater | As M5 | Hand | Needs signing |

### 5.5 Shortcuts and Siri

Actions: fleet status, start, stop, pause, resume, run diagnostics, turn auto-resume on and off, delete a VM, diagnose a VM.

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M35 | + | Find every action in Shortcuts and run each with the app open, hidden and closed | Each answers with a sentence. A closed app starts by itself | CI: `check (macos-latest)` proves that they are in the app; stand-in: `mac_intents_test`, `fleet_intents_test`. Hand | Ready |
| M36 | + | Say "How's my kinhin fleet", "Start kinhin" and "Run kinhin diagnostics" to Siri | Siri runs the action and speaks the answer | Hand | Ready |
| M37 | + | Run a shortcut that was made with the Swift app | It works without an edit | Hand | Needs the final bundle id |
| M38 | − | Run an action before the setup is finished, and one with the daemon stopped | It says what to do; after 20 seconds at most it gives up with "Open kinhin and try again" | CI, stand-in; Hand | Ready |
| M39 | − | Run start twice at once | The second says "The fleet is already starting or stopping. Try again in a moment." | CI, stand-in; Hand | Ready |
| M40 | − | Stop the fleet and delete a VM with the Mac locked; delete a VM that is gone | Locked: macOS asks to unlock first. Gone: it says so | CI, stand-in; Hand | Needs a VM |

### 5.6 Menu bar, window and launch settings

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M41 | + | Open the menu while idle, running, paused and unreachable | Title and rows match the Fleet page; Start, Stop, Pause and Resume work | CI, stand-in: `tray_test`, `menu_host_test`. Hand | Ready, debug build |
| M42 | − | Keep the menu open while a job starts and ends | The menu does not jump; it is right when opened again | CI, stand-in; Hand | Ready |
| M43 | − | Click a VM in the menu | It asks before it deletes; Cancel changes nothing | CI, stand-in; Hand | Needs an instance |
| M44 | + | Try "Window + menu bar", "Window only" and "Menu bar only"; close the window in each | Dock icon and menu bar icon match the choice; closing hides or quits as the choice says | CI, stand-in: `launch_card_test`, `window_host_test`. Hand | Ready |
| M45 | + | Move and resize the window, quit, open it | Same place and size, never under 350 × 500 | CI, stand-in; Hand | Ready |
| M46 | − | Remember a place on a second screen, unplug the screen, open the app | The window is on the screen that is left | Hand | Ready |
| M47 | + | Turn on "Launch kinhin at login", log out and in | It starts in the chosen mode and is listed in System Settings → Login Items | CI, stand-in: `login_item_test`. Hand, release build | Ready |
| M48 | − | Turn it off in System Settings, open the app | The switch shows that it needs approval and where to give it | CI, stand-in; Hand | Ready |
| M49 | − | Open the app twice | The first window comes to the front; there is one icon | CI, stand-in: `only_copy_test`. Hand | Ready |
| M50 | − | End the app with `kill -9`, open it | It opens normally. After a real crash of the app it says so once and names the log folder | CI, stand-in; Hand | Ready |
| M51 | + | Cut, copy, paste and undo with the keyboard; use the app with VoiceOver, in German and in dark mode | All work; every button has a name | CI: layout and label tests. Hand | Ready |

### 5.7 Notifications and keep-awake

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M52 | + | Let a task fail; make the fleet need attention | macOS asks for permission at the first message, not at launch. One message for each event; a click opens the page | CI, stand-in: `fleet_alerts_test`, `task_alerts_test`. Hand | Ready |
| M53 | − | Deny the permission; turn on Focus | No message, no error; the app still shows the event | Hand | Ready |
| M54 | − | Stop the daemon while the app runs | "kinhin fleet not responding" once, not at every poll | CI, stand-in; Hand | Ready |
| M55 | + | Start the fleet, run `pmset -g assertions`; then pause, stop and quit | `caffeinate` is listed while the fleet runs, and gone after each of the three | CI, stand-in: `process_keep_awake_test`. Hand | Ready, debug build |
| M56 | − | End the app with `kill -9` while the fleet runs | `caffeinate` ends too | Hand | Ready, debug build |

### 5.8 Sandbox for tasks

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M57 | − | Run a sandboxed task while `kinhin-macos-helper` or a program of the sandbox is missing | Refused with a reason; it never runs without the sandbox | CI, stand-in; Hand | Ready |
| M58 | + | `sudo kinhin sandbox install`, `kinhin sandbox status`, a `strict` task | The run gets a user of its own; it is gone afterwards | CI, stand-in: `cli/sandbox.rs`. Script: `scripts/rust/sandbox-mac-test.sh` | Ready |
| M59 | − | Let the script attack from inside | No write outside the run, no read of the keychain or of decoy keys, no `launchd` job, no port, socket or shared memory, no process left | Script, as M58 | Ready |
| M60 | − | Break the tools: remove `srt`, `rg` or `node`; install without `sudo` | Each is named with how to fix it | CI, stand-in; Hand | Ready |
| M61 | + | `sudo kinhin sandbox allow-own-user`, a run, `refuse-own-user` | Runs as you while allowed; refused after | CI, stand-in; Script | Ready |
| M62 | + | `sudo kinhin sandbox uninstall`, also on a Mac where the Swift app made the users | No `_kinhinsb` user and no file of theirs stays | CI, stand-in; Hand | Ready |
| M63 | − | Run the hostile suite of the Swift app: `scripts/hostile.sh` | All suites pass. It is what the Rust sandbox has to match | Script, Swift engine | Passed on 2026-12-21 for Swift |

Not ported to Rust yet, so without a Rust check: the `xcode` profile, `inspect_tls`, what a run leaves for the next user, git hooks, and one task looking at another.

### 5.9 Apple container and Tart

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M64 | + | `container system start --enable-kernel-install`, then `scripts/rust/container-test.sh` | Create, run, stop and remove work; nothing stays | Script. CI has only stand-ins | Ready |
| M65 | + | A real job in Apple container, `shared` and then `strict` | Green; the container is gone | Hand. First make the image with the Rust `kinhin image prepare --container` | Ready, debug build |
| M66 | − | From a `strict` container, reach the Mac, the LAN, another container and the internet | Only the internet and the forge answer | Script, same as M64; Hand | Ready |
| M67 | − | `docker: true` cache, `scale_set` with pools; macOS 15; service stopped | Each is refused with its reason | CI, stand-in; Hand | Ready |
| M68 | − | A config with `tart:` and the Rust daemon on Linux or Windows | Refused by name; nothing starts | CI; Hand | Refused |
| M69 | + | A macOS and a Linux job in a Tart VM with the Swift engine | Green; the VM is gone. The same check applies to Rust, with an image that it made itself | Script: `scripts/e2e.sh` in `e2e.yml` | Rust: tried, [5.13](#513-results-of-tart-and-apple-container-with-the-rust-engine); Swift blocked by B7 |
| M78 | + | Bitbucket with the default `strict` and the Rust engine: three steps, one that fails and one that is stopped, in a macOS VM, a Linux VM and an Apple container | Each step has a new VM or container and finds nothing of the one before; the result and the output are on Bitbucket; no VM, disk (`hdiutil info`) or process of the runner stays | CI, stand-in; Hand | Ready, never tried |
| M79 | − | During such a step: end the daemon, end the helper with `kill -9`, fill the disk, remove Softnet | A new daemon goes on with the step; what a dead helper left is removed; a full disk fails the step; `kinhin doctor` names what is missing | CI, stand-in; Hand | Ready, never tried |
| M80 | + | `job_resources: {enabled: true}`; a job with `kinhin-cpu-6` and `kinhin-memory-12gb` in a macOS VM, a Linux VM and an Apple container; the job prints its CPUs and memory | The guest has 6 CPUs and 12 GB; an ordinary job beside it has the configured size; `kinhin jobs` shows the size while it waits | CI, stand-in; Hand | Ready, never tried |
| M70 | − | Delete a running VM by hand; ask for a third macOS VM | The job is reported as lost; the third waits, because Apple allows two | Script, Swift engine | As M69 |

### 5.10 Strict jobs, Docker and host mode

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| M71 | − | A Docker route with the default `strict` | Refused: "the Docker runtime on macOS puts every runner in one shared VM"; an alert and a line on Isolation | CI, stand-in; Hand | Refused |
| M72 | + | The same route with `shared` | M21 | Hand | Ready, debug build |
| M73 | − | `strict` with a forge on a private address; Gitea before 1.24; Forgejo before 15 | Refused with the reason, in the account and in the last step of the setup | CI, stand-in; Hand | Ready, debug build |
| M74 | − | A host route without `consent: true`; for a whole organization; with `strict` | Each refused with its reason | CI; Hand | Ready |
| M75 | + | `kinhin setup repair host-agent`, then a host job with consent | The agent has the published checksum; the job runs as you and is green | CI, stand-in; Hand | Ready, debug build |
| M76 | − | A host agent with a wrong checksum; no network | Nothing is installed; the old agent stays | CI, stand-in | Ready |
| M77 | − | A host job that starts a background process; cancel it | The process ends too. A process that made a session of its own can escape on macOS: note it, it is a known limit | CI, stand-in; Hand | Ready, debug build |

### 5.11 Results of the first round on a Mac

2026-12-24. **Mac:** a physical one with macOS 27.2.1, Docker Desktop and Apple container, with debug builds. **VM:** a new Tart VM with macOS 26.6.2, with the package of `scripts/app-package.sh`, signed ad hoc. The commits are those of the branch `verify/rust-mac`, which starts at `5ff9a3be`.

| Checks | Where | Result |
|---|---|---|
| M1, M9 | VM | Failed at first: launchd was still starting the daemon (`state = xpcproxy`), and the install took itself back. Fixed; then the setup opened and the daemon ran. The app was copied by a script, not dragged |
| M3 | VM | Passed |
| M6 | VM | The daemon part passed, with `kinhin daemon uninstall`. The button was not tried |
| M10 | VM | Passed for the daemon, with a restart of the system while the app was open. There was no fleet to start |
| M12, M13 | VM | Without a job: the daemon was restarted, and launchd started it again within a second after `kill -9` |
| M14, M15 | VM, Mac | Passed |
| M17 | VM | Passed: the app says that this build cannot install the daemon |
| M19 | VM | **Open:** the setup says nothing about a daemon of another version. The banner of the other pages was not reached |
| M21, M22, M24, M25, M72 | Mac | Passed as far as the scenarios of `scripts/rust/live-test.sh` go, all with Docker and `shared`. Of its 18 scenarios 8 run on a Mac; the other 10 skip themselves: the seven on the machine itself, the full disk and the two with `strict`. A job cancelled at the forge (M22) is in a skipped one. Docker was taken away with a socket of the test's own |
| M27, M67, M68, M71, M73, M74 | Mac | `kinhin doctor` refused each with its reason. Not tried: macOS 15, a stopped `container` service, an old Gitea or Forgejo |
| M49 | VM | Failed at first: a release build lost its lock at the first garbage collection, and two copies ran. Fixed, also for Linux |
| M50 | VM | Opened normally after `kill -9`. A real crash was not tried |
| M54 | VM | The banner came. The notification was not seen |
| M58, M59, M61, M62 | VM | Passed: 9 of 9 attacks held, and nothing stayed but the empty folder `/Library/Application Support/Kinhin` |
| M64 | Mac | Passed: 3 of 3 |
| M66 | Mac | Only what the script of M64 tries |

`app/tool/live_setup.sh` was run on the Mac without its last part, a `reset`, which would reach the daemon that is installed there. The wizard connected a throwaway Gitea, started the fleet, and a real job in Docker succeeded.

It also showed a bug: a Gitea job that asks for a label no runner has made kinhin start container after container. Fixed in the Rust engine, with a scenario in `scripts/rust/live-test.sh`, which passes. By its code the Swift engine does it too; that was not run.

### 5.12 Results of the second round on a Mac

2026-12-24, in a new Tart VM with macOS 26.6.2. The package of `scripts/app-package.sh` was built there from `3a022041` and then from `cf7f6c89`, signed ad hoc. Jobs ran in host mode for a throwaway Gitea.

| Checks | Result |
|---|---|
| M4 | Passed: the link is made and `kinhin --version` answers. A `kinhin` of something else was not tried |
| M7, M8 | Passed. No, and a wrong word, change nothing; the plan names the running job. Yes removes config, token and daemon. Sandbox users were not installed |
| M11 | Passed: pause from the menu bar, resume from the CLI, and stop during a job, which leaves no instance and no process |
| M12, M13 | Passed with a job: it went on through a restart and through `kill -9`, with one runner. The daemon answered again after 2 s and 1 s |
| M16 | Passed, but not as written: a plain restart waits up to 10 minutes and says for what; it does not refuse. `--force` cancels the task |
| M20 | A fleet on a host route starts and runs jobs. The steps of the setup do not count such a route; the setup is over when the app is opened again while the fleet runs |
| M23 | Passed: a wrong, a weak and a revoked token each give their reason. The job that ran when the token was revoked ended green, and a new token is used without a restart |
| M35 | **Open:** all ten actions are in Shortcuts, but none runs. macOS refuses an app without a Team ID (`linkd`: "Rejecting invalid client due to requiresValidatedBundle"). Needs a signed build |
| M38, M39 | Need a signed build, as M35 |
| M41, M43 | Passed. Unreachable was not looked at in the menu; Cancel changed nothing |
| M44, M45 | Passed: each choice does what it says. The window comes back with its size, and moved so far that all of it is on the screen |
| M47 | Passed after a restart of the system. macOS listed it as `kinhin_app` and not as Kinhin. Changed since with a translated name, which was tried on a bundle with these settings and not yet in System Settings |
| M48 | Taken out of the list in System Settings, the switch is off. The state "needs approval" was not reached |
| M51 | In part: select all with the keyboard, German and dark mode. VoiceOver, undo and paste were not tried |
| M52, M53 | **Open:** the app asks at the first message and not at launch, but macOS answers with an error and shows nothing. It is probably the missing signature |
| M55, M56 | Passed: `caffeinate` ends with a pause, with Quit and with `kill -9` |
| M60 | Passed for `srt`, `rg`, `node` and an install without `sudo`. A missing tool is only called "not installed", without how to install it |
| M75, M77 | Passed. A background process ended within a second of the cancel |
| M76 | Without a network nothing is installed and the reason is given. A wrong checksum was not tried |

A reload of the config was tried during a real job, from the CLI and from the app: a new poll interval, capacity, isolation and a removed route were taken over, another repository was refused, and the jobs ended green.

Still to do:

- **Need a signed build:** M2, M5, M34, M35, M38, M39, M52, M53, and the notification of M54. **Need a key or a feed:** M28 to M33, M37.
- **Need somebody at a Mac:** M26, M36, M46, and VoiceOver in M51.
- **Need a real Tart VM of the Rust engine:** M40. M69 and M70 are in 5.13.
- **Not tried:** M19 on the pages, and M42.

### 5.13 Results of Tart and Apple container with the Rust engine

2026-12-25, on a physical Mac with macOS 27.2.1, with debug builds of `6ddca0dd` and tokens from the environment. The forge was a throwaway Gitea, which `strict` refuses because its address is private, so the real jobs were `shared`. The VMs had `tart_softnet: true` and reached it through a tunnel.

| Checks | Result |
|---|---|
| `KINHIN_CONTAINER_BAKE=1 scripts/rust/container-test.sh` | Passed: the image is made twice, then 3 of 3 |
| `KINHIN_TART_BAKE=1 scripts/rust/tart-test.sh` | The image is made twice, with macOS, in less than a minute each. All 3 tests passed. One of them had to be repeated alone: another macOS VM of this round had taken the second of the two places |
| M65 | Passed for `shared`: two jobs in a container of a named pool, which then went. `strict` needs a public forge |
| M69 | Passed: a job in a macOS VM of the default image and jobs in Linux VMs of a named one. The images were made by the Rust CLI |
| M70 | In part: a warm VM that is killed is replaced within 30 s. A VM killed during a job, and a third macOS VM, were not tried |
| Warm VMs | Passed: claimed and registered in a second or so, used once, and replaced when their image was made again |
| Restart | Passed: after `kill -9` of the daemon during a job in a VM the next one went on, and the job ended green. A reload kept a VM that was starting |
| Images over RPC | Passed for `prepare_image`: start, output, a second one refused, cancel, and to the end. `install` and `start_container_service` were not tried, because this Mac has both |
| `image rollback` | Only its refusal: no image had two versions |

Found, and open:

- **A job that only a container pool fits boots macOS VMs.** Without a route or a `kinhin-container` label it goes to the default runtime. Its labels are asked for because the container pool has them, so a macOS VM starts that can never take it. **Fixed since**, and seen on the Mac: such a job goes to the pool that has its labels, and one that no pool can take starts nothing and says why in the queue and in the alert `unservable-jobs`.
- **A container pool without room says nothing.** With `default: tart` and no `budget` for `appleContainer`, its jobs wait. Neither the log, nor `status`, nor `doctor` gives the reason. **Fixed since**, and seen on the Mac in the log, the status and `doctor`: the alert `no-room:appleContainer/POOL` (`no-room:docker`, `no-room:tart`) names the pool and the key that gives it room.
- **A VM that ends while it starts is noticed only after `boot_timeout`**, 5 minutes: `await_address` does not look whether `tart run` has ended, as the making of an image does. A third macOS VM ends like that. **Fixed since, and seen on the Mac:** the start fails within seconds with the last lines of `tart run`, and names the limit of two macOS VMs.
- **Without `tart_softnet` the VMs can get the addresses of the local network.** macOS gave them `192.168.68.0/24`, which the Wi-Fi had too. The internet still worked, but the way to other devices there led to the VMs. **Told since, not yet run on a Mac:** while a VM runs, `kinhin doctor` warns in its security part, names both networks and says to set `tart_softnet: true`. The default stays as it is.

The fixes on the same Mac, 2026-12-25, with a debug build of `a15bb4f7`, `tart_softnet: true` and a throwaway Gitea:

- A job for `[self-hosted, linux, boxes]` started no VM. Without a budget the reason was there. With one the job ran in a container and ended green.
- A third macOS VM, beside two of another kinhin, failed within a second and named both. Those two went on.
- A Linux VM whose `tart run` was killed while it booted was given up at once, and the next one was ready 19 s after the kill.
- The daemon and the `tart run` of a VM that booted were killed together. The next daemon started the VM again, and it was ready 7 s after the restart. Its image had no runner, so it got no further.

Not tried: a VM without `tart_softnet`, and so the warning about the addresses.

Benchmarks, containers and `cleanup` on the same Mac, 2026-12-25, with a debug build of `e8f51b00`, a macOS image that it baked itself, and a throwaway Gitea:

- `bench boot` and `bench casual` measured a macOS VM (ready after about 20 s) and Apple container (0.7 s). `large` ran in Apple container. `xcode` was skipped, because the image has no Xcode.
- With jobs running, a benchmark without `--yes` was refused. With it, a job that came meanwhile waited and ended green afterwards. A second benchmark was refused.
- Ctrl-C removed the VM. After the daemon was killed, the next benchmark removed the VM that was left. Until then that VM runs on and has one of the two places for macOS VMs, also when a daemon starts again. **Fixed since**, not yet seen on a Mac: a daemon that starts removes it.
- `container_stop`, `container_restart` and `container_delete` refused the container of a running job. A container and a volume that kinhin did not make were stopped, started and deleted.
- `cleanup` left the instances of a daemon alone. With another support folder, `cleanup --image` lists the `kinhin-firewall-init` images of the kinhin beside it, because it knows them by name only. Only a
  dry run was done. That stays so: the image is named after its content, all of them share it, and whoever needs it next builds it again.
- `status`, `watch`, `jobs`, `queue`, `pipeline`, `runtimes` and `mcp` answered with real jobs.

## 6. Windows

Windows supports Docker, with Linux or Windows containers, host mode, and Hyper-V VMs for GitHub, which are not needed for G7. Tart, Apple container and the sandbox for tasks are refused.

### 6.1 Installer

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W1 | + | Install the MSI | `C:\Program Files\kinhin`, a Start menu entry, `kinhin` in `PATH`; nothing starts by itself | CI: `package (windows)` | Ready |
| W2 | − | Download it with a browser and open it as an ordinary user | Windows asks for an administrator. SmartScreen warns, because the file is not signed | Hand | Ready; warns until it is signed |
| W3 | − | Install a damaged MSI; install an older version over a newer | Both refused; the installed version works | CI: `package (windows)` | Ready |
| W4 | + | Upgrade while the app and the daemon run | The new version is there and starts; files in use are replaced, if needed after a restart of Windows | CI: `package (windows)`. Hand: the restart | Ready |
| W5 | − | Let an upgrade fail halfway | The old version is back and works | CI: `package (windows)` | Ready |
| W6 | + | Uninstall in Settings → Apps | Program, Start menu entry and `PATH` entry are gone; `%LOCALAPPDATA%\Kinhin` stays | CI: `package (windows)`. Hand: from Settings | Ready |
| W7 | + | `kinhin reset --scope all` before W6 | Config, tokens and history are gone | CI, stand-in; Hand | Ready |
| W8 | + | W1 on Windows 10, on Windows 11 and on ARM; with a user name that has spaces and umlauts | Works; on ARM under emulation | Hand | Ready |

### 6.2 Daemon and service

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W9 | + | `kinhin daemon` in a terminal, `kinhin status` in another | Status answers with exit code 0; Ctrl-C ends the daemon cleanly | CI: `package (windows)` and the pipe tests in `Rust`. Hand: Ctrl-C | Ready |
| W10 | − | `kinhin daemon install` with a debug build; while a daemon runs in a terminal; without `kinhin-background.exe` | Refused with the reason; no task is made | CI, stand-in: `installed/agent.rs`, `installed/task.rs`. Hand | Ready |
| W11 | + | `kinhin daemon install`, log off and on, `restart` during a job, `uninstall` | The daemon runs after log-on without a window; restart keeps jobs; uninstall leaves no scheduled task | CI: `package (windows)` installs, restarts and removes it, without a logon or a job. Hand: the rest | Ready |
| W12 | − | Ask the pipe as another user; start a daemon when the pipe's name is taken | Access denied; the client does not talk to a stranger's daemon | CI: `rpc/windows.rs`, `transport/windows.rs`. Hand: a second real user | Ready |
| W13 | − | Run the daemon as administrator and `kinhin status` as yourself | The CLI cannot reach the daemon ([a known limit](../../rpc-protocol.md#the-named-pipe-on-windows)); its message must not claim that none runs | Hand | Ready; message not known |
| W14 | − | End the daemon in Task Manager during a job, start it again; close its terminal | A Docker job is adopted, a host job has ended with its job object; no second runner | Hand | Ready |
| W15 | − | Start a second daemon; damage `fleet.json` | As M14 and M15 | CI; Hand | Ready |
| W16 | + | `kinhin auth --token-stdin`, look in Credential Manager, remove the account | The token is there, never in a file or a log; it is gone afterwards | CI: real Credential Manager. Hand | Ready |
| W17 | − | `kinhin auth` without `--token-stdin`; a token over 2,560 bytes; over SSH | Each says what is wrong; no token is shown | CI, stand-in; Hand | Ready |

### 6.3 Setup in the app

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W18 | + | Open the installed app without a daemon | It installs the daemon as a task and connects | CI, stand-in: `daemon_controller_test`, `daemon_service_test`. Hand | Ready |
| W19 | + | Start the daemon in a terminal, go through the setup, finish | The app connects; the fleet starts; the runner is at the forge | CI, stand-in, all with a fake daemon. Hand | Ready |
| W20 | − | Setup without Docker Desktop | It offers the download page, not an installation | CI, stand-in; Hand | Ready |
| W21 | − | Setup with a wrong token, an unreachable forge, a forge with its own certificate | The reason stands at the field; Back keeps what was typed | CI, stand-in; Hand | Ready |
| W22 | + | Every page at 350 × 500, at 150% and 200% scaling, dark, in German, with Narrator | Nothing is cut off; every button has a name | CI: layout and label tests. Hand with `KINHIN_DEMO` | Ready |

### 6.4 Docker mode

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W23 | + | `kinhin image prepare --docker`, a `shared` route, push the short job | Green; status and log show it; the container is gone; back at zero | Hand. A hosted runner cannot do it | Ready, by CLI |
| W24 | − | The job that fails; cancel the long job | As M22 | Hand | Ready, by CLI |
| W25 | − | Docker Desktop not installed; not started; stopped during a job | "install Docker Desktop"; "start Docker Desktop"; the fleet goes on when it is back | CI, stand-in; Hand | Ready, by CLI |
| W26 | − | Switch Docker Desktop to Windows containers, with a `docker.platform` of Linux | "Docker runs Windows containers, and kinhin needs Linux ones", with where to change it | CI, stand-in; Hand | Ready, by CLI |
| W27 | − | Sleep and wake during a job; `wsl --shutdown`; a full disk | No double runner; the reason is shown | Hand | Ready, by CLI |
| W28 | − | A wrong or revoked token; the forge away for five minutes | As M23 and M24 | CI, stand-in; Hand | Ready, by CLI |

**Windows containers** ([14](14-windows-host.md#windows-containers)) need Hyper-V and a Docker that runs Windows containers. GitHub's Windows Server
machine does (`Rust` → `Windows containers`), so CI runs both tests on every change: `scripts/rust/windows-container-test.sh` makes an image and runs real jobs of a throwaway Gitea, and `windows_live` starts the runners of the other forges. No Windows 10 or 11 PC and no real job of GitHub has tried them. Start there with `cargo test -p kinhin-runtimes --test docker -- --ignored windows_live`: it starts a real container, runs GitHub's real
runner in it with a wrong token, and removes it.

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W49 | + | `docker.platform: windows/amd64`, `isolation: shared`, a GitHub repository, a job with `runs-on: [self-hosted, windows, x64]` | Green; `docker inspect` shows the isolation `hyperv`; the container is gone afterwards; back at zero | CI, stand-in; `windows_live`; a real job of Gitea in `windows-container-test.sh`; Hand: GitHub | Ready, by CLI; passed with Gitea |
| W50 | + | W49 on Windows 11, on Windows 10 and on Windows Server; with an account for all repositories of an organization, which registers with a JIT config | As W49 | Hand | Ready, by CLI; never tried |
| W51 | + | `kinhin image prepare --docker` with a `provision_script:`; the same with **Build image…** in the app; then W49 with that image | It builds; no container downloads a runner; the script's tools are there | CI, `windows-container-test.sh`; Hand: the app | Ready |
| W52 | − | Docker Desktop runs Linux containers; Hyper-V is off; an image that is not there | Each says what is wrong and what to do; no container stays | CI, stand-in: the first. Hand | Ready, by CLI |
| W53 | − | A job that fails; cancel a long job; end the daemon during a job; no network during the download of the runner | As W24; the job survives the daemon; the runner's failure is in the log | CI, stand-in; all but the last with Gitea in `windows-container-test.sh`; Hand | Ready, by CLI |
| W54 | − | `strict`, a Bitbucket account, `runners_per_vm: 2`, a task in Docker, a benchmark, managed toolchains in the image | Each refused with its reason; nothing starts | CI | Refused |
| W64 | + | On the Docker card of the app and in the wizard, choose **Windows (amd64)**, and Linux again | The config has the platform and the image of that system; an arm64 PC and other systems do not offer it | CI; Hand | Ready |
| W65 | + | W49 with a real GitLab, Buildkite and Azure DevOps | As W49 | `windows_live`: the runners start; Hand: a real job | Ready; no real job yet |

**Hyper-V VMs** ([14](14-windows-host.md#hyper-v-vms)) are chosen with `hyperv:` in the config, by hand. Run the steps as a user in the group *Hyper-V
Administrators*, in a terminal that is not elevated unless a step says so.

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W55 | + | `cargo test -p kinhin-runtimes --test docker -- --ignored hyperv::live::a_vm_without_windows` | Passes; Hyper-V Manager shows no VM and no switch `krtlive` afterwards | `Hyper-V VMs` in CI; Hand | Passes in CI (Windows Server 2025, 2026-12-26); no Windows 10 or 11 PC yet |
| W56 | + | A `.vhdx` with an installed Windows (generation 2) and an administrator in it: set `KINHIN_HYPERV_DISK`, `KINHIN_HYPERV_USER` and `KINHIN_HYPERV_PASSWORD`, then the same with `hyperv::live::windows_in_a_vm` | Passes. If only the last check fails, the scheduled task of a runner would not go on: see the open points in 14 | Hand | Ready; never tried |
| W57 | − | W55 as a user outside the group; with Hyper-V off | "add it to the group Hyper-V Administrators"; "turn on Hyper-V" | CI, stand-in; Hand | Ready; never tried |
| W58 | + | `hyperv:` with the disk of W56 and `isolation: shared`, `kinhin auth set --hyperv`, a GitHub account; a workflow with `runs-on: [kinhin-hyperv]` | `kinhin doctor` has two good rows about Hyper-V; the job passes; afterwards no VM, no folder in `hyperv` of the support folder, no runner at GitHub | Hand | Ready, by CLI; never tried |
| W59 | − | W58 without the password, with a wrong one, with `isolation: strict`, with a Gitea account, with `runners_per_vm: 2` | No fleet, and the command that stores it; the VM is given up and the log names the last try; the others are refused by name | CI, stand-in; the wrong password by hand | Ready, by CLI |
| W60 | + | `kinhin image prepare --hyperv --windows-iso ISO --edition "Windows 11 Pro" --target C:\VMs\windows.vhdx` in an elevated terminal, with an ISO from Microsoft; then W56 and W58 with that disk | "base disk ready" and a config to copy; no VM and no folder `….kinhin-building` stay; the file is read-only; the job starts without a download of the runner | CI, stand-in; Hand | Ready; never tried |
| W61 | − | W60 without `--edition`; with an edition that is not there; in a terminal that is not elevated; with the same `--target` again; Ctrl-C while Windows is unpacked | The editions, twice; "Run as administrator"; "is there already"; "cancelled". Never a new disk, and no ISO or disk stays attached | CI, stand-in; Hand | Ready; never tried |
| W62 | − | On Linux `scripts/rust/hyperv-guest/build.sh attack.efi`, then in an elevated terminal `KINHIN_HYPERV_ATTACK_GUEST=attack.efi` and `cargo test -p kinhin-runtimes --test docker -- --ignored hyperv::attack` | Passes: the guest reaches the PC and a second VM only without the rules | `Hyper-V VMs` in CI; Hand | The job shows the last run on Windows Server 2025; never tried on Windows 11 |
| W63 | − | The attack on the Default Switch of Windows 11 Pro, with the Windows of W60: the probe before the runner registers, then a job that is administrator and tries the PC, the LAN, a second VM, IPv6, its own MAC address and forged ARP; again after the PC restarted | Nothing answers but names at the gateway and the internet, and a second VM never takes the attacker for the PC, which it does in CI today. Only then `strict` may be allowed | Hand | Needs a PC and a test build with `tries_strict` |
| W66 | + | `job_resources: {enabled: true}`; a job with `kinhin-cpu-4` and `kinhin-memory-8gb` in a Hyper-V VM and in a Windows container | The guest has 4 CPUs and 8 GB | CI, stand-in; Hand | Ready, never tried |

### 6.5 Host mode

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W29 | + | `kinhin setup repair host-agent`, then a job with consent for Gitea, Forgejo, GitHub and GitLab | The agent has the published checksum; each job is green | CI, stand-in; Hand | Ready, by CLI; never tried |
| W30 | − | No consent; a whole organization; Bitbucket; Buildkite; Azure | Each refused with its reason | CI, stand-in; Hand | Ready |
| W31 | − | A job that starts a background process; cancel it; end the daemon | Every process of the job ends | CI: job object tests. Hand: a real job | Ready, by CLI |
| W32 | − | A work folder with spaces, umlauts and a path over 260 characters; an antivirus that holds a file | The job runs or names the path; clean-up tries again and reports what is left | Hand | Ready, by CLI |
| W33 | + | Read the consent text in the app | It says that a job can read kinhin's tokens and use Docker | CI: text tests. Hand with `KINHIN_DEMO` | Ready |

### 6.6 Strict jobs and tasks

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W34 | − | A Docker route and a host route with the default `strict` | Both refused. Docker: "on Windows puts every runner in one shared VM". No `strict` job runs on Windows | CI, stand-in; Hand | Refused |
| W35 | − | A sandboxed or `strict` task; every `kinhin sandbox` command that changes something | "Windows has no sandbox for tasks"; nothing runs without protection | CI; Hand | Refused |
| W36 | − | A config with `tart:` or `container:` | Refused by name | CI | Refused |
| W37 | + | A task with `isolation: none`, and one with `runtime: docker` and `shared` | Both run; output and exit code are in the history | CI: PowerShell task tests. Hand: Docker | Ready, by CLI |
| W38 | − | A task that runs too long; one that is cancelled | It ends with all its processes; the history says why | CI; Hand | Ready, by CLI |

### 6.7 Updates

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W39 | − | Check for updates in the Updates card of a build without the update key | The check fails and says that this build has no update key; nothing is installed | CI, stand-in: `updates_card_test`. Hand | Ready |
| W40 | + | Install the next MSI by hand | W4; config, tokens and history stay | CI: `package (windows)`. Hand: tokens | Ready |
| W41 | + | Update from the app; nothing newer, offline, wrong signature, a job running | As M28 to M32 | CI, stand-in: `update_client_test`, `command_updates_test`. Hand | Blocked by B6 |

### 6.8 Tray, window and notifications

| # | | Steps | Expected result | Covered by | Now |
|---|---|---|---|---|---|
| W42 | + | Left-click and right-click the tray icon | Left opens the app, right opens the menu; the rows match the Fleet page | CI, stand-in: `tray_test`. Hand; the icon and menu already with `KINHIN_DEMO` | Ready |
| W43 | − | Restart Explorer (`taskkill /f /im explorer.exe`, then `explorer`) | The icon comes back | Hand | Ready; result not known |
| W44 | + | The three launch modes; close the window in each; open the app twice | As M44 and M49, with the taskbar in place of the Dock | CI, stand-in; Hand | Ready |
| W45 | + | "Launch kinhin at login", sign out and in; then turn it off in Task Manager | It starts in the chosen mode; after that the switch shows off and does not turn it on again | CI, stand-in: `login_item_test`. Hand, release build | Ready |
| W46 | + | A failed task, a fleet that needs attention; click the message | One message for each event, with the name kinhin and its icon; the click opens the page, also when the window is hidden | CI, stand-in. Hand, installed by the MSI | Ready |
| W47 | − | Turn notifications off for kinhin; turn on Do not disturb | No message, no error | Hand | Ready |
| W48 | + | Start the fleet, `powercfg /requests` as administrator; then pause, stop, quit and end the app in Task Manager | A request of kinhin while the fleet runs, and none after each of the four | CI, stand-in. Hand | Ready |

## 7. Gaps to close

In the order in which they hold up testing:

1. **The Keychain on macOS** (B1). Done on 2026-12-24, apart from the entries of a signed Swift release.
2. **The app's connection on Windows** (B4). Done on 2026-12-27. The package test also checks that the installed app reaches the daemon.
3. **Two test machines** (B7): a Mac and a Windows 11 PC with Docker Desktop, both registered as runners and online.
4. **End-to-end tests for the Rust daemon.** `scripts/e2e.sh` has no switch for the engine: `KINHIN_ENGINE` is only in documents. The Rust live tests are Unix only (`crates/kinhin-cli/tests/live`); `scripts/rust/live-test.sh` passed on a Mac on 2026-12-24, by hand, with the 8 of 18 scenarios that run there. Nothing exists for Windows.
5. **End-to-end tests for the app.** There is no `integration_test` folder and no comparison with the design's screenshots, which G4 asks for.
6. **CI that finishes.** A new push cancels the run before it, so the macOS jobs may not end. On 2026-12-27 the newest runs of `Rust`, `App` and `App packages` were green on all three systems. Neither `Rust` nor `App` has a required check.
7. **CLI goldens** run only against the Swift program. The contract tests run against both daemons, but not on Windows: they speak over a Unix socket.
8. **The Windows updater** (B6): a release that lists the MSI, then W41 as a CI job. The service (B5) is done, and `package (windows)` tests it.
9. **Signing:** Developer ID and notarization for macOS, a certificate for Windows, a Sparkle key in test builds. `release.yml` does not know the new packages. There is no package for Windows on ARM.
10. **The Swift part of the Mac app** (`app/macos/Runner`) has tests, but no coverage rule.

## 8. Order of work

| Step | Do | Done when |
|---|---|---|
| 1 | Get `Rust`, `App` and `App packages` green on macOS and Windows | One commit is green in all three |
| 2 | On a Mac: 5.1, 5.2, 5.5, 5.6 and 5.7, all that is "Ready" | Each has a result; failures have an issue |
| 3 | On a Mac with a debug build: 5.3, 5.10 and M64 to M67 | A real job is green in Docker, host mode and Apple container |
| 4 | On Windows with the CLI: 6.1, 6.2, 6.4, 6.5 and 6.6 | A real job is green in Docker and host mode |
| 5 | On Windows with the app: 6.3 and 6.8 | The app works with the real daemon on Windows |
| 6 | After B1 and B2: M5, M7, M12, M20 and 5.8 | The packaged app finishes its setup; the hostile tests pass |
| 7 | With signed builds: M2, 5.4, M37, W2 | An update from the last Swift release works |
| 8 | Turn steps 3 and 4 into nightly end-to-end jobs on the two machines, happy and unhappy | Both are green for a week |

Before each release, repeat every hand check of the systems that ship, on the final signed packages. A check may be left out only if a real CI job (not a stand-in) covers all of it.
