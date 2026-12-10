# Installing and updating kinhin

The install script in detail, and update checks.

[← Back to README](../README.md)

## Install script

Latest release:

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
```

Pinned version, or from a local DMG (air-gapped machines):

```bash
curl -fsSL .../install.sh | bash -s -- v0.1.0
bash scripts/install.sh /path/to/kinhin-0.1.0-arm64.dmg
```

The script sha256-verifies the DMG against the release `checksums.txt`, copies **kinhin.app** to
/Applications, and symlinks the `kinhin` CLI into your bin dir — the first writable of
/opt/homebrew/bin, /usr/local/bin, and ~/.local/bin. Release artifacts are
Developer ID signed and notarized, so the app launches with **no Gatekeeper prompts** — the
Open-Anyway dance only applies to old releases or locally built copies (clear it with
`xattr -cr /Applications/kinhin.app`). Remove everything with `bash scripts/install.sh --uninstall`
(config and your Keychain PAT are kept).

## Installing Tart

Tart runs the macOS runner VMs (and optional Linux VMs). The app's setup window installs it for you; from the terminal
the same installer is one command:

```bash
kinhin setup repair tart      # skipped if tart is already on your PATH
```

`kinhin doctor` shows the tart state. When it reports `tart: NOT FOUND` or `tart: INSTALLED BUT KILLED ON LAUNCH`, it
prints the exact repair commands for that state, and the app's setup checklist offers them as one-click fixes. Use
those rather than typing brew commands from memory; this section is the only place the manual commands are documented.

These are the manual equivalents, for machines where `kinhin` is not installed yet or Homebrew must be driven by hand:

```bash
# Install (what `kinhin setup repair tart` runs)
brew tap openai/tools
brew trust openai/tools
brew install openai/tools/tart

