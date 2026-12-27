# Flutter app architecture

> Supporting document of [10 Flutter app](10-flutter-app.md). How the code in `app/` is put together and the rules for adding to it. How the app looks is in
> [flutter-design.md](flutter-design.md). The code exists since 2026-12-24, with Fleet as the first page.

## 1. Layers

```
 main.dart, app.dart     start-up: create the state objects and hand them to the widgets
        |
       ui/               widgets, theme, words            uses provider and slang
        |        \
     state/     models/  state: ChangeNotifiers.  models: answers arranged for a page
        |                neither knows a widget or a word
     client/             one client per area, each in two versions: the daemon and one in memory
        |
      rpc/               socket or relay, framing, deadlines, failures
        |
  schema/, kinhin_schema types: written by hand until the daemon has the method, then generated

     desktop/            opens links and chooses files; used by ui/
```

| Layer | May import | Holds |
|---|---|---|
| `schema/` | nothing | Types of the RPC methods that the daemon does not have yet. When a method lands, its types move to the generated `kinhin_schema` |
| `rpc/` | nothing | One call to the daemon: over its socket, or on Windows through the CLI (`relay_channel.dart`). Every way it can fail is an `RpcFailure` type |
| `client/` | `desktop`, `rpc`, `schema` | `KinhinClient`: the fleet's calls, and one client for each other area (`client.tasks`, `client.config`). `LocalDaemon` does what no daemon can, with the CLI in the bundle. `fake/` has them in memory, where actions really change things |
| `models/` | `schema` | Pure functions from an answer to what a page shows (`FleetOverview`), and drafts of a form with their checks |
| `state/` | `client`, `models`, `rpc`, `schema` | `LiveController` and its subclasses, `Poller`, `JobsController`, `ShellModel` (where the user is) |
| `desktop/` | nothing | What the app uses of the system, an interface each: `Desktop` (links, paths, files), and in `SystemServices` the window, the Mac's menus, the tray, notifications, staying awake, the login item, the Mac's Shortcuts actions and the updater. Each has a real version and a fake one for tests |
| `i18n/` | nothing | The strings and slang's generated code |
| `ui/` | `desktop`, `i18n`, `models`, `rpc`, `schema`, `state` | `theme/`, `components/`, `words/`, `shell/`, `sheets/`, `pages/` |

`app/test/architecture_test.dart` fails when a file imports against this table, and when a layer uses a package that it has no reason to.

## 2. Rules

1. **State and models hold no text and no widgets.** They return typed data (`FleetState.paused`, `DaemonTimedOut`); the page turns it into words and colors.
   So they are tested without Flutter's widget tree and in no language.
2. **One owner per fact.** The fleet's status is in `FleetController` and nowhere else. A page derives what it shows on each build and keeps no copy.
3. **The latest question wins.** An answer that arrives after a newer one is dropped, and nothing is published after `dispose`.
4. **An action is never repeated by itself**, and only one runs at a time. A second click does nothing. After an action, failed or not, the status is read again.
5. **Failures are values.** `RpcFailure` is sealed, so the compiler lists the places that do not handle a new kind. Any other exception is a bug and is not caught.
6. **The width class is picked once**, in the shell, and passed down. A row that only depends on its own room uses `LayoutBuilder`.
7. **A value that a newer daemon may add is not an error.** Unknown phases and runtimes are shown by the name the daemon sent.

## 3. State: provider

