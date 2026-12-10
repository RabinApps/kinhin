# Setting up the e2e Mac

The [end-to-end suite](e2e-testing.md) needs a dedicated Apple Silicon Mac with the `kinhin-e2e` runner label.
`scripts/e2e-mac-setup.sh` does the machine part: it checks the Mac, creates a standard macOS account for the
runner, installs the tools and registers the runner. Every step that changes the Mac has a `--dry-run`.

[← Back to End-to-end testing](e2e-testing.md) · [Contributing](../CONTRIBUTING.md) · [Hosted lanes](e2e-hosted-forges.md)

## Why a separate macOS account

The runner executes repository code on the machine it is registered on. A standard account keeps that work away from
your own files, Keychain, Docker data, Apple container data and Tart VMs, and it is the account you can delete when the
Mac stops being the e2e machine.

It is **not** a sandbox. Both accounts share the Mac's CPU, memory, disk and network, an administrator can read both,
and a job that escapes its container or VM reaches the runner account, not the whole machine. Treat the runner account
as the one that runs untrusted builds.

The suite already isolates itself inside whatever account runs it: it uses its own support directory
(`KINHIN_SUPPORT_DIR`), reads tokens from the environment, and names everything it creates `ke2e-*`/`ke2ed-*`. So a
normal kinhin fleet can keep running on the same Mac, in either account.

## What the Mac needs

| Item | Why |
| --- | --- |
| Apple Silicon | The suite boots macOS and Linux guests on Apple hardware; Intel Macs cannot run it |
| macOS 26 or later, with full Xcode 26 | `swift test` needs XCTest, which ships with Xcode, not the Command Line Tools |
| About 200 GB free | Forge images, runner images, Tart bases and the Docker VM's own disk add up |
| A LAN address | Containers cannot reach the host's `localhost`, so the suite addresses its forges by the Mac's address |
| Docker and/or the `container` CLI and/or Tart | Lanes whose runtime is missing are skipped, so at least one is needed |
| An account with admin on the repository and a `gh` login | Registering a runner needs a token, which only an admin can mint. That login stays in the admin account, not in the runner account |
| Somewhere to leave it running | Jobs arrive only while the runner's login item is running |

## The short version

```bash
scripts/e2e-mac-setup.sh check                    # read-only report; run it in either account
scripts/e2e-mac-setup.sh create-user              # in your admin account
# log in as kinhin-e2e once, open Terminal there, then:
scripts/e2e-mac-setup.sh prepare                  # add --no-docker to skip Docker Desktop
# in your admin account, and pipe the token into the runner account:
scripts/e2e-mac-setup.sh token | scripts/e2e-mac-setup.sh register --token-stdin
scripts/e2e-mac-setup.sh status                   # from either account
scripts/e2e-mac-setup.sh verify --tier quick      # from your admin account
```

Add `--dry-run` to `create-user`, `prepare`, `register`, `unregister` or `verify` to print every command and change
nothing. `check` and `status` never change anything.

## The steps

### 1. `check`

Prints one row per requirement: chip, macOS, the selected Xcode and its version, free disk, LAN address, CPU and
memory, each runtime, `gh` admin, the runner group's visibility, whether a runner already carries the labels, running
Tart VMs, and this account's own `kinhin-*` containers. An Xcode older than 26 fails, because `swift test` needs
XCTest from Xcode 26. Only a `fail` row makes it exit 1; a `warn` row names a lane that will be skipped, or a setting
to confirm.

