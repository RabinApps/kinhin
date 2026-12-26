# Installing and updating kinhin

Every way to install kinhin, how each one updates, and how to remove it.

[← Back to README](../README.md)

## Ways to install

> **New in v0.0.1-beta-10.** The install script, run without options, and the DMG work in every release. `--cli-only`,
> `npx`, npm, Homebrew, the Linux downloads and `kinhin update` start with v0.0.1-beta-10; v0.0.1-beta-9 and earlier
> do not have them.

| Route | Command | Installs | Platforms | Updates by |
| --- | --- | --- | --- | --- |
| Install script | `curl -fsSL …/install.sh \| bash` | app and CLI | macOS arm64 | the app, or `kinhin update` |
| Install script, CLI only | `… \| bash -s -- --cli-only` | CLI | macOS arm64, Linux | `kinhin update` |
| DMG | download from [Releases](https://github.com/RabinApps/kinhin/releases/latest) | app | macOS arm64 | the app |
| npx | `npx kinhin` or `npx kinhin --cli-only` | what the script installs | macOS arm64; Linux gets the CLI | as for the script |
| npm | `npm i -g @kinhin/cli` | CLI | macOS arm64, Linux | `kinhin update`, which runs npm |
| Homebrew cask | `brew install --cask rabinapps/tap/kinhin` | app and CLI | macOS arm64 | the app, or `kinhin update`, which runs brew |
| Homebrew formula | `brew install rabinapps/tap/kinhin-cli` | CLI | macOS arm64, Linux | `kinhin update`, which runs brew |

Every route serves the same files from GitHub Releases. Use one route per machine.
`kinhin doctor` warns when more than one `kinhin` is on your `PATH`.

## macOS requirements

On a Mac, every route needs an Apple Silicon (arm64) machine; for Linux see [Linux](#linux). This table gives the macOS version each feature needs; other pages link here
rather than repeating it.

| Feature | Needs | Notes |
| --- | --- | --- |
| Install the app and CLI (script, DMG, Homebrew cask, npx) | macOS 15 | |
| CLI only (`--cli-only`, npm, Homebrew formula) | macOS 15 | |
| Tart macOS and Linux VMs (`runtime: tart`) | macOS 26 | Tart's formula depends on Softnet, which needs macOS 26 |
| Softnet (required by the default `isolation: strict` and by `tart_softnet: true`) | macOS 26 | Installed with Tart |
| Linux jobs in apple/container | macOS 26 | On macOS 15, use Docker Desktop instead |
| Linux jobs in Docker Desktop (`isolation: shared`) | macOS 15, 4 GB RAM | The default `strict` refuses Docker |
| On-device healing advisor (Apple Intelligence on) | macOS 26 | On macOS 15 the healing agent runs its rules only |
| Rented-Mac bootstrap script | macOS 15 for kinhin; macOS 26 for Tart | The script skips Tart on older macOS |

## Check the install

Run each command and compare. A non-zero exit status means it failed, and the message says why.

```bash
kinhin
```

```text
kinhin 0.0.1-beta-10 — autoscaling CI runners on your Mac

  setup    ready (N of N checks)
  daemon   not running
```

```bash
kinhin config init
```

```text
wrote ~/Library/Application Support/Kinhin/config.yaml
```

On Linux the file is written under `~/.local/share/Kinhin/`.

```bash
kinhin setup repair tart
```

When Tart is already on your `PATH`, the command skips it. If Softnet is installed but not yet given root, it prints the
one-time line from [Installing Softnet](#installing-softnet); run that line yourself.

```bash
kinhin image prepare
echo $?
```

```text
0
```

`image prepare` takes a while and prints its progress; `0` means the runner image is ready.

```bash
kinhin start
```

`start` stays in the foreground, so use a second terminal for the rest. Ctrl-C stops it.

### First job ran

Add a workflow to one of your repositories, with the labels from your config in `runs-on`:

```yaml
# .github/workflows/kinhin-check.yml
name: kinhin check
on: workflow_dispatch
jobs:
  hello:
    runs-on: [self-hosted, macos, arm64] # must include the labels in your config
    steps:
      - run: uname -a
```

Then open the repository's **Actions** tab, choose **kinhin check**, and click **Run workflow**. The run shows a green
check when it passes. Open the `hello` job: its log should print a line starting with `Darwin` (macOS) or `Linux`. A run that stays queued means no runner has picked it up yet;
check `kinhin start` is still running and that the labels match.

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

The script [verifies](#how-updates-and-installs-are-verified) what it downloads, copies **kinhin.app** to
/Applications, and symlinks the `kinhin` CLI into your bin dir — the first writable of
/opt/homebrew/bin, /usr/local/bin, and ~/.local/bin. Release artifacts are
Developer ID signed and notarized, so the app launches with **no Gatekeeper prompts** — the
Open-Anyway dance only applies to old releases or locally built copies (clear it with
`xattr -cr /Applications/kinhin.app`).

The script also:

- changes nothing when Homebrew or npm already owns `kinhin`, or when the `kinhin` in the bin dir is not its own;
- asks a running app to quit before it replaces it, opens it again afterwards, and stops without changing anything if
  the app is still running after a minute;
- changes nothing, uninstall included, when the running app may be running the fleet itself (no daemon), since an app
  that does deletes its VMs when it [quits](app.md#quitting). Quit it while no job is running, update from the app, or
  pass `--force` (`bash -s -- --force`).

### CLI only

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash -s -- --cli-only
```

The binary goes to `~/.local/share/kinhin/versions/<version>/`. A `current` symlink points at that version, and the
`kinhin` link in your bin dir points at `current`. The version it replaces is kept; older ones are removed.

`REPO`, `INSTALL_DIR`, `BIN_DIR` and `KINHIN_DATA_DIR` (an absolute path ending in `/kinhin`) move these. Set them
for `bash`, not for `curl`: `curl … | BIN_DIR=~/bin bash -s -- --cli-only`.

## npx and npm

Both need Node 18 or newer.

`npx kinhin` runs the release's install script for the package's own version and passes your options through, so
`npx kinhin --cli-only` is the CLI-only install above. Nothing stays installed through npm.

`npm i -g @kinhin/cli` installs a launcher and the binary for your platform, which npm then owns. Don't pass
`--omit=optional`: the binary comes as an optional dependency. pnpm and project-local installs run, but
`kinhin update` does not update them. `kinhin daemon install` refuses a binary in the npx cache, which npm may delete.

If you switch Node versions with nvm, fnm or similar, a global npm install moves with them. `kinhin doctor` warns when
the daemon's binary is gone; run `kinhin daemon install` again.

## Homebrew

Homebrew 5 and later asks you to trust a third-party tap once:

```bash
brew trust rabinapps/tap
brew install --cask rabinapps/tap/kinhin      # app and CLI
brew install rabinapps/tap/kinhin-cli         # or the CLI alone, on macOS or Linux
```

To hand an app you installed with the script or the DMG over to the cask, first update it to the release the tap has,
remove the `kinhin` link the script made, then adopt the app:

```bash
ls -l "$(command -v kinhin)"                  # should point into kinhin.app
rm "$(command -v kinhin)"
brew install --cask --adopt rabinapps/tap/kinhin
```

A cask install still updates itself in the app. Old copies of `install.sh` don't know about Homebrew and can overwrite
a cask, so use the current one.

## Linux

kinhin publishes the CLI for Linux on arm64 and x86_64. There is no app, and jobs run in Docker. CI runs the tests on
arm64. The unit tests also pass on x86_64: a full run on Ubuntu 24.04 with Swift 6.3 passed every suite except the three
`RPCHostile*` suites, which that run did not include. Two timing-sensitive cases failed once under load and passed when
rerun on their own.

It needs glibc 2.35 or newer (Ubuntu 22.04 or later, Debian 12 or later), libstdc++, libcurl and zlib. The install
script also needs curl, tar and OpenSSL 3, and jobs need Docker. On Debian or Ubuntu:

```bash
sudo apt-get install -y ca-certificates curl openssl libcurl4 zlib1g libstdc++6
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash -s -- --cli-only
```

On Linux the script always installs the CLI only, and it refuses a release it cannot verify with OpenSSL. Run the copy
attached to a release: a copy from a checkout has no signing key and refuses too. `npm i -g @kinhin/cli` and the
Homebrew formula need the same libraries.

### Docker on Linux

Installing kinhin never installs Docker, and never asks about it. When Docker is missing, the install script only names
the command below in its next steps. If you already have Docker, or would rather install it yourself, skip this.

On Ubuntu 22.04, 24.04 or 26.04, kinhin can install Docker when you ask it to:

```bash
kinhin setup repair docker
```

1. It prints the commands it would run and a warning, and changes nothing yet:

   ```text
   sudo apt-get update
   sudo apt-get install -y --no-remove docker.io docker-buildx
   sudo usermod -aG docker <you>
   ```

   These are Ubuntu's own packages. `--no-remove` makes apt stop rather than remove a package that conflicts.
2. It asks `Run these commands? [y/N]`. Anything but `y` or `yes` changes nothing. Without a terminal (a script, CI) it
   stops with an error instead of asking, unless you pass `--yes`.
3. After a yes, `sudo` asks for your password and the commands run. With `--yes` and no terminal, `sudo` must not need a
   password, or the command fails without changing anything.
4. Log out of every session and back in, or restart the machine if you use `loginctl enable-linger`: a login keeps the
   groups it started with, and so do your background services. Then check with `docker ps`.

Members of the `docker` group can control the whole machine, like root. kinhin needs that access to run jobs.

The command changes nothing when Docker already works, when the `docker` command is Podman's, or when Docker is
installed but stopped (it says how to start it). If Docker is installed but refuses your user, it offers only the
`usermod` step. On other distributions it prints a link to
[Docker's instructions](https://docs.docker.com/engine/install/); follow those, then add your user to the `docker` group.
`kinhin doctor` and the [healing agent](healing.md) never install Docker on Linux: they name this command.

Then set up the fleet. Docker must be running, and your user must be able to run `docker ps`:

```bash
# Writes ~/.local/share/Kinhin/config.yaml, set up for Docker.
# Then edit it: uncomment accounts: and one entry, and set its scope.
kinhin config init

# For GitHub; or add --gitea, --forgejo or --gitlab.
kinhin auth set

# Once: build the runner image.
kinhin image prepare --docker

kinhin doctor

# In the foreground, Ctrl-C to stop. Or: kinhin daemon install
kinhin start
```

Point a job at it with the labels in that config:

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux, x64] # or arm64
```

Under the default `isolation: strict`, jobs reach public IPv4 addresses only. If your forge is on a private address, set
`isolation: shared`. `strict` needs nothing more installed: kinhin builds a small firewall image in Docker before the
first job ([The network under `strict`](runtimes.md#the-network-under-strict)).

[Tasks](tasks.md) work on Linux too. There is no VM to run them in, so each one says where it runs: in
[Docker](tasks.md#docker-runs) with `runtime: docker`, or in the [sandbox](tasks.md#sandboxed-runs-on-linux) with
`isolation: shared`, which needs a few more packages.

`kinhin daemon install` writes a systemd user service. It stops when you log out, unless you run
`loginctl enable-linger`. Tokens are kept in an owner-only file, and kinhin
asks whether to encrypt it when you store one ([Security](security.md#known-limits)).

## Windows

> **Not released yet.** No release has a kinhin for Windows. This section describes the app that is being built, so details
> may change. Today, the only way to try kinhin on a Windows PC is [through WSL](#windows-through-wsl).

kinhin for Windows is an app and the `kinhin` command. It runs CI jobs from your forge on your own PC: it starts a runner when
a job is waiting and removes it when the job ends. You watch the queue, the runners and their logs in the app, and it also runs
scheduled and one-off [tasks](tasks.md).

**What you need**

- Windows 10 or newer on an x64 PC
- [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/), set to Linux containers, for jobs in Docker
- An access token for your [forge](forges.md)

**Where jobs run**

| Mode | Jobs | Isolation |
| --- | --- | --- |
| Docker | Linux jobs, each in its own container | All containers share Docker Desktop's one Linux VM, so this needs `isolation: shared` |
| Host mode | Windows jobs, directly on the PC | None: a job can read your files and kinhin's tokens. It is off until you agree to it for a route |

There are no Windows VMs, and the default `isolation: strict` runs no jobs on Windows. The sandbox for tasks is not available
either.

**Install it, once it is released.** Download the `.msi` file from
[Releases](https://github.com/RabinApps/kinhin/releases/latest) and open it. Windows asks for an administrator, because
kinhin is installed for the whole PC, in `C:\Program Files\kinhin`. The installer adds a Start menu entry and puts `kinhin` on
the `PATH`. It starts nothing.

**Signing.** The installer is not signed yet, so Windows would warn that it does not know the publisher. The
[Code signing policy](../website/legal/code-signing-policy.md) says what is planned and who approves a signature.

**Updates.** The app will check GitHub for a new version once a day. **Check for updates automatically** in Settings turns
that off.

**Remove it.** First run `kinhin daemon uninstall`, as each user who runs the daemon. Then uninstall Kinhin in Windows Settings,
under **Apps**. Your settings and logs stay in `%LOCALAPPDATA%\Kinhin`; to delete those and your tokens too, run
`kinhin reset --scope all` before you uninstall.

### Windows, through WSL

Until then, the Linux CLI should run inside
[WSL 2](https://learn.microsoft.com/en-us/windows/wsl/install), which is Linux in a virtual machine. **Nobody has tested
this yet**, and on most PCs it uses the x86_64 build, whose unit tests pass on x86_64 Linux but which has not been run under WSL. Jobs are Linux jobs in Docker: this does
not give you Windows or macOS runners.

1. In PowerShell, opened as administrator, install WSL and then restart Windows. This needs Windows 11, or Windows 10
   version 2004 or later, and installs Ubuntu:

   ```powershell
   wsl --install
   ```

2. Give Ubuntu Docker in one of two ways, not both, because
   [they can conflict](https://docs.docker.com/desktop/features/wsl/):
   - Docker Desktop on Windows, with Ubuntu turned on under **Settings > Resources > WSL Integration**.
   - Docker Engine installed inside Ubuntu, with `kinhin setup repair docker` once kinhin is installed. Run
     `wsl --shutdown` in PowerShell afterwards.
3. Stop WSL from shutting down when it looks idle. It does so after about 15 seconds, and a background service
   [does not keep it running](https://learn.microsoft.com/en-us/windows/wsl/systemd), so the fleet would stop with it. Put
   this in `%UserProfile%\.wslconfig` on Windows, then run `wsl --shutdown` in PowerShell:

   ```ini
   [general]
   instanceIdleTimeout=-1
   ```

4. Open Ubuntu and carry on as on any Linux machine, with the steps above. `kinhin daemon install` needs systemd,
   which is on by default in the Ubuntu that `wsl --install` sets up. If `systemctl status` fails, add `systemd=true` under
   `[boot]` in `/etc/wsl.conf` and run `wsl --shutdown` again.

WSL does not start with Windows, so open Ubuntu once after each restart. It may use half of the PC's memory by default;
change that with `memory` under `[wsl2]` in `.wslconfig`
([all settings](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)).

## Installing Tart

Tart runs the macOS runner VMs (and optional Linux VMs). The app's setup window installs it for you; from the terminal
the same installer is one command:

```bash
kinhin setup repair tart      # skipped if tart is already on your PATH
```

With the default settings you also need [Softnet](#installing-softnet), which has a one-time setup.

`kinhin doctor` shows the tart state. When it reports `tart: NOT FOUND` or `tart: INSTALLED BUT KILLED ON LAUNCH`, it
prints the exact repair commands for that state, and the app's setup checklist offers them as one-click fixes. Use
those rather than typing brew commands from memory; this section is the only place the manual commands are documented.

`tart: NO ANSWER` means that `tart --version` ran out of time, which a very busy Mac can cause. Nothing needs a reinstall:
run `kinhin doctor` again when the Mac is less busy.

These are the manual equivalents, for machines where `kinhin` is not installed yet or Homebrew must be driven by hand:

```bash
# Install (what `kinhin setup repair tart` runs)
brew tap openai/tools
brew trust openai/tools
brew install openai/tools/tart

# If `kinhin doctor` reports "INSTALLED BUT KILLED ON LAUNCH": the OpenAI-tap bottle is un-notarized
# (openai/homebrew-tools#27) and Gatekeeper kills it. Reinstall to pull the current bottle:
brew uninstall openai/tools/tart
brew install openai/tools/tart
```

Re-run `kinhin doctor` afterwards. If Tart is still killed on launch, the bottle has not been fixed yet: track
[openai/homebrew-tools#27](https://github.com/openai/homebrew-tools/issues/27), or install a notarized release by hand
from [github.com/openai/tart/releases](https://github.com/openai/tart/releases). The commands `doctor` prints are
authoritative if they differ from this page.

### Installing Softnet

Softnet is Tart's network filter: it keeps a job's VM away from your other VMs and your local network. `isolation: strict`,
the default, needs it, and **no Tart VM starts without it**. Homebrew installs it along with Tart from the OpenAI tap, but
does not set it up. Run this once after installing Tart; the first line does nothing if Softnet is already there:

```bash
brew install openai/tools/softnet
sudo chown root "$(readlink -f "$(which softnet)")" && sudo chmod u+s "$(readlink -f "$(which softnet)")"
```

**What the second line does.** It makes the Softnet binary owned by root with the set-user-ID bit set, so Tart can start
Softnet as root without a password prompt. Softnet needs root to filter the network traffic of each VM. The `sudo` prompt
asks for your password once, and kinhin never runs this step for you. The `brew install` line is needed only when Softnet
is missing, for example when Tart was installed some other way: Tart's formula normally brings Softnet in. Repeat the
second line after `brew upgrade softnet`, which replaces the binary and so the setting. The Homebrew formula needs macOS 26
or newer (checked with 0.26.0), and so does Tart's, since it depends on Softnet; see the
[macOS requirements](#macos-requirements).
`kinhin doctor` says whether Softnet is missing, too old or not set up. More in
[Isolating runner VMs from each other](runtimes.md#isolating-runner-vms-from-each-other).

## Installing a Linux runtime

Linux jobs are optional. Tart Linux VMs need only Tart and, by default, [Softnet](#installing-softnet). For containers,
use **apple/container** first;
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

Docker Desktop is free for companies with fewer than 250 employees and less than $10 million in yearly revenue; larger
ones and government bodies need a paid subscription
([Docker's terms](https://www.docker.com/legal/docker-subscription-service-agreement/)).
Docker Desktop needs macOS 15 or newer and at least 4 GB of RAM. Then bake the image with
`kinhin image prepare --docker`. kinhin does not configure or start your Docker provider; it only runs containers in it.

On a Mac, Docker runners need `isolation: shared` (or `none`): the default, `strict`, refuses them, because your Docker
provider's one Linux VM is shared by every container. Apple containers work under `strict`.

Both are also what `kinhin video build` uses to build [videos of your own product](videos-for-your-project.md); the first build pulls
a video image of about a gigabyte.

## Updating

The menu bar app updates itself; see [Update checks](#update-checks). Updating kinhin does not rebuild your runner
images (`kinhin image update` does that).

### `kinhin update`

```bash
kinhin update                  # to the latest release
kinhin update --check          # only report; exits 1 when there is one
kinhin update --version v0.1.0 # a chosen release, older or newer
kinhin update --force          # skip the restart wait and the running-app check
```

What it does depends on where this copy came from, which the `install:` row of `kinhin doctor` shows:

| Installed by | `kinhin update` runs |
| --- | --- |
| Install script or DMG (app) | the new release's `install.sh` |
| Install script or npx, CLI only | the new release's `install.sh --cli-only` |
| Homebrew cask | `brew upgrade --cask --greedy kinhin` |
| Homebrew formula | `brew upgrade kinhin-cli` |
| global npm | `npm install --global @kinhin/cli@latest` |
| source build, pnpm, local `node_modules`, anything else | nothing; it says what to do |

For the script's own installs, kinhin checks the release's signed file list and the `install.sh` it names before it
runs that script. It refuses to move to an older release unless you pass `--version`, and it can only go back to
releases that have a signature, so none up to v0.0.1-beta-9 (the first signed release is v0.0.1-beta-10). Homebrew
copies cannot take `--version`.

When kinhin.app is running and may be running the fleet itself, `kinhin update` changes nothing (for a script, DMG or
cask install), because quitting or replacing it could delete its VMs and running jobs. Quit kinhin when it is idle, or
update from the app. kinhin lets it through only when it sees another process, such as the daemon, holding the fleet,
so an open app that has not started a fleet is refused too. `--force` goes ahead anyway.

An installed daemon is then restarted with the new binary. If the restart fails, run `kinhin daemon restart`.

### The daemon after an update

The restart first holds back new instances and [task](tasks.md) runs, and waits for the instances still starting and
the tasks running: up to ten minutes, or two when the app restarts the daemon. It does not stop VMs; the new daemon
takes them over. A task cannot be taken over, so the restart is refused if one is still running after the wait. A paused
or stopped fleet stays that way across the restart.

`kinhin status` shows `draining` while new work is held back, and how many tasks are running. If the waiting command is
killed, the daemon lifts the hold itself within five minutes, and `kinhin resume` lifts it at once.

If you updated with brew or npm yourself, nothing restarts the daemon. `kinhin status` warns when the daemon runs
another version than the CLI:

```bash
kinhin daemon restart          # waits for starting instances and tasks; --force does not
```

The command then waits up to 90 seconds for the new daemon to answer and prints its version. If it never does (for
example it exits at startup because it cannot read a token from the Keychain, and launchd keeps respawning it), the
command exits non-zero with the last error from the daemon log. Run `kinhin auth repair`, then restart again.

> **First update from v0.0.1-beta-9.** The app that installs this update is the old one, so it does not wait for
> anything before it relaunches. Update while no job is running.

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

- **Install script:** it refuses a download without `checksums.txt`, fetches over https (or `file://` when `KINHIN_DOWNLOAD_BASE` says so), and never strips the quarantine attribute. The copy attached to a release is stamped with the Developer ID Team ID of the shipped app, so it refuses an app or CLI that is not signed by that team, and an app that Gatekeeper does not accept. A copy run from a checkout or a fork has no Team ID and can only verify that the signature is valid. A local DMG is checked against `DMG.sha256` when one sits next to it.
- **Signed file list (since v0.0.1-beta-10):** `checksums.txt.sig` is an Ed25519 signature over `checksums.txt`, made with the release key. The install script checks it with OpenSSL 3. On Linux that check is required. macOS ships no OpenSSL that can do it, so without one the script relies on the checksum and the code signature. `kinhin update` always checks the signature itself.
- **In-app update:** the menu bar app uses [Sparkle](https://sparkle-project.org). Each update archive must carry an EdDSA signature made with the release key whose public half is `SUPublicEDKey` in the installed app. Sparkle refuses an archive that fails that check, and it installs only over the running app with the same code signature. A Developer ID build also needs its own Gatekeeper-accepted, notarized signature.

## Uninstall

First remove what kinhin made:

```bash
kinhin cleanup --all               # VMs, images, caches
kinhin daemon uninstall            # the LaunchAgent, or the systemd unit
```

Then remove kinhin the way you installed it:

| Installed by | Remove with |
| --- | --- |
| Install script, npx or DMG | `curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh \| bash -s -- --uninstall` |
| Homebrew cask | `brew uninstall --cask kinhin` |
| Homebrew formula | `brew uninstall kinhin-cli` |
| npm | `npm rm -g @kinhin/cli` |

`--uninstall` removes the app, the CLI-only install and their links. `--uninstall --cli-only`
keeps the app. It stops and removes the daemon only when that daemon runs from what is being removed. Your config and tokens are kept. To remove those too, delete the kinhin config directory and the kinhin
entries in Keychain Access.

## The app's command line tool and daemon

- **Settings → Command line tool** links `kinhin` to the CLI inside the app, in the first writable of
  /opt/homebrew/bin, /usr/local/bin and ~/.local/bin. Use it after a DMG install. A `kinhin` that is not a link into a
  kinhin.app is left as it is. Move an app run from the disk image to Applications first.
- Installing the daemon from the app uses that same bundled CLI, not whichever `kinhin` is on your `PATH`.
- When the daemon runs another version than the app, Settings shows a warning with **Restart daemon**, or **Use this
  app's copy** when the daemon runs another copy of kinhin.

## Update checks

After installing, the menu bar app checks for a new release at most once a day (Sparkle's scheduled check, `SUScheduledCheckInterval` in Info.plist). When one is found, the status-bar menu shows **Update available — kinhin x.y.z…**, and Settings → App offers **Install Update…**. Sparkle then downloads, verifies and installs the update over the running app and relaunches it, so there is no DMG to drag around.

An app that runs the fleet itself (no daemon) waits before it relaunches, because quitting
deletes its VMs: it starts no new instances and lets running jobs and starting instances finish. Settings → Updates
shows what it is waiting for. **Update now** relaunches at once and stops those jobs. With a daemon there is nothing to
wait for.
It asks each forge whether a job is running; while a forge cannot answer, it keeps waiting.

Any build, including a release build, honors `KINHIN_UPDATE_FEED=https://…/appcast.xml` to point the updater at another appcast. The feed only supplies candidates: each archive must still be signed with the build's `SUPublicEDKey`, so a redirected feed cannot install unsigned code.

The daemon survives an upgrade too. The app's LaunchAgent points at the app's own binary, so after an update the
launch-time check finds a daemon still running the previous build and [restarts it](#the-daemon-after-an-update).
