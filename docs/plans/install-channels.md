# Design: installing kinhin with npx, Homebrew or direct download, with updates on every route

## Context

The one documented way to install kinhin today is `curl … install.sh | bash`, which installs `kinhin.app` and links its
CLI. The DMG and a CLI zip are also on GitHub Releases. Only the app updates itself (Sparkle). There is no brew, no npm,
no CLI update, and no release binary for the Linux preview already on `develop`.

Your decisions:
- `npx kinhin` and `brew install` give the full app plus CLI, with a CLI-only option.
- kinhin updates itself: Sparkle for the app, a new `kinhin update` for the CLI, which hands off to brew or npm when
  they own the install. No unattended background updates.
- Linux ships in this work.

**Base branch: `develop`.** This worktree is 231 commits behind it, so rebase onto `origin/develop` first.
`kinhin` and `kinhin-cli` are free on npm, homebrew core has no `kinhin`, and `RabinApps/homebrew-tap` does not exist.

## 1. Install routes

| Route | Command | Installs | Platforms | Updates by |
|---|---|---|---|---|
| Script (unchanged) | `curl -fsSL …/install.sh \| bash` | app + CLI | macOS arm64 | Sparkle or `kinhin update` |
| Script, CLI only | `… \| bash -s -- --cli-only` | CLI | macOS arm64, Linux | `kinhin update` |
| DMG | download button | app (CLI added from Settings) | macOS arm64 | Sparkle |
| npx | `npx kinhin` / `npx kinhin --cli-only` | same as the script | macOS, Linux (CLI) | same as the script |
| npm global | `npm i -g @kinhin/cli` | CLI, owned by npm | macOS, Linux | `kinhin update` runs npm |
| brew cask | `brew install --cask rabinapps/tap/kinhin` | app + CLI | macOS arm64 | Sparkle or `kinhin update` |
| brew formula | `brew install rabinapps/tap/kinhin-cli` | CLI | macOS, Linux | `kinhin update` runs brew |

Every route uses the same signed files from GitHub Releases. Nothing is rebuilt per channel.

## 2. Design

### 2.1 Release files
- Unchanged names: `kinhin-<v>-arm64.dmg`, `kinhin-cli-<v>-arm64.zip`, `install.sh`, `checksums.txt`, `appcast.xml`.
- New: `kinhin-cli-<v>-linux-{arm64,x86_64}.tar.gz`.
- New: `checksums.txt.sig`, an Ed25519 signature made with the Sparkle key. It becomes mandatory: `release.sh` must
  fail without the key, because a release with no signature breaks `kinhin update` for everyone.
- New: `kinhin-arm64.dmg`, a fixed-name copy for the website's download button.

### 2.2 Layout
- App installs: unchanged.
- Script and npx CLI-only: `~/.local/share/kinhin/versions/<v>/kinhin`, a `current` symlink, and a bin-dir link to
  `current/kinhin`. Keep one previous version.

### 2.3 Who installed this copy
New `KinhinKit/Core/InstallSource.swift`: a pure function of the resolved executable path plus file checks.

| Where the binary is | Source | `kinhin update` |
|---|---|---|
| in `kinhin.app`, and `Caskroom/kinhin` links to **this** app | cask | `brew upgrade --cask --greedy kinhin` |
| in `kinhin.app` otherwise | direct app | runs the new release's `install.sh` |
| `…/Cellar/kinhin-cli/…` | formula | `brew upgrade kinhin-cli` |
| global npm `node_modules` | npm | `npm i -g @kinhin/cli@latest` |
| `…/kinhin/versions/…` | managed CLI | runs the new release's `install.sh --cli-only` |
| source build, pnpm, local `node_modules`, anything else | unmanaged | changes nothing, prints what to run |

The npx cache is temporary, so kinhin refuses to install a daemon from it. Switching Node versions with nvm or fnm moves
an npm install; `doctor` reports a daemon whose binary is gone.

### 2.4 `kinhin update`
`kinhin update [--check] [--force] [--version vX]`, separate from `kinhin image update`.

For direct installs there is one update path, so verification and file swapping live only in `install.sh`:
1. Fetch `checksums.txt` and `.sig` from the latest release and verify with the public key stamped into the binary
   (an unstamped build refuses).