The runner-group row warns unless the account can read the organization's runner groups: that needs organization admin,
which repository admin does not grant. Treat the warning as "confirm this by hand" and check the group in
**Settings → Actions → Runner groups**, as [Security](#security) describes.

### 2. `create-user`

Creates the standard, non-administrator account `kinhin-e2e` (or `--user NAME`) with a home folder. `sysadminctl` asks
for the new account's password and for your admin rights. It does not turn on automatic login and does not give the
account administrator rights. If the account exists, it does nothing.

Log in as the new account once. `prepare` and `register` must run there, because Docker Desktop, the Apple container
system, Tart images and the runner's login item all belong to a user session.

### 3. `prepare`

Run as the runner account. Installs `jq` and Tart through Homebrew, starts Docker Desktop (unless `--no-docker`) and
the Apple container system, waits for each one, and reports what Xcode is selected. With `--pull-tart-bases` it also
pulls `ghcr.io/cirruslabs/macos-tahoe-base` and `ghcr.io/cirruslabs/ubuntu`, which is tens of GB and can wait until the
first `full` run. Homebrew must already be installed for that account; the script does not install it.

### 4. `register`

Downloads the latest `actions-runner-osx-arm64` release into `~/actions-runner-e2e`, registers it with the labels
`kinhin-e2e`, works in `_work`, and installs a login item that starts it at every login. The runner takes one job at a
time.

The registration token lasts one hour, is never printed or stored. Get it from an account that is a repository admin
(`gh` is not needed in the runner account at all):

```bash
scripts/e2e-mac-setup.sh token | scripts/e2e-mac-setup.sh register --token-stdin   # same account: needs admin gh
```

When `token` runs in your admin account and `register` in the runner account, run `token` there and paste the line into
the runner account's terminal, or move it with `ssh`. Without `--token-stdin`, `register` uses the `gh` login of the
account it runs in, and that login must be an admin: it says so and warns.

The runner's name defaults to `<hostname>-e2e`; use `--runner-name` to change it, and `--labels` to add labels
(`kinhin-e2e` is always kept, because the workflow requires it). If the folder is already configured, `register` skips
the download and only finishes the login item, so a failed service step can be retried.

### 5. `verify`

Run from either account. Dispatches `.github/workflows/e2e.yml` by hand with the tier you name and watches the run. The
quick tier proves that the runner is wired up and needs no Docker. `--tier local` also boots Gitea and Forgejo in
containers and runs real jobs, so use it only when the Mac is free.

Read a failed run with `gh run view --repo RabinApps/kinhin <id> --log-failed`. Do not fall back to running
`scripts/e2e.sh` on the Mac: the workflow is the supported path, and a local run can disturb the fleet.

## Running beside a kinhin fleet

The suite never touches a fleet's `kinhin-*` instances, but both consume the same Mac:

- Raise the fleet's `reserve` (CPU and memory) by the suite's share before a scheduled run, and lower it afterwards:
  each daemon sizes itself from the host totals and cannot see the other.
- Apple allows two running macOS VMs per Mac. A Tart macOS lane refuses to start while two are running, and leftovers
  of an earlier run always block; `scripts/e2e-sweep.sh` removes them.
- The Docker VM has its own disk. A full one fails pulls with `no space left on device`.
- A killed run leaves daemons and containers behind. `scripts/e2e.sh` sweeps before and after a run, and
  `scripts/e2e-sweep.sh` does it on its own.

The `check` command reports the two rows that matter most: running VMs and this account's `kinhin-*` containers.

## Security

The repository is public, so a self-hosted runner on it is reachable by pull request code if you let it be. Three
settings keep that from happening, and all three belong in the repository, not on the Mac:

- The runner group that holds this runner should allow only this repository, never all public repositories.
- **Settings → Actions → General → Approval for running fork pull request workflows** must require approval for all
  external contributors.
- `e2e.yml` is manual only and disabled for pull requests. Keep it that way.

The workflow's repository secrets (the hosted-lane tokens) can be read by anything that runs on this Mac. Use the
throwaway accounts from [Setting up the hosted e2e lanes](e2e-hosted-forges.md), and let
`scripts/e2e-token-expiry.sh` remind you before a token lapses.

Keep `gh` out of the runner account. A `gh auth login` as an administrator stores a credential that `gh auth token`
returns, so code running on this Mac could act as that administrator, whatever the workflow's `GITHUB_TOKEN` allows.
Mint the one-hour token in your admin account instead and pass it with `--token-stdin`. If you ever logged in as an
admin there, run `gh auth logout` in the runner account. `check` warns when that account is not an admin: that is the
shape you want.

## Update and remove

- Update the runner: run `unregister`, then `register` again. `config.sh` refuses to reconfigure a folder that already
  holds a configuration, so a plain second `register` only finishes the login item (that is the retry path when
  `svc.sh` failed).
- Stop it for a while: `~/actions-runner-e2e/svc.sh stop`, and `start` to bring it back.
- Remove it: run `unregister` as the runner account. It stops the login item, removes it and deletes the runner from
  GitHub, and leaves the files in place. Delete `~/actions-runner-e2e` to reclaim them.
- Remove the account: delete `kinhin-e2e` in **System Settings → Users & Groups**.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| `svc.sh install` fails with a launchctl error | The command ran outside the runner user's GUI session. Log in to the Mac as that user and run `register` again from Terminal there; it skips the configured part and retries the login item |
| The workflow stays queued with no runner | `status` shows the runner offline: the login item is not running, or the Mac is asleep. Start it with `~/actions-runner-e2e/svc.sh start` |
| `register` says there is no admin `gh` login | That is the safe state for the runner account. Mint the token in an admin account with `token` and pipe it into `register --token-stdin` |
| `register` says the folder is configured for another name | It holds a configuration for the name in `~/actions-runner-e2e/.runner`. Run `unregister` there, or delete the folder, then `register` again |
| Docker lanes are skipped | Docker Desktop is not running in the runner account. Start it, or run `prepare` again |
| Apple container lanes are skipped | `container system start` has not run in this account. `prepare` runs it |
| A Tart macOS lane refuses to start | Two macOS VMs are already running (`tart list`); stop one, or run `scripts/e2e-sweep.sh` |
| Jobs fail with `no space left on device` | The Docker VM or the disk is full. Check the space inside Docker Desktop's settings, and see the disk row in `check` |
| `sysadminctl` reports a failure | Run it from an account that is an administrator, and check that no account with that name or short name already exists |

## What the script does not do

It does not install Xcode, install Homebrew, turn on automatic login, change a fleet's `reserve`, edit the schedules
in `.github/workflows/e2e.yml`, run `scripts/e2e.sh` locally, or touch existing kinhin, Tart, Docker or Apple container
workloads.
