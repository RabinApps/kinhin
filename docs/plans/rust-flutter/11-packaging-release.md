# 11 Packaging and release

> **Phase:** P6 · **Status:** Started: packages, not signed and not released · **Blocked by:** 08, 10 · **Blocks:** 12, 13, 14 · **Gate:** feeds G5
> **Primary sources:** `scripts/release.sh`, `release-artifacts.sh`, `build-app.sh`, `make-dmg.sh`, `notarize.sh`, `appcast.sh`, `install.sh`, `packaging/`, `npm/`, `Core/SelfUpdate*.swift`, `UpdateKey.swift`
> **Destination:** release scripts and CI; per-OS installers

## Goal
Produce signed, updatable artifacts for macOS, Linux and Windows from the Rust and Flutter builds without breaking existing installs.

**Non-goals:** changing the release cadence or channels.

## Keep / replace
| Item | Fate |
|---|---|
| Signing, notarization, DMG, appcast scripts | Kept; inputs change to the new bundle |
| `UpdateKey` and update signature verification | Kept: same key, same format, so old clients accept new updates |
| Homebrew formula and cask, `packaging/verify-signature.sh` | Kept; point to new artifacts |
| `npm/` wrapper packages | Kept; add `win32-x64` and `win32-arm64` |
| `build-app.sh`, `build-linux.sh` | Replaced by cargo and flutter builds |
| New | MSI (and winget), deb, rpm, AppImage or tarball |

## Interfaces and contracts
Update feed and signature format unchanged. Binary names `kinhin`, `kinhin-app`; install paths unchanged on macOS.

**Saved shortcuts.** A shortcut that a user made with the Swift app names its action by the app's bundle id, its signing team and the name of the Swift type, and its values by the names of the parameters.
Apple documents only the type's part (`persistentIdentifier`); the rest is what people found in exported shortcuts. So the bundle that replaces the Swift app must keep:
- the bundle id `com.RabinApps.kinhin` (the Flutter app has `com.RabinApps.kinhinApp` until then) and the same Developer ID team;
- the types and parameters in `app/macos/Runner/Intents/`, and the Swift module name `kinhin_app`: set `PRODUCT_MODULE_NAME` when `PRODUCT_NAME` changes;
- the app's name `kinhin`, which is part of every Siri phrase.