[provider](https://pub.dev/packages/provider) hands the state objects to the widgets and disposes of them. The objects are plain `ChangeNotifier`s.

- App-wide objects are created in `app.dart` and nowhere else.
- An object that only one page needs (a form, an open task) is created by a `ChangeNotifierProvider` around that page, so it ends with the page.
- Widgets use `context.select` for one value, `context.watch` for a page that shows most of the object, and `context.read` inside callbacks.
- A test hands the app a `FakeKinhinClient`; nothing else needs replacing.

**`LiveController<T>`** is the base of every object that follows something in the daemon: it holds the last answer, the failure and the action under way, polls, and drops old answers.
A subclass gives `fetch()` and performs its actions through `act()`. `WhileShown` polls it only while its page is on screen, and `connectionBanners` says what is wrong with the connection.

**Settings** go through `ConfigController`. A page builds a list of `ConfigEdit`s, and the daemon makes all of them or none, for the revision that the page was built from.

**Long work** goes through `JobsController`, one job per place in the app, and `JobPanel` shows it. It goes on when the page or the app closes: Runtimes, Isolation, the sheet of a command and the machine step of the wizard ask for the
work that goes on (`look`) and show it again, each kind at its place in `JobPlaces`. A daemon that was started again does not know its old jobs, so they end as failed. `RpcJobsClient` learns from each answer whether the daemon has these
methods; for one that does not, the pages offer the command for a terminal.

**Methods the daemon lacks:** the client fails such a call with `DaemonTooOld`, as what only the CLI can do does in `RpcSettingsClient`; the page then says "Update the daemon". The fake works, so the page can be
built and tested. A daemon may also answer without all that the pages need: then `LiveController.answersInPart` is true, and the page says the same and keeps the rest.

**Polling:** every 3 s while the window is on screen and 12 s while it is hidden, and at once when it comes back. A look starts only after the one before it ended.

## 4. Text: slang

- [slang](https://pub.dev/packages/slang) turns `app/lib/i18n/<locale>/<area>.i18n.json` into typed Dart (`t.fleet.…`; `_default` holds the shared words), so a missing string or placeholder does not compile. The generated files are
  checked in, and the gate fails when they are out of date.
- English is the base. The other languages are those of the SwiftUI app: ar, de, es, fr, he, it, ja. A string without a translation shows in English, and fails `test/ui/translations_test.dart`. The test also checks
  the plural forms, the placeholders, the commands, and that no text is English by mistake. A word that a language shares with English goes into the test's list.
- `dart run tool/import_translations.dart` finds each English string in the SwiftUI app's `Localizable.xcstrings` and copies its translations, with plural forms and
  placeholders. So use the SwiftUI app's exact English wording where it has one. A translation that is already there is kept.
- **To review:** a machine made the translations that the Swift catalog lacks, and no native speaker has read them. `dart run tool/translations_to_review.dart de` prints them beside the English, and without a
  language it prints how many are left. Who has checked some adds their keys, or the name of a group, to `app/translations-reviewed.json`. The Swift app's own translations are first drafts too
  ([CONTRIBUTING.md](../../../CONTRIBUTING.md)).
- Changing an English text does not change its translations. Change them too, in all seven languages.
- In Arabic and Hebrew an invisible left-to-right mark (U+200E) stands before a number with a Latin unit (`8 GB`), before a path, and after code that ends in a colon. Without it their parts swap places.
- Words from the daemon (an error, a job's name) are shown as they are.

Add a string: put it in its area's file in `app/lib/i18n/en/` and run the import. Translate what it did not find, with the words that the language already uses, then run `dart run slang`.

## 5. Packages

A package needs a reason that a few lines of our own code cannot meet.

| Package | Why |
|---|---|
| `provider` | Hands state to widgets; chosen by Alex |
| `slang`, `slang_flutter` | Typed translations; chosen by Alex |
| `material_ui` | Buttons, dialogs, drawer, tooltips. Flutter 3.50's template uses it, because `flutter/material.dart` is deprecated |
| `url_launcher`, `file_selector` | Opening links and folders, and the system's file dialogs. Both are from the Flutter team |
| `nativeapi` | The item in the menu bar or tray, its menu, and the window: placing, hiding and the Dock icon, on all three systems; launch at login on Windows. `tray_manager` and `window_manager` are thin layers over it |
| `dbus` | Asks a Linux desktop whether it shows tray items at all; where it does not, closing the window quits |
| `flutter_local_notifications` | Notifications with a click that comes back to the app, on all three systems |
| `ffi` | Hands texts to the two Windows calls that keep the machine awake. From the Dart team |
| `path` | Paths by each system's rules, also when a test runs on another system |
| `fake_async`, `flutter_lints` (development) | Tests of timers; the standard lints |

Added when their step starts, not before: an own title bar.

The macOS runner itself links one Swift package, Sparkle, which updates the app as it does the Swift app (see Updates in section 6).

Not used: `go_router` (the app is one route, see [navigation](flutter-design.md#3-navigation)), `freezed` and `build_runner` (the types are generated already, and slang has its own
command), a mocking package (the fakes are real code that demos use too), and a second state library.

Inter and Roboto Mono are bundled in `assets/fonts/` with their licenses, so text has the same width on every system.

## 6. Native code

Each runner sets the minimum window of 350 × 500 itself ([window size](flutter-design.md#5-window-size)). On macOS the App Sandbox is off, and the app needs macOS 15, as the SwiftUI app does. The app's name and bundle id are
still `kinhin_app` and `com.RabinApps.kinhinApp`, so that it can run beside the SwiftUI app; [11](11-packaging-release.md) decides the final ones.

**Window.** The runner creates it hidden, and starts the engine without waiting for it to be seen. `WindowHost` tells the runner `ready` over the channel `kinhin/window`, puts the window
where the user left it (`restoredPlace`), and opens it when the first picture is drawn, or leaves it hidden (`window_rules.dart`). If `ready` does not come within 10 seconds, the runner shows
the window itself, so that a Dart side that failed is seen. Everything goes through `AppWindow`, so call its `open()` and `quit()` and never the system: the place of the window and the Dock
icon depend on it. Because no widget is built while the window is hidden, `WindowHost` draws once when the language changes; the menus outside get their words that way.

Checked by hand on Linux (X11, 2026-12-24): size, position and maximized state come back, also after hiding; the window has its final frame when it first appears; "Menu bar only" with a tray, without
one and before setup; and a Dart side that fails. Not tried: Wayland, macOS and Windows. Try on macOS that the window stays hidden until it is placed, that a maximized one comes back,
the Dock icon in each mode, and a click on it while the window is hidden.

**Polling.** A window on screen and an open menu count as watching: then the fleet's poll is quick, and it asks at once when watching begins. `Poller` notices by the clock that the machine slept,
the same way on every system, and asks within 3 seconds of waking.

**One copy.** `OnlyCopy` lets the app run once for each support directory. The first copy holds a lock on `app.lock`, and a second one asks it over `app.sock` to open its window, and ends. Where the
lock or the socket does not work, the app starts all the same. Checked by hand on Linux (2026-12-24): a second start brings a hidden window back, and after a crash the app starts again.

**The app's own log.** `AppLog` holds what the app did and what failed, and writes it to `logs/kinhin-app.log` in the support directory. The format, the size and the older files are those of `kinhin.log`, but
the file is another one, because two programs cannot rotate the same file. `LogsController` puts its lines among the daemon's. Every line loses its credentials first: `log_redactor.dart` has the rules of
the Swift app, and a test compares them. A controller that is given a credential also calls `AppLog.hide` with it, so do that for a new one. The Swift app also notes every
error dialog. This one notes only failed actions of the fleet, the login item and the updates.

**Failures.** `watchFailures` notes each error that nothing in Dart handled. The app goes on after one, so nothing is said at once. `FailureRecord` keeps the first one in `app-failure.txt`
until the user quits; if the app ends in another way, the next start shows the Swift app's alert. A failure in native code leaves no reason, and so no alert.

**The Swift app's preferences.** The first start on macOS takes over the launch mode, through `OldPreferencesChannel.swift` and `takeOldPreferences`. The rest has no counterpart here; see
[user migration](user-migration.md).

**Menus of macOS.** `appMenus` lists them, and `macos/Runner/AppMenu.swift` builds them from what it gets over the channel `kinhin/menu`. Flutter's `PlatformMenuBar` is not used: it has no
rows for Cut, Copy and Paste, and without those the shortcuts do not work in the system's own panels. It always has both "Settings…" and "Setup…"; the tray has "Setup…" only until setup is
done, as in the Swift app. Elsewhere Ctrl+, opens the settings. Not tried on a Mac yet.

**Tray.** `ui/tray/` decides what the menu says and does, and `Tray` in `desktop/` is all it knows of the system. A hidden window draws no frames, so `TrayHost` listens to the
controllers itself. `desktop/native_tray.dart` only passes this on to the system. No test can load a real menu bar, so it is outside the coverage gate, like `native_window.dart`.
Check it by hand after a change: the item appears, each row works, closing the window hides it, "Open kinhin" brings it back, and "Quit" ends the app. It was checked this way on Linux
(2026-12-24, with a test panel), not yet on macOS and Windows. While the menu is open it can
change what its rows say on macOS and Windows, but not which rows there are: a menu with other rows waits until it closes. On Linux every change waits, because nativeapi does not tell the
panel of a changed row.
The status lines are those of `FleetStatusFormatter.summary` in the Swift app; `ui/tray/tray_text.dart` has them.

**Notifications.** `state/fleet_alerts.dart` finds what is new in each answer of the fleet, `ui/system/alerts_host.dart` finds the words and where a click goes, and
`desktop/native_notifier.dart` shows them. They follow the Swift app's `FleetAlerts`. Nothing of the fleet is told until setup is finished. `TaskAlerts` adds the runs of tasks that went wrong.

- **macOS** asks for permission at the first notification, not at launch. The plugin makes itself the notification center's delegate, which also shows notifications while the app is in
  front, so `AppDelegate` must not set another one.
- **Linux** needs a notification service on the session bus. Without one, nothing is shown.
- **Windows** finds the app of a click by the GUID in `native_notifier.dart`. It must never change.
- A click on a notification from an earlier run does not lead to a page.

**Staying awake.** `ui/system/keep_awake_host.dart` holds the machine awake while the fleet runs and is not paused, and lets go when the fleet does not answer, as the Swift app does. Each
way ends with the app, also after a crash:

| System | How | Why this way |
|---|---|---|
| macOS | `/usr/bin/caffeinate -i -w <the app's process id>` | Idle sleep only, like the Swift app, and no native code of our own |
| Linux | `systemd-inhibit --what=idle:sleep … cat`; `cat` ends when the app does | Desktops suspend through systemd, which refuses while there is a lock on `sleep`. A lock on `idle` alone only stops systemd's own timer. The lock also makes a suspend that the user asks for by hand need confirmation, unlike on macOS |
| Windows | A power request (`PowerCreateRequest`) | `SetThreadExecutionState` belongs to a thread, and Dart may change threads |

Where the program is missing, nothing happens. Notifications, their clicks and the lock were checked by hand on Linux (2026-12-24, with a test server in place of the desktop's and of
systemd's), not yet on macOS and Windows.
**Launch at login.** The system's list is the only truth, so the app stores nothing: `LoginSwitch` reads the list when the Launch card opens, when the window comes back to the front and after each change.
A debug build cannot be on the list. After a moved app, the entry follows it.

| System | How | Check by hand |
|---|---|---|
| Linux | `desktop/xdg_login_item.dart` writes `~/.config/autostart/com.RabinApps.kinhin_app.desktop`. Not nativeapi: that misses an entry which the desktop's settings turned off, and gives no reason for a failure | Done 2026-12-24 with a release build: on, off, a refusal, a moved app, a path with spaces |
| macOS | `macos/Runner/LoginItemChannel.swift` calls `SMAppService`. Not nativeapi: it answers "no" both for a refusal and for a missing approval | Not yet |
| Windows | nativeapi writes the Run key of the registry | Not yet |

**Shortcuts and Siri.** The App Intents are in `macos/Runner/Intents/`, in the Runner target, because Xcode extracts what the system knows of them from there. They only ask Dart, over the
channel `kinhin/intents`. `state/fleet_intents.dart` decides and acts through the app's own controllers, so the window, the menus and the tray follow. `ui/words/intents_text.dart` has the sentences,
and `ui/system/intents_host.dart` connects the two.

- **Start.** The system may start the app for an intent. `IntentChannel` waits up to 20 seconds until Dart says `ready`, and then the intent fails with a sentence. Whether a window opens is up to the
  launch mode, as in the Swift app; an intent opens none.
- **No old answers.** Each intent asks the daemon first, so it does not matter whether a poll has happened. It asks about setup too, and says so when setup is not finished.
- **One action at a time.** `LiveController.act` ignores a second action, so an intent looks before it acts: during a start or stop it fails with "Try again in a moment", and any other action it
  waits for.
- **A second copy** of the app ends before Dart says `ready`, so only the first copy ever acts. If the system starts a second one for an intent, which takes two copies with one bundle id in different
  folders, the shortcut fails and the first copy's window opens.
- **Old daemons:** the Swift one has no `config_edit` and no `doctor`. Auto-resume and diagnostics then say that they need a newer one. When the daemon left parts out of its
  checks, the answer says so instead of "Everything looks good."
- **Words.** Titles, descriptions and parameters are in `Intents/Localizable.xcstrings`, a part of the Swift app's catalog. The phrases are in English only, as there. They contain the app's name,
  which must be `kinhin` for them to be the same.
- **Names.** Saved shortcuts depend on them; see [11](11-packaging-release.md#interfaces-and-contracts). `test/desktop/mac_intents_test.dart` compares every declaration and translation with the Swift
  app's.

Not run on a Mac yet. `app-check.sh --build` checks there that the metadata and the languages are in the app. By hand: run each action from Shortcuts with the app closed, hidden and open; pick a VM;
say a phrase to Siri; and open a shortcut that was made with the Swift app.

**Updates.** On macOS Sparkle does the work, as in the Swift app: a check a day, its own prompt, the signature, the installation and the relaunch. `macos/Runner/UpdaterChannel.swift` holds it and speaks
over the channel `kinhin/updates`; `ui/system/native_updates.dart` keeps where things stand for the Updates card, the badge in the navigation and the tray.

- A build without `KINHIN_SPARKLE_PUBLIC_KEY` never starts Sparkle, and the card then says that this copy does not update itself. `KINHIN_UPDATE_FEED` replaces the feed, to try an update.
- Linux and Windows have no Sparkle; see [below](#updates-on-linux-and-windows).
- Sparkle ends the app through `NSApp.terminate`, like "Quit", so `WindowHost` stores the window's place. It waits for the old process to end before it installs and relaunches, so `app.lock`
  is free by then.
- Nothing of the macOS side was built or run yet: the project file was only checked for consistency, on Linux. Try on a Mac: that it builds with the pinned Sparkle; a check with nothing newer, offline, and one that
  finds a release in a local feed; the installation and the relaunch in each launch mode; and that Sparkle's windows come to the front in "Menu bar only".

**Icons** come from `assets/brand/`; `app/tool/make_icons.sh` makes the files for each system.

### Updates on Linux and Windows
The CLI beside the app does the work ([what it prints](11-packaging-release.md#linux-and-windows)). The app never runs a `kinhin` that it finds on the `PATH`. Without a CLI, or when the CLI does not know how it was installed,
the card shows the version only.

| Part | Does |
|---|---|
| `client/update_client.dart` | Runs `kinhin update` and reads its answers. The types are in `schema/app_update.dart` |
| `state/update_controller.dart` | The states that Sparkle and the CLI share |
| `state/command_updates.dart` | When to check, the installation and its cancellation |
| `ui/system/restart_app.dart`, `desktop/app_restart.dart` | "Restart kinhin": starts the new copy with `--after <process id>` and quits |

- **Checks** run once a day, and by hand. "Check for updates automatically" is on at first, as on a Mac. A notification names each version once. The CLI has no choice of a channel, so the app has none.
- **Installing.** The user agrees first, and reads how many task runs the daemon waits for. The download can be cancelled; the installation cannot. After a failure the card gives the reason and the old version stays.
  For a deb or rpm the card shows the command with Copy and a link to the release, and installs nothing.
- **Restart.** The app restarts only when the user asks, and asks back when it does work of its own. The new copy waits up to 10 seconds for `app.lock`. After that it asks over `app.sock` who holds
  it. If another copy answers, the user opened one meanwhile, and the new one ends itself. Otherwise the old one hangs, and the new one ends the process named in `--after`.

Tried on Linux (2026-12-24) with a stand-in for the CLI: from the check to the restart, also with an old copy that hangs. The real CLI was only asked without a key, which it refuses. Not tried: a real release, a deb or
rpm, and all of Windows. Try there: the MSI and its question for permission, cancelling a download, and a restart from the installed folder.

### The daemon on this machine
What a daemon cannot do for itself, the CLI in the app's bundle does: install, restart, remove and reset it, and check the machine while it is down.

| Part | Does |
|---|---|
| `desktop/bundled_cli.dart`, `process_cli.dart` | Runs the CLI without a shell and without input, with a time limit, and stops it on request: SIGTERM, then SIGKILL after 15 s. On Windows, which has no such request, `taskkill` ends it with everything it started, and it puts nothing back. `FakeCli` runs nothing |
| `desktop/daemon_service.dart` | Reads the LaunchAgent, the systemd unit or, on Windows, `daemon-service.json`, and asks the system whether it runs. It changes nothing |
| `client/local_daemon.dart` | Puts these together for the real daemon only. A demo or a test has no `LocalDaemon`, so it never runs the CLI |
| `client/local_settings_client.dart`, `local_jobs_client.dart` | The Settings page and every reset. The rest goes to the daemon |
| `client/cli_doctor.dart` | The health check, when the daemon does not answer or is too old for it |
| `client/command_line_link.dart` | The command `kinhin`. Only a link into another copy of the app is ever replaced |
| `state/daemon_controller.dart` | The launch, "Start daemon", and why there is no daemon |

**Launch.** Attach. If the system runs a daemon that does not answer, wait for a minute. Otherwise run `daemon install` (90 s) and wait for a minute; when nothing answers, show the last error of the daemon's log.
A daemon that runs this app's CLI in another version is restarted, because the app was updated. One from another copy only gets a banner with "Use this app's copy".

- **No daemon is replaced by a development build.** A debug build looks for no daemon to install or restart at launch. It has a CLI only when `KINHIN_APP_CLI` names one; a release build ignores that variable. The CLIs refuse to
  install a debug build of themselves too.
- **Setup needs the daemon first.** The wizard asks the daemon, so the app installs it also without a config. The Rust daemon then starts in setup mode, without a fleet. The Swift daemon ends without a config, and the app shows its last
  error. The Swift app installs nothing until setup is complete, because its wizard needs no daemon.
- **What the user did stays.** A daemon that was removed comes back with the next launch, as in the Swift app, or with "Start daemon". A reinstall waits up to two minutes for tasks and for instances that are being made, and gives up when a task
  still runs. A pause or a stop is made again afterwards, because a new daemon starts its fleet.
- **The version** comes from `ping`, and is compared with `kinhin --version` of the bundled CLI, which is the daemon's program. A build without a CLI compares `KINHIN_VERSION`.

**The CLIs in Swift and Rust** use the same service names, files and exit codes. The app works with both. These differences matter to it:

| | Swift | Rust, today |
|---|---|---|
| Program and `--version` | `kinhin 0.9.2` | `kinhin 0.0.0`: `app-package.sh` sets the version |
| `reset` | Yes | Yes, but it refuses the scope `sandbox`. On a Mac the app asks for that plan first, and offers the scope only when it gets one |
| `doctor --json` | A document of its own | The `DoctorReply` of the RPC |
| `heal` without a daemon | The last journal, and exit 1 | An error, so the app has no use for it |
| Without a config | The daemon ends | Setup mode |
| systemd unit | No `KillMode` | `KillMode=process`, so instances outlive a restart |
| Windows | No build | A task of the Task Scheduler, from logon |

When `daemon install` fails, Swift leaves the service's file behind, so the daemon then counts as installed; Rust puts back what was there. Both name `launchctl` in errors on Linux. `daemon install` replaces a daemon that runs without draining it: the app does that by RPC, and
it would be better in the CLI.

Tried on Linux with the release build of the Rust CLI (2026-12-24): the refusal without a systemd session; attaching to a daemon in setup mode; and install, restart and uninstall with a stand-in for `systemctl`. Nothing was tried with a real systemd
session, on macOS or on Windows, or with the Swift CLI.

## 7. Tests

`scripts/app-check.sh` runs all of it, and `.github/workflows/app.yml` runs that on Linux, macOS and Windows and builds the app on each.

| Kind | What it proves |
|---|---|
| Unit | Socket calls against a real Unix socket, with each way they can fail; polling with a fake clock; old answers dropped; status to page data |
| Widget | The whole app on the fake: every action, its failure, the confirmation, the daemon going away and coming back |
| Layout | `testLayout`: every page on both sides of every breakpoint, at 350 × 500 and at 2560, in English, German and Arabic, light and dark, and with text at 200%. An overflow fails |
| Contrast | Each text color on each surface is at least 4.5 to 1 |
| Contract | `test/client/rust_daemon_test.dart` and `test/ui/recorded_daemon_test.dart`: the clients and the whole app on answers that the Rust daemon really gave |
| Coverage | 100% of the lines in `app/lib`. A file that no test loads counts as uncovered; only slang's generated files and the code that only calls the system are left out (`app/coverage-exclusions.json`). A file for macOS and Linux only is left out on Windows and nowhere else |

**Test against a real daemon.** The recordings are in `app/test/fixtures/rust_daemon/`. Make them again when the daemon's answers change, one for each config in the list of
`test/support/recorded_daemon.dart`:

1. `cargo build -p kinhin-cli`, and write a `config.yaml` into an empty folder of your own, with `autostart: false`.
2. Start `KINHIN_SUPPORT_DIR=<folder> KINHIN_TOKEN_STORE=env KINHIN_TOKEN_GITEA=x KINHIN_INSTANCE_PREFIX=try- target/debug/kinhin daemon`. The prefix keeps it away from the
   containers of a real fleet.
3. In `app/`, run `dart run tool/record_daemon.dart <folder>/daemon.sock test/fixtures/rust_daemon/<name>.json`. It only asks, and replaces the machine's name and folders.
   For `not_in_use`, start with the config of `ready`, then add `warm_pool: 1` and wait 7 seconds. `live` needs a forge with jobs and `eta: {enabled: true, min_samples: 1}`; record it while the third
   job runs, and replace the forge's address with `--replace=<address>=https://git.example.com`.
   With `--edits` it changes the `config.yaml` of that daemon and records the answers (`edits.json`); with `--healing` it approves the first fix that waits (`healing.json`);
   with `--tokens`, on a daemon with an empty folder and without `KINHIN_TOKEN_STORE`, it stores and removes an invented token (`tokens.json`).
   With `--task-save`, on a daemon with `quietFleet` and `maskedTask` of `test/support/task_examples.dart` and without `KINHIN_TOKEN_STORE`, it adds and changes tasks (`task_save.json`).
   With `--task-check`, on a daemon with only `quietFleet`, it reads folders that it makes itself and runs harmless commands on the machine itself (`task_check.json`).
   With `--tasks`, on a daemon with the tasks of `test/support/task_examples.dart` and with `telemetry:` on, it runs them (`tasks.json`); that one needs Docker with `debian:12-slim`. Set `DOCKER_HOST=unix:///nowhere.sock` for all but `live` and `tasks`:
   the recordings are of a machine whose Docker is stopped. Run the daemon and the tool as the same ordinary user, because the task sandbox refuses root; for the tool that takes `dart compile exe`.
   `no_config` and `no_token` have no `KINHIN_TOKEN_GITEA`. `strict` has `isolation: strict`, a server at a private address and a task with `runtime: sandboxed`; `strict_accounts` has
   `isolation: strict`, a Gitea at a private address and a Bitbucket account (with `KINHIN_TOKEN_BITBUCKET=x`); `host_route` has a route with
   `runtime: host` and `consent: true`, and no `isolation:`. `signals` (with `--signals`) needs `autostart: true`, a forge that is down and a full Docker; the test "a task in a container waits" of `tool/real_daemon_test.dart` has a stand-in for that Docker. `sandbox_ready` is `ready` with a task that has `runtime: sandboxed`, on a machine with bubblewrap, socat and srt. The sandbox hides `/tmp`, so these
   programs must not be there.

`KINHIN_RS=<path of the Rust kinhin> flutter test tool/real_daemon_test.dart` makes every change of `config.yaml` that the app can make, through the app's own controllers, on a daemon
with a folder of its own, and looks at the file afterwards. It also runs tasks (in Docker only when that has `debian:12-slim`), and checks each reason for having no fleet, the sandbox, host routes for each kind of forge, the estimates, the telemetry, and, on Linux, `doctor` and `reset`
of the CLI without a daemon. It is not part of `flutter test`. Run it after a change of the edits here or of `kinhin-config/src/edit`.

`KINHIN_RS=<path of the Rust kinhin> app/tool/live_setup.sh` does the setup for real: a throwaway Gitea, this machine's Docker, and the app's own wizard on a daemon with an empty folder, up to a job that
ran. On the way a forge does not answer, a token is wrong, Docker stops, the user leaves halfway and changes the file by hand, and in the end resets the settings and starts over. It takes about two minutes. Run it after a
change of the wizard, or of what the daemon does for it.

## 8. Adding a page

1. Check that its frames in `design/kinhin-flutter.fig` are current.
2. Add the daemon calls it needs to the client of its area (`client/tasks_client.dart`) and to the fake, with a situation for each state the design shows. Types of missing methods
   go in `schema/`. If the daemon has the methods, write the area's real client and return it from `RpcKinhinClient`.
3. Port the Swift `*Model` and its tests: derived data and forms to `models/`, anything that follows the daemon to a `LiveController` in `state/`, created in `app.dart`.
4. Add the strings in the area's own file, run the import, and run slang.
5. Build the page in `pages/<area>/` from `PageLayout`, `AppCard`, `AppRow`, the fields and the choices. Sheets use `showSheet` with `AppSheet`; one that several pages open goes in
   `sheets/`. What they bring: Return presses the primary button (`DefaultButton`), texts can be selected (`Selectable`; a row that opens something keeps its clicks).
   Give a button whose label is only a verb a `semanticLabel` with its target; `test/ui/labels_test.dart` fails when two buttons of a page sound the same.
6. Test each action and its failure through the whole app, and add the page and each of its sheets to a `testLayout`.

## 9. Not there yet

All eight sections, the setup wizard and their sheets exist. What the daemon has no method for runs against the fake only.

- **The daemon's side:** the Rust daemon has every method that the app calls ([the list](flutter-design.md#what-the-rpc-lacks)). With a daemon that lacks one, a page says that it needs a newer daemon and keeps
  what works without it.
- **Settings:** the pages, Capacity, the YAML editor and the Shortcut change `config.yaml` with `config_edit`. The app's `ConfigEdit` has the daemon's four actions, and the fake
  refuses what the daemon refuses. `client/fake/config_keys.dart` is a copy of the keys in `kinhin-config/src/edit/keys.rs`; a test compares the two.
  - A setting that is not in the file is not in the answer, and the page shows its default. Tart is off by default on a machine that cannot run it.
  - The app never sends a mask in an edit. A whole text goes back with its masks, and the daemon puts the values in again. It cannot do that for a file that is not YAML; there the
    whole text has to be typed, or the file edited itself.
  - A change that is saved but not in use (`reloadProblem`) shows a banner on Fleet, Accounts, Runtimes, Isolation and Settings and a line in the tray, until a later change is in use or
    the daemon starts again. The alert `config` in `status` decides whether there is one, so the app knows it after its own restart too, and shows it once. When the app knows the reason
    itself it uses its own sentence, else the daemon's. Settings that this engine lacks (`unsupported` in `config_validate`) are named in that reason, so no page asks for the list.
  - A daemon without the settings in `config_get` keeps the pages read-only, and "Edit YAML…" opens the file in the user's own editor. For a file that does not load, the
    capabilities in `ping` decide.
- **Isolation:** the page needs two answers. The settings (levels, accounts, runners per VM, host routes) come from `config.yaml` and work with the Rust daemon. The sandbox comes from
  `isolation_status`. `RpcIsolationClient` asks `ping` first; a daemon that does not name the method gets "Not checked".
  - `SandboxStatus` is a view of the generated `IsolationStatusReply`. All its parts can be null, which shows as "Not checked" and never as ready. When the schema makes `engine`, `profiles` or `ownUserAllowed`
    optional, only that view has to change.
  - The switch for tasks as the own user needs `allow_own_user_sandbox` in `ping`. The call may take six minutes, the page goes on meanwhile, an error that starts with `cancelled: ` is not shown, and the state is
    read again in any case. The code for each refused account (`accountRefusals`) decides whether the page offers `shared`; for a code that the app does not know it does not.
  - Only `sudo` in a terminal removes the sandbox users, so `ui/components/sandbox_removal.dart` shows the command.
  - `forge_probe` says in `strictRefusal` why `strict` would refuse the account. `AccountForm` keeps it for the server that was asked about, and `RefusedAccounts` shows it.
  - `IsolationOverview` finds the accounts that strict cannot serve from the file; `accountsRefusedByFleet` reads them from the alert `isolation`. `private_server_test.dart` runs the daemon's own table of addresses.
  - `safety_words_test.dart` compares warnings and consents with the Swift app's texts. A new one belongs in its list.
- **Tasks:** the list, an open task with its log, run, cancel and the switch use the real daemon, and so do the tray and the notifications. `schema/tasks.dart` only adds to the generated types.
  - `TasksController.canSave`, `canAnalyze` and `canCheck` come from the capabilities in `ping`, and no method is tried to find out. Without `task_save` the page leads to the YAML editor.
    The Rust daemon has all three. With an older one, a check and a source are off in the form and say why. There is no method to delete a task.
  - The form asks `task_preview` when the user rests, and drops an answer that a newer question overtook. While the name or the command is missing it asks with something in their place, to have the next runs.
  - What the daemon hid (`masked`) is shown hidden and sent back as it was shown. The daemon then keeps the real value, and refuses a mask anywhere else. `masked` is always false in what the app sends.
  - The values of secrets go only into `secretValues`. The form forgets them when they are saved or when it closes. After a refusal they stay for the next try, and after a check too, because the daemon does
    not store what a check was given.
  - `task_save` gets the `revision` that the task was read with. On a `conflict` the form reads the task again. When only something else in the file changed, it saves with the new revision. When the task
    itself changed, the form says so and saves only the second time, and what it does not show then comes from the file. For a daemon without revisions it compares the task before it saves.
  - `task_analyze` fills in the form (`TaskDraft.apply`). A typed name stays. When it replaces something else that the user had set, the form names it and offers it back (`overwritten`, `restore`). A given
    consent is taken back, because it was for another command.
  - `TaskChecker` starts a check, asks for its report every second, and stops it with `task_cancel`, also when the daemon had not said its id yet. While the daemon does not answer, the check counts as going
    on (`silence`). Closing the form asks first and then stops the check. A check on the page of a saved task goes on when the page closes, because it is in the run history.
  - A config that does not load makes `task_list` fail. The page then shows the reason and no list, never an empty one.
  - Where a task runs is the daemon's `place`. For `unavailable` there is no button to run it, and `placeProblem` says why.
  - `TaskAlerts` tells once of a run that failed, took too long or was missed, when the task is on and has `notify`. Runs from before the app started are not told.
  - The daemon counts the attempts of a run when it ends, so a run that goes on shows no retries.
- **Setup:** the wizard runs against the real daemon.
  - `host_info` says why there is no fleet. Only `config_missing` and `no_accounts` open the wizard. For the other reasons Fleet shows the reason with a button: Accounts for a missing token,
    "Edit YAML…" for a file that does not load or asks for what the engine lacks. A reason that the app does not know, or none, is only shown.
  - `SetupController` decides once, with the first answer of a daemon. After that the setup lasts until the user presses "Start fleet", since the daemon calls it complete as soon as there is a token and
    something to serve. An unfinished one is remembered in the app's preferences (`settingUp`), so it goes on after a restart. One that was finished in a terminal ends at the next start of the app,
    when the fleet runs.
  - The daemon starts its fleet as soon as the file and the tokens are complete. So every edit of the wizard goes through `state/setup_edits.dart`, which writes `autostart: false` until "Start fleet" writes the
    user's choice. The first edit makes the file (`config_edit` with the revision `none`). Only the wizard makes one.
  - The wizard shows the settings of a file that is refused, such as one without `docker:` on Linux, because each step mends a part of it.
  - A daemon without `setup_status` cannot serve the wizard. There the app shows its pages, as before.
- **Tokens:** a token goes to `forge_probe` and `credential_set` only, and the field is emptied once it is stored. A `problem` in the answer means that it is stored and not in use yet; the app never asks for the
  fleet's `replace_account_token` after it. Azure DevOps and Bitbucket cannot check a token without its scope, so the form asks for that first. An address with `http://` outside this machine needs
  `allow_insecure_http: true` in the file, which only the user writes.
- **Installs and image builds** wait for `job_*`. Until then the wizard and Runtimes give the command to run in a terminal, or the guide of the tool, and see by themselves when it is done. The setup can be finished
  without the image; a job then waits for it.
- **What the daemon says about itself:** `startRetryAt`, `configChanged`, `waitingFor` and the code of `forge_probe` were tried with the Rust daemon on Linux. An older daemon leaves them out, and the app then says what it said before.
  A changed `config.yaml` is used only when the user presses "Use the new settings" (`reload_config`). The app asks with `withoutCommands: true` and shows the commands itself, in a box with Copy.
- **Tart:** the app says that this version makes no Tart images, and offers none. It was tried with a fake only.
- **Health:** while no daemon answers, Diagnostics → Health has the CLI in the app check the machine (`doctor --json`, `client/cli_doctor.dart`). That works with the Rust CLI. The Swift one prints another
  document, so there the page says that the daemon does not run. The Rust daemon does not check everything. The page names those parts (`notChecked`), and `DoctorReport` holds the type of the one that `DoctorReply` has no section for: the Docker Hub cache, which the Rust engine does not have. Everything else comes from the generated types. A video build is tried up to its start only: the video image could not be pulled where this was tried.
- **Tested against a daemon:** on Linux, the Rust one of 2026-12-24 (`ping`, `status`, `logs`, `pause`, `resume`, `host_info`, `config_get`, `config_edit`, `config_validate`, `doctor`, `healing_*`, `eta_*`, `pipeline_detail`, `setup_status`, `runtimes_status`, `credential_*`, `forge_probe`, `isolation_status`, `telemetry_status`, `task_*` on the machine itself and in Docker, `task_save` and `task_preview` with what they refuse, `task_analyze`, `task_check` on the machine itself, every level of isolation, a host route with consent, and what it refuses), also with
  jobs from a real Gitea in Docker, the whole setup from an empty folder to a job that ran (`app/tool/live_setup.sh`), and its CLI with `doctor` and `reset`. Not the Swift daemon. What the edits of Apple container and its pools write was not seen: the daemon refuses them on Linux.
- **Only with fakes in the daemon's form** (`test/ui/apple_container_test.dart` and the tests of Isolation, Settings and Diagnostics): Apple container beside Docker in `runtimes_status`, `setup_status`, `capacityByRuntime` and
  the `container-` rows of `doctor`, the sandbox users, and the administrator's consent. They need a Mac.
- **Words of the machine:** a text that names the Mac, a VM, Terminal or the menu bar has a second key that ends in `Machine`, for Linux and Windows. `ui/components/on_mac.dart` chooses by the daemon's system, and
  `test/ui/words_off_mac_test.dart` looks for Mac words on every page.
- **Queue ETA:** the estimates are real once enough jobs ended. The daemon records every job, also with `isolation: shared`.
  `eta_clear` and `eta_rebuild` have no button, as in PR 284.
- **After a reset of the config** the Rust daemon ends its fleet and waits: `host_info` says `setupComplete: false` at once, so the wizard can come without a restart.
- **Settings:** no update of a real release was tried on any system. Launch at login was not tried on macOS and Windows. No package has the CLI in it yet ([11](11-packaging-release.md#the-cli-in-the-bundle)), so there "Start daemon" is not shown.
- **The app's log and the alert after a failure, the Swift app's preferences, and the keys in `Info.plist`:** not tried on a Mac. The step that installs the daemon must also bring the old
  auto-start into `config.yaml` ([user migration](user-migration.md)).
- **In the window:** the shortcuts, the selection of text and the labels were tested in widget tests only, not with a real screen reader (VoiceOver, Orca, Narrator).
- **Tray:** not tried on macOS and Windows. Its shortcuts show on macOS only, because they work nowhere else.
- **Notifications and staying awake:** not tried on macOS and Windows. On Linux a notification names the app `kinhin_app` until [11](11-packaging-release.md) decides its name.
- **Shortcuts and Siri:** not tried on a Mac. Auto-resume and diagnostics work with the Rust daemon.
- **"Menu bar only" at login on Linux:** if the app starts before the desktop's panel, it finds no tray and opens its window.
- **Title bar:** the system's.
- **Task gallery:** its templates (`models/task_template.dart`) are a copy of `TaskTemplates.swift`, checked by hand on 2026-12-24. A change there needs
  the same change here until the Swift app is gone.
- **Translations:** no native speaker has read them (section 4). The times and sizes of the benchmarks (`diagnostics_text.dart`) have English units in every language, so in Arabic a number and its unit swap places
  ("s 6.2").
- **Screenshot tests** against `design/exports/flutter/` (step 3 of [10](10-flutter-app.md)). So far the pages were compared by eye.
- **Version banner:** a release build must pass `--dart-define=KINHIN_VERSION=…`, or the app cannot tell that the daemon is outdated.
