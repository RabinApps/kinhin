# 11 Packaging and release

> **Phase:** P6 · **Status:** Not started · **Blocked by:** 08, 10 · **Blocks:** 12, 13, 14 · **Gate:** feeds G5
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

## The CLI in the bundle
The app installs, restarts and removes the daemon with the CLI in its bundle ([how](flutter-architecture.md#the-daemon-on-this-machine)). It looks in one place only, never on the `PATH`, and shows no button where nothing is.

| System | The CLI | The app | The command `kinhin` |
|---|---|---|---|
| macOS | `kinhin.app/Contents/Resources/bin/kinhin`, as today | `Contents/MacOS/kinhin` | The app offers a link in `/opt/homebrew/bin`, `/usr/local/bin` or `~/.local/bin` |
| Linux: tarball, deb, rpm | `kinhin`, beside the app's executable | `kinhin_app` | deb and rpm put a link at `/usr/bin/kinhin`. For the tarball the app offers a link |
| Linux: AppImage | None that can be a service: the image is only mounted while the app runs. The app treats it as a build without a CLI | `kinhin_app` | The user installs the CLI |
| Windows | `kinhin.exe`, beside the app's executable | `kinhin_app.exe` | The installer adds the folder to the `PATH` |

- Beside each other the two need different names, also on Windows, which ignores case. An app called `kinhin` would find itself, and then has no CLI.
- The CLI must be a **release build**, or it refuses `daemon install`. The Rust binary is called `kinhin-rs` today and must be renamed to `kinhin`.
- Its version must be the version of the app: `kinhin --version` prints `kinhin X.Y.Z`, `ping` says the same `X.Y.Z`, and `KINHIN_VERSION` is `X.Y.Z`. The Rust workspace says `0.0.0` today. A wrong version hides updates from the app, or makes it restart
  the daemon at every launch.
- An update must keep the path, because the LaunchAgent or unit points at it.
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
There is no Sparkle, and the app gets no updater of its own: it runs `kinhin update`. Until the Rust CLI offers the following, the Updates card shows the version and no button.

1. `kinhin update --check --json` prints one object and changes nothing:
   `{"current":"0.9.2","latest":"0.9.3","available":true,"source":"deb","canApply":false,"command":"sudo apt install ./kinhin_0.9.3_amd64.deb"}`.
   `latest` is null when nothing is newer. `command` is what a user types where `canApply` is false, else null. Exit codes stay: 0 up to date, 1 available, 4 failed. A failure prints
   `{"error":"…","code":4}` on stdout, like every other command.
2. `kinhin update --yes --json` installs without a terminal: no question, no `sudo` prompt, no pager. It prints one JSON object a line for its progress (`{"step":"download","fraction":0.4}`), and last
   `{"installed":"0.9.3","restartApp":true}`. It verifies `checksums.txt` and its signature first, and leaves the old version in place when anything fails. Today's command runs `install.sh` attached to a terminal.
3. It refuses while the app runs the engine itself, as today, and restarts a daemon that runs.
4. **Restart of the app:** the command replaces files but never starts or ends the app. The app asks the user, starts the new executable detached and quits. The new copy can meet `app.lock` still held, and would then
   ask the old one to open its window and end. So the app needs a flag such as `--after <process id>`, with which it waits for the old one to end.

| Installed by | `source` | Who updates | In the app |
|---|---|---|---|
| Tarball or `install.sh` in the user's directory | `managed` | `kinhin update` | Install and restart |
| AppImage | `appimage` | `kinhin update`: replaces the file at `$APPIMAGE` when it is writable | Install and restart |
| deb, rpm | `deb`, `rpm` | The package manager; needs root | Version and command |
| MSI | `msi` | `kinhin update` starts the new, signed MSI. Windows asks for permission, and the MSI ends and restarts the app | Install |
| winget | `winget` | `winget upgrade` | Version and command |
| npm | `npm` | npm. Only the CLI comes this way | Not concerned |
| Homebrew on Linux | `formula` | `brew upgrade` | Version and command |
| Homebrew cask (macOS) | `cask` | Sparkle, as today | Sparkle's own window |
| Unknown | `unmanaged` | Nobody | Version only |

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

**Open questions:** AppImage versus tarball for Linux; winget-only versus store listing on Windows.