## The packages, as they are built now
`scripts/app-package.sh` builds the app and the CLI and packs them for the system it runs on, and the workflow **App packages** does that on all three and tries the result
([how](../../../CONTRIBUTING.md#packages-of-the-flutter-app)). Nothing is published or signed with a real key, and the Swift build and release are as they were.

| | Linux | macOS | Windows |
|---|---|---|---|
| Files, for version `V` | `kinhin-app-V-linux-x86_64.tar.gz`, `kinhin_V_amd64.deb`, `kinhin-V.x86_64.rpm` | `kinhin-app-V-macos-arm64.dmg` | `kinhin-app-V-windows-x64.msi` |
| App and CLI | `/usr/lib/kinhin`, and the link `/usr/bin/kinhin` | `kinhin_app.app` | `C:\Program Files\kinhin`, on the `PATH` of the system |
| Tried | Install, broken file, upgrade, removal and purge in containers of Ubuntu 22.04 and 24.04, Debian 12 and 13 and Fedora 43, with packages built on Ubuntu 22.04 | Signatures, the CLI, and the app from the image, on GitHub's macOS runner. Nobody has opened it by hand | Install, broken file, failed upgrade, upgrade while the app and the daemon run, refused downgrade and removal, on GitHub's Windows runner |

**One version.** `Version.swift`, which `stamp-version.sh` stamps, is the source for all. The script writes it into `[workspace.package]` of `Cargo.toml` while the CLI is built and puts the file back, so no crate has to change for it. It gives it to
Flutter as `KINHIN_VERSION`, and refuses to pack a CLI or an app of another version. Each package manager gets the form that it compares correctly (`scripts/app-package/version.sh`): `0.9.3-beta-2` is `0.9.3~beta2` on Linux, `0.9.3.2` on macOS and `0.9.3002` in the MSI.

**Decisions**
- **No AppImage.** It is only mounted while the app runs, so its CLI cannot be a service (see the table below). The tar archive serves the same people.
- **An upgrade never ends a daemon or the app.** On Linux both keep the files that they opened. The MSI closes only programs that asked Windows to start them again (`MSIRMSHUTDOWN` 2), and Windows sets the files in use aside until it restarts. The app restarts an old daemon at its next launch.
- **Removing a package keeps the user's files** and does not touch the daemon's service: a package manager runs as root and does not know which users have one. The deb and rpm print the two commands that remove it. Remove the daemon first, with `kinhin daemon uninstall` or in the app.
- **Linux libraries.** What the programs are linked to is found by `dpkg-shlibdeps` and `rpmbuild`. The engine also opens libEGL, libGL and libGLESv2 by name, and ends without them, so the packages name these. The tray and the notifications speak D-Bus themselves and need no library.
- **The oldest system** is the one that builds the package: a program needs at least the C library it was built with. The workflow builds on Ubuntu 22.04, for Debian 12 and newer.
- **MSI, with WiX 3.14**, which GitHub's Windows runners have. Windows Installer itself adds and removes the `PATH` entry, takes back a failed upgrade, and is what winget and administrators expect; Inno Setup, which is there too, needs a script for the first two. WiX 3 is under the MS-RL, which binds
  WiX's own files only, and none is in our MSI. The maintenance fee starts with WiX 6. Community support for WiX 3 has ended: if the runners drop it, version 3.14.1 is on nuget.org.
- **For the whole machine**, not per user: users cannot change the files there, the path is the same for a later service, and Windows asks for permission, as the table of updates below says. No task for the daemon is set up: each user does that with `kinhin daemon install`.
- **The C++ runtime** lies beside the programs on Windows, so no second installer runs.
- **The macOS app stays `com.RabinApps.kinhinApp` and `kinhin_app.app`**, beside the Swift app. `KINHIN_APP_REPLACES_SWIFT=1` gives it the id and the name of the Swift app and keeps the module name. Both are the names of the file: Finder and System Settings show "Kinhin" from `InfoPlist.xcstrings`. A build with a Developer ID and without `KINHIN_SPARKLE_PUBLIC_KEY` fails.
- **`make-dmg.sh` is not reused**, because it builds the Swift app. `notarize.sh` and `bundle-version.sh` are.

### What the MSI still needs
`kinhin daemon install` works on Windows only when the MSI brings its launcher:

- Build it: `cargo build --release -p kinhin-cli --bin kinhin-background`, with the same settings as `kinhin`.
- Ship `kinhin-background.exe` in the same folder as `kinhin.exe`: copy it in `scripts/app-package/windows.sh`, and add it to the program files of our own in `scripts/app-package/wix-files.mjs`. Sign it like `kinhin.exe`.
- Say in the text about removal that each user runs `kinhin daemon uninstall` first. The MSI cannot see the tasks of other users, and a task without its program fails at every logon.
- The other systems do not need the launcher, and their packages leave it out.

**Missing**
- Certificates for Windows, signed repositories for apt and dnf, arm64 packages for Linux and Windows, and winget.
- `release.yml`, `checksums.txt`, npm and Homebrew know nothing of these files yet. `kinhin update` finds a deb, rpm, tar archive or MSI only when the signed `checksums.txt` lists it.
- The CLI needs `KINHIN_SPARKLE_PUBLIC_KEY` in the environment while it is built, or it refuses every update.

## The CLI in the bundle
The app installs, restarts and removes the daemon with the CLI in its bundle ([how](flutter-architecture.md#the-daemon-on-this-machine)). It looks in one place only, never on the `PATH`, and shows no button where nothing is.

| System | The CLI | The app | The command `kinhin` |
|---|---|---|---|
| macOS | `kinhin.app/Contents/Resources/bin/kinhin`, as today | `Contents/MacOS/kinhin` | The app offers a link in `/opt/homebrew/bin`, `/usr/local/bin` or `~/.local/bin` |
| Linux: tarball, deb, rpm | `kinhin`, beside the app's executable | `kinhin_app` | deb and rpm put a link at `/usr/bin/kinhin`. For the tarball the app offers a link |
| Linux: AppImage | None that can be a service: the image is only mounted while the app runs. The app treats it as a build without a CLI | `kinhin_app` | The user installs the CLI |
| Windows | `kinhin.exe`, beside the app's executable | `kinhin_app.exe` | The installer adds the folder to the `PATH` |

- Beside each other the two need different names, also on Windows, which ignores case. An app called `kinhin` would find itself, and then has no CLI.
- The CLI must be a **release build**, or it refuses `daemon install`.
- Its version must be the version of the app: `kinhin --version` prints `kinhin X.Y.Z`, `ping` says the same `X.Y.Z`, and `KINHIN_VERSION` is `X.Y.Z`. The Rust workspace says `0.0.0` today. A wrong version hides updates from the app, or makes it restart
  the daemon at every launch.
- An update must keep the path, because the LaunchAgent or unit points at it.
- Beside the CLI is a file `install-method` with one word for `kinhin update`: `deb`, `rpm`, `tar`, `msi` or `app`. No file means that nobody knows.
- **macOS signing:** copy the CLI in after `flutter build macos`, then sign it before the app: Developer ID, `--options runtime --timestamp`, and the identifier that `build-app.sh` gives it. Never `codesign --deep`. A file added after the app was signed breaks its
  signature. The Keychain asks again when the signing identity of the CLI changes.

## Updates

### Swift installs that update to the Flutter app
The appcast and its signature stay as they are. An installed Swift app accepts the new bundle only if all of this holds:

| What | Must be | Today in `app/macos` |
|---|---|---|
| Bundle id | `com.RabinApps.kinhin`: Sparkle installs only an app with the same id, and preferences and Keychain access depend on it | `com.RabinApps.kinhinApp`, to run beside the Swift app |
| Bundle and executable name | `kinhin.app`, `kinhin`. Sparkle keeps the name of the installed bundle, so another name in the DMG would only confuse; scripts and the cask expect this one | `kinhin_app` |
| `CFBundleVersion` | What `scripts/bundle-version.sh` makes: `X.Y.Z-beta-N` → `X.Y.Z.N`, a release → `X.Y.Z.9999`. Pass it as `--build-number`; Flutter keeps all four parts. Sparkle compares it, so a plain `1` would hide releases or offer them again | `0.1.0+1` |
| `SUPublicEDKey` | The same key: Sparkle takes a new key only from an update that keeps the Developer ID | Empty: set `FLUTTER_XCODE_KINHIN_SPARKLE_PUBLIC_KEY`, which Flutter hands to Xcode. A signed release without it must fail, as in `build-app.sh` |
| Signature | The same Developer ID team, hardened runtime, notarized | Ad hoc |
| Minimum macOS | Not above what the installed base has. The Swift app needs 15.0; `generate_appcast` copies the bundle's value into the feed | 15.0 |
| `CFBundleShortVersionString`, `KINHIN_VERSION` | The version of the release, passed as `--build-name` and `--dart-define` | `0.1.0`, none |
| Architecture | arm64 at least | What Flutter builds |

Sign from the inside out, as `build-app.sh` does: `Resources/bin/kinhin`, then in `Sparkle.framework` the XPC services, `Updater.app` and `Autoupdate`, then the framework, the other frameworks and the app.
Xcode embeds Sparkle, but signs its helpers for distribution only in an archive, and `flutter build macos` makes none.

A daemon of the old version runs on after the update. The app restarts it at its next launch, as the Swift app does, because the service runs the CLI in the bundle.

### Linux and Windows
There is no Sparkle, and the app gets no updater of its own: it runs `kinhin update`. The Rust CLI offers the following, and the app uses it ([how](flutter-architecture.md#updates-on-linux-and-windows)). No update of a real release was tried yet.

1. `kinhin update --check --json` prints one object, over several lines, and changes nothing:
   `{"current":"0.9.2","latest":"0.9.3","available":true,"source":"deb","canApply":false,"command":"sudo apt install ./kinhin_0.9.3_amd64.deb"}`.
   `latest` is null when nothing is newer. `command` is what a user types where `canApply` is false, else null. Exit codes stay: 0 up to date, 1 available, 4 failed. A failure prints
   `{"error":"…","code":4}` on stdout, like every other command.
2. `kinhin update --yes --json` installs without a terminal: no question, no `sudo` prompt, no pager. It prints one JSON object a line for its progress (`{"step":"download","fraction":0.4}`), and last
   `{"installed":"0.9.3","restartApp":true}`. It verifies `checksums.txt` and its signature first, and leaves the old version in place when anything fails. The steps are `download`, `verify`, `install` and,
   with `--restart-daemon`, `restart`. Without a newer version it prints `{"installed":null,"restartApp":false}`. Exit codes: 0 done, 1 somebody else must install it, 4 failed, 130 cancelled.
3. The daemon stays the old version until it is restarted. With `--restart-daemon` the new program runs `daemon restart`, which waits for what would be lost. On Windows the daemon ends before `install`, and nothing is installed when it does not ([how](08-cli.md#the-daemon-on-windows)). The last line then also has `daemonRestarted`,
   and `daemonError` when it is false. That also ends with 4, although the new version is installed.
4. **Restart of the app:** the command replaces files but never starts or ends the app. The app asks the user, starts the new executable detached and quits. The new copy can meet `app.lock` still held, and would then
   ask the old one to open its window and end. So the app starts it with `--after <process id>`, with which it waits for the old one to end.

| Installed by | `source` | Who updates | In the app |
|---|---|---|---|
| Tarball or `install.sh` in the user's directory | `managed` | `kinhin update` | Install and restart |
| AppImage | `appimage` | `kinhin update`: replaces the file at `$APPIMAGE` when it is writable | Install and restart |
| deb, rpm | `deb`, `rpm` | The package manager; needs root | Version and command |
| MSI | `msi` | `kinhin update` starts the new, signed MSI. Windows asks for permission. The MSI does not end the app | Install and restart |
| winget | `winget` | `winget upgrade` | Version and command |
| npm | `npm` | npm. Only the CLI comes this way | Not concerned |
| Homebrew on Linux | `formula` | `brew upgrade` | Version and command |
| Homebrew cask (macOS) | `cask` | Sparkle, as today | Sparkle's own window |
| Unknown | `unmanaged` | Nobody | Version only |

**What the Rust command does.** It recognises `deb`, `rpm`, `tar`, `msi` and `app` by the file `install-method`, and Homebrew by the path; a tar archive has `managed` as its `source`. AppImage, winget and npm are not
recognised, and count as unknown. For the app of macOS it says that the app updates itself.

- **Trust.** `checksums.txt` must have a signature of the key that was built in, and the file the SHA-256 of that list. Only https to GitHub and its download hosts is followed. A version that is not newer is never installed.
  Someone who controls the network can hide a new version, but cannot offer another one.
- **Tar archive.** The new folder is unpacked beside the old one, its program has to print its version, and then both change places in one step. The old one stays as `NAME.previous`. It refuses a folder that others can write to,
  one that belongs to somebody else, and one with files of the user's own.
- **MSI.** It is checked, kept open so that nobody can change it, and handed to Windows Installer, which asks for permission and takes back a failed upgrade itself.

**Feed and signature** can stay. Old clients read `checksums.txt` by the file names that they know (`SelfUpdate.version(of:)`) and skip others, so new names for the deb, rpm, AppImage and MSI files do no harm. The
names of today's files must not change, and one `checksums.txt` must hold a single version. The appcast stays for macOS only.

## Work breakdown
1. Build and sign macOS app bundle containing Flutter app, Rust daemon, CLI and helper. Exit: notarized DMG installs. Test: `install-test.sh`.
2. Update path: old Swift install updates to the new bundle through the existing appcast. Exit: upgrade preserves state and Keychain access. Test: upgrade test from the last Swift release.
3. npm and Homebrew packaging of Rust binaries. Exit: `npm i` and `brew install` run the new CLI. Test: `npm/test`.
4. Linux packages (deb, rpm, tarball) with systemd unit. Exit: install, upgrade, remove clean. Test: container-based install tests.
5. Windows installer (MSI) with service registration, signed. Exit: install, upgrade, uninstall clean. Test: Windows CI VM.
6. Release workflow producing all artifacts and the appcast. Exit: dry run produces the set. Test: release dry run in CI.

## Test migration
`scripts/install-test.sh`, `npm/test` extended; packaging smoke tests added per OS.

## Shadow, cutover and rollback
Ship the Rust CLI as an opt-in channel first. Rollback: appcast serves the previous Swift build.

## Risks
| Risk | Mitigation |
|---|---|
| Update key or signature format mismatch strands users | Keep the key and format; verify old clients against new feeds in CI |
| Windows signing cost and SmartScreen reputation | Start EV or Azure signing early; use winget and MSI |

## Definition of done
- [ ] Artifacts for the three OSes built and verified in CI.
- [ ] Upgrade from the last Swift release verified, with a shortcut that was saved before it.
- [ ] Update feed unchanged for old clients.

**Open questions:** winget-only versus store listing on Windows; an apt and dnf repository, or only files to download.