2. Read the version from the signed file names. Refuse a downgrade unless `--version` is given. Order versions as
   `scripts/bundle-version.sh` does (`beta-10` is newer than `beta-9`).
3. Download that release's `install.sh`, check its sha256 against the signed list, and run it.
4. Run the **new** binary's `kinhin daemon restart`.

This works over SSH and needs no channel to the running app. Rollback only reaches releases that have a `.sig`, so none
before this work. `kinhin doctor` gets a row: install source, version, newer version available.

### 2.5 The daemon during updates (the main risk)
- **Stable path.** The LaunchAgent records the fully resolved binary, which for brew or a managed install is a
  versioned folder that later disappears. Map it back to `…/opt/kinhin-cli/bin/kinhin` or `…/current/kinhin` in
  `Daemon.launchAgentBinary`.
- **New `daemon restart` command.** `Daemon.restartIfStale` cannot serve the CLI: the updater still reports the old
  version, and it only accepts the app's bundled binary.
- **New drain mode.** Today's `pause` is not a drain: it can lift itself once the queue empties, stops tracking jobs
  (so busy persistent runners look idle), and lets in-flight boots continue. Drain holds until released, waits for
  boots and registrations to finish, and asks the forge which runners are busy.
- **What a restart does to VMs.** On SIGTERM the daemon exits without stopping the engine, and the next one re-adopts
  its VMs. Whether `tart run` processes survive `launchctl kickstart -k` is untested. Test it first: if they survive,
  draining only needs to cover in-flight boots; if not, it must also wait for running jobs. Never use `stop`, which
  deletes every VM.
- **Keep paused state.** A new daemon always starts the fleet, so persist paused and stopped across restarts.
- **Version mismatch.** brew or npm run by hand cannot restart anything. `status`, `doctor` and the app show "daemon
  runs X, this is Y" with the restart command.

### 2.6 The app
- Keep Sparkle for every app install, brew included (`auto_updates true`).
- Postpone Sparkle's relaunch until drained (`shouldPostponeRelaunchForUpdate` in `UpdateCycleRelay`), with a visible
  "waiting for N jobs" state and "Update now". An in-process engine deletes its VMs on quit, so it must drain first.
- The new app also restarts its daemon at launch, so that path must drain too. Against an older daemon with no drain
  call, it falls back to pause and wait.
- A new app does not restart a CLI-only daemon. Show the mismatch and offer to repoint it.
- The first update from beta-9 gets none of this, because the postpone code is not in it yet. Say so in the release
  notes.
- Use the bundled `Resources/bin/kinhin` to install the daemon. Today the app searches fixed folders, which fails for
  DMG installs and can pick up another copy.
- Add "Install command line tool" in Settings → App for DMG users.

### 2.7 npm (new `npm/`)
- **`kinhin`**: installer only, no dependencies, no postinstall. A short Node script that runs the bundled, stamped
  `install.sh` of the same version and passes its flags through.
- **`@kinhin/cli`**: a launcher with exactly pinned `optionalDependencies` for darwin-arm64, linux-arm64, linux-x64.
- Publish with `--tag latest`. npm sorts `beta-10` below `beta-9`, so never use version ranges.
- Publish from `ubuntu-latest` with trusted publishing (no stored token); it does not work on self-hosted runners.
- Fallback names if the `@kinhin` org is unavailable: `kinhin-cli`, `kinhin-cli-<os>-<arch>` (detection must match).

### 2.8 Homebrew tap (`RabinApps/homebrew-tap`)
- `Casks/kinhin.rb`: DMG and sha256, `auto_updates true`, arm64 and macOS 15, `app` and `binary` stanzas, `zap`. No
  LaunchAgent removal under `uninstall`, which brew also runs on upgrade.
- `Formula/kinhin-cli.rb`: prebuilt archives with `on_macos` and `on_linux`, and a `kinhin version` test.
- Templates in `packaging/homebrew/`; a release job renders and pushes them.
- Existing users switching to the cask need `--adopt` and to remove the old CLI link. Document it, and
  `brew trust rabinapps/tap`.

