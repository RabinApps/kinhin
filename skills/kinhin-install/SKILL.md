---
name: kinhin-install
description: Install kinhin and its prerequisites (Tart) on an Apple Silicon Mac or a Linux machine, locally or on a rented or remote Mac, and run the first-time setup sequence. Use when the user wants to install, set up or bootstrap kinhin, or get a new Mac serving CI jobs.
---

# Install kinhin

kinhin turns an Apple Silicon Mac or a Linux machine into an autoscaling pool of ephemeral self-hosted CI runners: one fresh VM or
container per job, deleted afterwards. This skill covers install and first run.

**Beta status (tell the user):** GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps Services, Buildkite and Bitbucket Cloud are supported. Gitea, Forgejo and GitLab CE have run real jobs on
every runtime; GitHub on Tart macOS VMs and apple/container; Azure DevOps on apple/container, Tart macOS and Linux VMs and Docker; Buildkite on apple/container and Tart macOS and Linux VMs; Bitbucket on Docker and apple/container with `isolation: shared`, and on Tart macOS and Linux VMs and apple/container under `strict`. Findings are welcome as GitHub issues ("Forge report").

## Requirements

- **Linux:** arm64 or x86_64, glibc 2.35 or newer, and Docker. The CLI only: no app, Tart or macOS jobs. Skip the Tart and
  Softnet steps and follow `docs/install.md#linux`.
- **Mac:** Apple Silicon (Intel is unsupported) and macOS 26 or newer, which Tart and Apple container need. kinhin itself runs on
  macOS 15, where Linux jobs can run in Docker with `isolation: shared`.
- About 60 GB free disk and at least 16 GB RAM. An 8 GB Mac should use Linux containers only.
- A forge token (see the `kinhin-configure` skill).
- On a Mac: Tart, for macOS VMs, and Softnet, which the default `isolation: strict` needs for every Tart VM.

Check the machine first. On a Mac, `uname -m` must print `arm64`, and `sw_vers -productVersion` must be 26 or newer
(15 is enough for Linux jobs in Docker).

## 1. Install Tart and Softnet

```bash
kinhin setup repair tart
```

(The `kinhin` CLI comes from step 2, so install kinhin first if the command is missing.) If `kinhin doctor` later
reports `tart: INSTALLED BUT KILLED ON LAUNCH`, the bottle is un-notarized; `kinhin doctor` prints the exact rollback
commands, and the manual brew equivalents are in `docs/install.md#installing-tart`.

Softnet keeps a job's VM away from the user's network. Under the default `isolation: strict` no Tart VM starts without it.
Homebrew installs it along with Tart; this does nothing if it is already there:

```bash
brew install openai/tools/softnet
```

It also needs a one-time setup as root. Do not run this yourself: give the user the line to run in their own terminal, and
wait until they say it is done. It has to be repeated after `brew upgrade softnet`.

```bash
sudo chown root "$(readlink -f "$(which softnet)")" && sudo chmod u+s "$(readlink -f "$(which softnet)")"
```

`kinhin doctor` says whether Softnet is missing, too old or not set up. Details: `docs/install.md#installing-softnet`.

## 2. Install kinhin

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
```

- Pin a version: `... | bash -s -- v0.1.0` (use a real release tag).
- Air-gapped: download `scripts/install.sh` and the DMG, then `bash install.sh /path/to/kinhin-<version>-arm64.dmg`.
- The installer verifies the DMG against the release `checksums.txt` and the code signature, copies `kinhin.app` to
  `/Applications`, and symlinks the `kinhin` CLI into the first writable of `/opt/homebrew/bin`, `/usr/local/bin`,
  `~/.local/bin`. Overrides: `REPO`, `INSTALL_DIR`, `BIN_DIR`.
- Old or locally built copies may need `xattr -cr /Applications/kinhin.app`. Official releases are notarized.

### Other routes (v0.0.1-beta-10 and later)

No release up to v0.0.1-beta-9 has these. If the installed version is older, use the command above.

- CLI only: `... | bash -s -- --cli-only`, or `npx kinhin --cli-only`.
- `npx kinhin` (app and CLI), `npm i -g @kinhin/cli` (CLI owned by npm).
- Homebrew: `brew trust rabinapps/tap`, then `brew install --cask rabinapps/tap/kinhin` (app and CLI) or
  `brew install rabinapps/tap/kinhin-cli` (CLI).
- Linux (CLI only, jobs in Docker): the same install command. It needs glibc 2.35+, libstdc++, libcurl4,
  zlib, curl and OpenSSL 3. Installing kinhin never installs Docker. The optional `kinhin setup repair docker` installs
  it on Ubuntu with `sudo`, so the user should run it in their own terminal. Show them the commands it prints and get
  their yes before you ever pass `--yes`.

Use one route per machine; the installer refuses to replace a copy that Homebrew or npm owns.
It also refuses to quit a running app that may be running the fleet; have the user quit it when idle, and do not pass
`--force` without their confirmation (running jobs would be lost).
Details: `docs/install.md#ways-to-install`.