# If `kinhin doctor` reports "INSTALLED BUT KILLED ON LAUNCH": the OpenAI-tap bottle is un-notarized
# (openai/homebrew-tools#27) and Gatekeeper kills it. Roll back to a notarized build:
brew uninstall openai/tools/tart openai/tools/softnet
brew tap openai/cli
brew trust openai/cli
brew install openai/cli/tart
```

Re-run `kinhin doctor` afterwards; it offers to move back to the OpenAI tap once a fixed bottle ships. The commands
`doctor` prints are authoritative if they differ from this page.

## Installing a Linux runtime

Linux jobs are optional. Tart Linux VMs need nothing beyond Tart. For containers, use **apple/container** first;
choose Docker only if you already run a Docker provider. The [runtime comparison](runtimes.md#choosing-a-linux-runtime)
explains the trade-offs.

### apple/container (recommended)

```bash
kinhin setup repair container      # installs the container CLI and starts its service
```

These are the manual equivalents:

```bash
brew install container
container system start --enable-kernel-install
```

`--enable-kernel-install` installs the default Linux kernel. Without it, `container system start` stops to ask a
question, and every `container run` then fails with "default kernel not configured". Then bake the image with
`kinhin image prepare --container`.

#### Keeping container data on an external volume

If you move the container app root (images, containers, kernels) to an external drive, install Apple's **signed
installer** package from the [apple/container releases](https://github.com/apple/container/releases) instead of the
Homebrew formula. It puts the CLI at `/usr/local/bin/container`.

macOS asks for **Full Disk Access** or **Removable Volumes** access before a process reads an external drive. kinhin
can't pass its own grant to the container daemons: `container system start` registers the API server with launchd,
and the API server registers each container's runtime helper and the network plugin with launchd too. launchd starts
them, not kinhin, so each binary needs its own grant. macOS ties a grant to the binary's code signature. The Homebrew
build is ad-hoc signed, so its signature changes with every build, and **`brew upgrade container` drops the grants**.
The next `container system start` or `container run` then fails, which looks like a random start failure after an
upgrade. The signed installer has a stable Developer ID signature, so grants survive its upgrades.

On the Homebrew build, re-grant after every `brew upgrade container`: in **System Settings → Privacy & Security → Full
Disk Access**, remove the old `container` entries and add the binaries again (`container`, `container-apiserver`,
`container-runtime-linux`, `container-core-images` and the network plugin, under the formula's `libexec`). Don't edit
the privacy database by hand.

`kinhin doctor` shows where `container` came from, how it is signed and whether its data is on an external volume
(the `cont from:` row, and `container.install` in `--json`). It warns when an ad-hoc build keeps its data on an
external volume. The warning does not make doctor fail, because the grants may be in place.

### Docker

`kinhin setup repair docker` installs Docker Desktop by default. Pick another provider with
`--method orbstack` or `--method colima`.

```bash
brew install --cask docker-desktop     # --method desktop (Docker Desktop: open it once after installing)
brew install --cask orbstack           # --method orbstack (OrbStack: open it once after installing)
brew install colima docker && colima start   # --method colima (command line only, no app)
```

Docker Desktop needs macOS 15 or newer and at least 4 GB of RAM. Then bake the image with
`kinhin image prepare --docker`. kinhin does not configure or start your Docker provider; it only runs containers in it.

Both are also what `kinhin video build` uses to build [videos of your own product](videos-for-your-project.md); the first build pulls
a video image of about a gigabyte.

## Local builds and Keychain access

A locally built copy is ad-hoc signed by default (`scripts/build-app.sh`), and macOS ties a Keychain item's access to the binary's code signature. A rebuilt app therefore cannot read the token that the previous build saved. `kinhin auth repair` restores access:

```bash
kinhin auth repair
```

Run it in Terminal.app, click **Always Allow** at the macOS prompt, then restart the daemon. The command reads every token in the store (forge, alerts and telemetry) with the prompt allowed, then reads each again from a new process: macOS remembers an **Allow** click only for the process that asked, so a one-time **Allow** is reported as still blocked and exits 1. It never changes a token. Items left under the old `com.orchard.runner` service are included too; a current-service copy of the same account wins, because the daemon does not fall back to the old copy then.

The menu bar app approves its own binary separately: open **Diagnostics → Restore Keychain access** and click **Always Allow** on every prompt. It reads every item under kinhin's Keychain services (current and old) with the prompt allowed, then verifies in a fresh process, the same way `kinhin auth repair` does. The daemon's repair (above) does not cover the app's signature.

If you have an Apple Development certificate, set `CODESIGN_IDENTITY` when you build (`scripts/dev-run.sh` finds one automatically). The signature then stays the same across rebuilds, so the Keychain approval survives.

Without an Apple account, make a self-signed local certificate once (your key stays in your login keychain and never leaves this Mac):

```bash
scripts/local-signing-setup.sh
KINHIN_LOCAL_SIGNING=1 scripts/build-app.sh
KINHIN_LOCAL_SIGNING=1 scripts/dev-run.sh
```

A locally signed build keeps one stable code identity across rebuilds, so after the first **Always Allow** the prompt does not come back when the code changes. It is a dev-only opt-in: no Sparkle key, no hardened runtime, no notarization (clear Gatekeeper with `xattr -cr /Applications/kinhin.app` if needed, as for an ad-hoc build). Approve the first locally signed build once with `kinhin auth repair` and Diagnostics → Restore Keychain access. The trade-off: after that approval, any binary signed with your local key and the same certificate and identifier can read your kinhin tokens without prompting, so keep the key in the login keychain and never commit it. Deleting the certificate does not take back access you already approved. To revoke it, open each kinhin item in Keychain Access (service `com.kinhin.runner`, and `com.orchard.runner` for old items) and remove kinhin from the **Access Control** list, or revoke the tokens at the forge and issue new ones. Saving a new token over an existing item keeps its access list, so remove the entry too. To stop further signing with the key, also delete the certificate and its private key. Only `/usr/bin/codesign` can use the key, and the key is non-extractable. `scripts/make-dmg.sh` refuses local signing, so it cannot reach a release artifact. If a build hangs, macOS is asking for the keychain password; run the setup in Terminal.app so you can answer it. Release signing is unchanged.

## How updates and installs are verified

- **Install script:** it refuses a download without `checksums.txt`, fetches over https only, and never strips the quarantine attribute. The copy attached to a release is stamped with the Developer ID Team ID of the shipped app, so it refuses an app that is not signed by that team or not accepted by Gatekeeper. A copy run from a checkout or a fork has no Team ID and can only verify that the signature is valid. A local DMG is checked against `DMG.sha256` when one sits next to it.
- **In-app update:** the menu bar app uses [Sparkle](https://sparkle-project.org). Each update archive must carry an EdDSA signature made with the release key whose public half is `SUPublicEDKey` in the installed app. Sparkle refuses an archive that fails that check, and it installs only over the running app with the same code signature. A Developer ID build also needs its own Gatekeeper-accepted, notarized signature.

## Full uninstall

```bash
kinhin cleanup --all               # VMs, images, caches
kinhin daemon uninstall            # the LaunchAgent
bash scripts/install.sh --uninstall   # the app and the CLI
```

`--uninstall` keeps your config and the Keychain PAT. To remove those too, delete the kinhin config directory
and the kinhin entries in Keychain Access.

## Update checks

After installing, the menu bar app checks for a new release at most once a day (Sparkle's scheduled check, `SUScheduledCheckInterval` in Info.plist). When one is found, the status-bar menu shows **Update available — kinhin x.y.z…**, and Settings → App offers **Install Update…**. Sparkle then downloads, verifies and installs the update over the running app and relaunches it, so there is no DMG to drag around. Any build, including a release build, honors `KINHIN_UPDATE_FEED=https://…/appcast.xml` to point the updater at another appcast. The feed only supplies candidates: each archive must still be signed with the build's `SUPublicEDKey`, so a redirected feed cannot install unsigned code.

The daemon survives an upgrade too. The app's LaunchAgent points at the app's own binary, so after an update the
launch-time check finds a daemon still running the previous build and restarts it (`launchctl kickstart`). Running jobs
are interrupted by that restart.