### 2.9 Linux
- New `scripts/build-linux.sh` in the `swift:6.3` image, with `--static-swift-stdlib` on an older Ubuntu base. A static
  musl build would fail today (six files import `Glibc` only), so leave it for later.
- CI covers arm64 only. Add x86_64 before publishing that binary.
- `install.sh` gets a Linux branch: CLI only, checks the signature with OpenSSL 3 (public key stamped in at release),
  then sha256. `--uninstall` stops the systemd unit.
- Docs keep calling it a preview.

### 2.10 Signing and collisions
- Sign the CLI with an explicit `--identifier kinhin` (today's default) in both scripts. The app has a different
  identifier, so test that a token saved by one is readable by the other without a prompt.
- `install.sh` refuses **before** replacing anything when brew or npm owns `kinhin` (today it checks afterwards). It
  also quits a running app before swapping it. Old pinned copies of the script can still overwrite a cask.
- `doctor` warns when more than one `kinhin` is on PATH.

## 3. Release flow

```
tag v* ──► linux builds ───────────┐
       └─► mac build + notarize ───┴─► release-artifacts.sh (checksums, .sig, appcast)
                                            └─► GitHub Release ─► tap job, npm job, site/appcast (existing)
```

- Tap and npm jobs also run by hand for a tag, to retry or follow a local publish.
- A local publish must build the Linux archives before `checksums.txt`.
- One version-stamping script for macOS and Linux (`sed -i ''` is macOS only).
- Also fix: `release.sh` leaves a stale `dist/appcast.xml` that a local publish could upload.

## 4. Phases (one PR each, in order)

0. **Spike (done):** a stand-in child started the way `tart run` is gets its own process group and survives
   `launchctl kickstart -k`, so drain only covers instances still starting. Not yet tried with a real VM: closing the
   daemon's end of `tart run`'s stderr pipe could still end a VM that writes to it later.
1. **Daemon safety:** drain, `daemon restart`, stable path, persisted pause, mismatch report, CLI identifier.
2. **Update:** `InstallSource`, signed checksums, `install.sh --cli-only`, `kinhin update`.
3. **App:** drain-aware relaunch, bundled CLI, command line tool button. Update `design/kinhin-app.fig` first
   ("Design first" in CONTRIBUTING.md); rebuild the launch video if a recorded screen changes.
4. **Linux:** build script, CI, installer branch, release files.
5. **Homebrew:** tap, templates, job.
6. **npm:** packages, job.
7. **Docs:** install and releasing guides, README, website quick start and download button, the install skill,
   changelog. Advertise a route only after a release ships it.

## Files

- Change: `scripts/{install,release,release-artifacts,build-app}.sh`, `.github/workflows/{release,ci}.yml`,
  `Fleet/FleetReconcile.swift`, `Fleet/RPC/RPC.swift`, `Fleet/Daemon/Daemon{,+Handler,+Restart,+LaunchAgent,+Systemd}.swift`,
  the CLI `CommandCatalog` and `CLICommand`, `UpdateCycleRelay.swift`, `AppDelegate.swift`, `UI/SwiftUI/AppSection/`.
- New: `Core/InstallSource.swift`, `Core/SelfUpdate.swift`, `npm/`, `packaging/homebrew/`, `scripts/build-linux.sh`.

## Needs you (outside the repo)

- Create `RabinApps/homebrew-tap` and a push token for the `release` environment.
- Create the npm `@kinhin` org, claim `kinhin`, set up trusted publishing (first publish is manual).

## Verification

- Unit tests: install-source table, version ordering, bad signature and downgrade refusal, stable paths, drain with the
  `KinhinTestSupport` fakes.
- `scripts/check.sh`; `scripts/tsan.sh` for drain and postpone; `scripts/website-check.sh` for docs.
- `install.sh --cli-only` into temporary folders; Linux in Docker on both architectures.
- `npm pack` then install the tarball; `brew install` and `brew audit` from a local tap.
- On a clean Mac VM, for each route: install, install the daemon, publish a newer test release from a fork, update.
  Check the daemon runs the new version, no Keychain prompt appears, a running job finishes, and a paused fleet stays
  paused.
- Check early: brew ordering of `beta-10`, and that `brew upgrade` leaves the LaunchAgent in place.