### Optional: a Linux runtime

Only needed for Linux jobs. Use apple/container first; choose Docker only if the user already runs a Docker provider.

```bash
kinhin setup repair container     # apple/container (recommended): CLI + service, with the default Linux kernel
kinhin setup repair docker        # Docker: Docker Desktop by default; --method orbstack or --method colima
```

The manual equivalent of the apple/container repair is `brew install container` followed by
`container system start --enable-kernel-install`. The `--enable-kernel-install` flag is required; without it `container run`
fails. Details: `docs/install.md#installing-a-linux-runtime`.

## 3. First-run sequence

Run these in order, stopping to fix any failure before the next step:

1. `kinhin config init` writes a commented starter config to
   `~/Library/Application Support/Kinhin/config.yaml`.
2. Edit `accounts:` and `labels` (use the `kinhin-configure` skill), then `kinhin config validate`.
3. `kinhin auth set` stores the token in the Keychain. Never put tokens in the config or on the command line if you
   can avoid it. `--token-stdin` reads it from stdin; `--token X` still works but prints a warning.
4. `kinhin doctor` checks Tart, Softnet, disk, the token and the capacity cap.
5. `kinhin image prepare` builds the base image. It runs once, is slow and uses roughly 40 to 60 GB.
6. `kinhin start` runs in the foreground when no daemon is running. `kinhin daemon install` installs a LaunchAgent that
   survives reboots.
7. Trigger a workflow with `runs-on: [self-hosted, macos, arm64]` and watch with `kinhin watch` or `kinhin status`.

## Second Mac with the same setup

On the Mac that already works: `kinhin config export kinhin-config.yaml`. On the new Mac, after installing:
`kinhin config import kinhin-config.yaml`, then store each token it lists with `kinhin auth set --account NAME`, then
`kinhin setup status` for the images to prepare. Tokens and images are never copied. Over SSH in one step:
`kinhin config export | ssh other-host kinhin config import - --yes` (ask before `--yes` replaces an existing config).

## Rented or remote Mac

From your own machine:

```bash
ssh admin@host 'bash -s' < scripts/bootstrap-rented-mac.sh
```

The script is idempotent: it checks arm64 and macOS 15+, installs Tart and kinhin if missing, runs
`kinhin config init` if there is no config, and prints next steps. It never touches a token.

Then, on the Mac:

- Run `security unlock-keychain ~/Library/Keychains/login.keychain-db` in the SSH session, or the Keychain stays locked.
- Enable automatic login and keep FileVault off, because the LaunchAgent needs a GUI session.
- Run `kinhin daemon install` from a VNC or Screen Sharing session.
- Use one customer per Mac. Never pass tokens as arguments or environment variables.

## Update and uninstall

- Update: `kinhin update` (`--check` only reports). It uses brew or npm when they own the install, and restarts an
  installed daemon. If `kinhin help` does not list it, this copy is older: re-run the install command. Either way,
  re-run `kinhin image prepare` afterwards. Update from v0.0.1-beta-9 while no job is running.
- After a `brew upgrade` or `npm` update done by hand, run `kinhin daemon restart` (`kinhin status` warns when the
  daemon is on another version). It waits for the new daemon to answer and exits non-zero with the daemon's last error
  if it does not; for a Keychain read error, run `kinhin auth repair` and restart again.
- Uninstall, in this order: stop the fleet, `kinhin cleanup --all --yes`, `kinhin daemon uninstall`, then
  `bash install.sh --uninstall`, or `brew uninstall` / `npm rm -g @kinhin/cli` for those installs. The config and
  Keychain token are kept. Delete the config directory and the Keychain entries by hand if the user wants them gone.

## More

- [Install guide](https://github.com/RabinApps/kinhin/blob/main/docs/install.md)
- [Rented Mac guide](https://github.com/RabinApps/kinhin/blob/main/docs/rented-mac.md)
- [Hardware sizing](https://github.com/RabinApps/kinhin/blob/main/docs/hardware.md)
- If a command here fails or differs, trust `kinhin help` and `kinhin <command> --help` over this page.
