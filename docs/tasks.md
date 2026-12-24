# Scheduled and ad-hoc tasks

Run cron jobs and one-off commands on your machine with `kinhin task`. On a Mac, each runs in its own fresh VM by default,
and can use an Apple container, the task sandbox or a [Docker container](#docker-runs) instead. On Linux, a task runs in Docker
or the sandbox ([what differs](#mac-and-linux)).

[← Back to README](../README.md) · [Isolation](isolation.md) · [Why kinhin](why.md)

> **New in `v0.0.1-beta-10`.** `v0.0.1-beta-9` and earlier do not have tasks.
> The task sandbox has known weaknesses: read its [known limits](security.md#known-limits) before you run code in it that you
> do not trust. A fresh VM, the default, does not have them.

## What a task is

A task is a command that kinhin runs for you, with no forge in the loop. It runs on a schedule, or when you ask for it.
The kinhin daemon runs the scheduler, so there is no launchd job per task. Scheduled runs need the daemon
(`kinhin daemon install` keeps it up across reboots). `kinhin task run` also works without it, running the task in the
command's own process.

## Defining a task

Tasks live under a top-level `tasks:` list in `config.yaml`. `kinhin config validate` checks them like the rest of the
file, and the daemon picks up edits without a restart.

```yaml
tasks:
  - name: nightly-report
    run: |
      printf 'Authorization: Bearer %s' "$(cat "$KINHIN_SECRETS_DIR/API_TOKEN")" |
        curl -fsS -H @- https://api.example.com/report > report.json
    schedule:
      cron: "30 2 * * *"
      timezone: Europe/Berlin
    isolation: strict
    runtime: sandboxed        # the sandbox, as its own macOS user; leave out for a fresh Tart VM
    network: [api.example.com]
    allow_read: [~/Projects/site]
    timeout: 30m
    retries: 2
    missed: run-once
    env:
      REGION: eu
    secrets:
      API_TOKEN: report-token # file name: Keychain item name
    artifacts: [report.json]
```

| Key | Meaning | Default |
| --- | ------- | ------- |
| `name` | Unique name: letters, digits, `.`, `_`, `-`. Used by every `kinhin task` command. | required |
| `run` | A shell command line. Each run starts in an empty working directory, so use absolute paths (`none`) or fetch what you need. | required |
| `schedule` | `cron:` (five fields) with an optional IANA `timezone:`, or `every: 6h` (at least `1m`). Leave it out for a task you start by hand. | none |
| `isolation` | `strict`, `shared` or `none`; see [where a task runs](#where-a-task-runs). | `strict` |
| `runtime` | `tart`, `container`, `sandboxed` (under `strict` it needs the [sandbox users](isolation.md#a-separate-macos-user)) or [`docker`](#docker-runs) (on a Mac only with `isolation: shared`). | see below |
| `profile` | Sandbox permissions: `generic`, `node` or `xcode`. Only used in the sandbox. On a Mac, under `generic` and `node`, [user lookups and `ssh` do not work](#sandboxed-runs). | `generic` |
| `image` | Image for the VM or container. Needs `runtime` set to `tart`, `container` or `docker`. | `tart`: the top-level `image:` |
| `timeout` | Stop the run after this long (`1s` to `7d`). | `1h` |
| `retries` | Extra attempts after a failed one (0 to 10). | `0` |
| `concurrency` | `forbid` skips a run that would overlap the previous one, `queue` holds it (at most 10), `allow` runs both. It holds between the daemon and `kinhin task run` too. | `forbid` |
| `missed` | A run that came due while the machine slept or kinhin was stopped: `skip` or `run-once`. | `skip` |
| `env` | Plain variables. | none |
| `secrets` | A map of file name to Keychain item name (on Linux, a name in kinhin's own [secret file](#mac-and-linux)), read by the run as [files](#secrets); `{keychain: ITEM, env: true}` also sets it as an environment variable (needs `isolation: strict`). Store the value with `kinhin task set-secret ITEM`. | none |
| `network` | Hosts a sandboxed task may reach, on top of the profile's. A loopback host needs a port (`localhost:3000`) and private addresses are refused. A VM or container cannot enforce a list, so a task with `network:` is refused there. | none |
| `inspect_tls` | `true` makes the sandbox decrypt HTTPS to the allowed hosts and refuse a request meant for another site; see [Inspecting HTTPS](#inspecting-https). Sandboxed tasks only, and it needs a host to inspect. | `false` |
| `allow_read` | Absolute or `~/` paths a sandboxed task may read inside the [folders it is denied](isolation.md#tier-b-the-task-sandbox), such as a repository to clone or data to process. Home folders, `~/.ssh` and the Keychains are refused. | none |
| `artifacts` | Paths or globs, relative to the working directory, copied out after the run (at most 1,000 files, 256 MiB). Anything named `.git` is left out. | none |
| `notify` | Raise an [alert](alerts.md) when a run fails or is missed. A webhook with an `events:` filter does not receive task alerts. | `true` |

## Start from a file or folder

You do not have to write the block yourself. Pick a file or a folder and kinhin reads it, then fills the task in:

```bash
kinhin task analyze ~/Projects/acme-web          # a folder
kinhin task analyze ./scripts/backup.sh --json   # a file; machine-readable output
```

In the app it is **New Task → Choose a File or Folder…**. The sheet shows what was found, and every field stays editable.

| Pick | What kinhin reads |
| ---- | ----------------- |
| Folder | The project detector's manifests and version files (`package.json`, `Package.swift`, `go.mod`, `Cargo.toml`, `pyproject.toml`, `Gemfile`, Gradle, Maven), and the test command each one implies. |
| File | Its extension and shebang for the language, and the first word of each command line for the tools. At most 64 KiB of UTF-8; a binary or larger file is refused with the reason. |

From that it suggests `name`, `run`, `runtime`, `isolation`, `image`, `profile`, `timeout` and `network`. Three
things shape the result:

- **A runner sees no folder on your machine.** A folder that is a git repository with a remote becomes
  `git clone --depth 1 <remote> repo && cd repo && <command>`. With no remote, the runner cannot get the code, so
  the task becomes `isolation: none` and the analysis warns you. A file's text is put into `run` as it is, because a path
  alone would not exist in the guest.
- **On Linux the runner is a Docker container.** The suggestion is `runtime: docker` with the image from your `docker:`
  section. An Xcode project gets a warning, because Xcode runs only on a Mac.
- **An image bakes some tools and not others.** When the tools a task needs are not in the chosen image, the run starts
  with `kinhin-toolchain install <specs> || exit 1`, so the run fails on the install instead of in the middle of the
  work. The rest of the run finds the installed tools on its `PATH`. You can write such a line in your own `run` too.

## Start from the gallery

The gallery has ready-made tasks. Pick one, fill in its inputs, and add it. In the app it is a page, opened with **Tasks → Gallery…**. Each
card opens the New Task sheet with the template's inputs at the top and every other field already filled in, and
nothing is added until you press **Add Task**.

| Template | What it does | Runs in | Default schedule |
| -------- | ------------ | ------- | ---------------- |
| Nightly dependency audit | Clones an https repository and runs `npm audit`; saves `audit.json`. Fails at the level you choose. | sandbox | `0 3 * * *` |
| Stale branches | Clones a repository's refs and lists the branches with no commit in the days you set, as `stale-branches.txt`. Reports only. | sandbox | `0 8 * * 1` |
| Outdated dependencies | Installs with `npm ci` and saves `npm outdated` as `outdated.json`. Outdated packages do not fail the run. | sandbox | `0 7 * * 2` |
| Endpoint uptime | Requests a URL and writes its status to `uptime.txt`; fails when the status is not the expected one or the request times out. | sandbox | `*/15 * * * *` |
| Certificate expiry | Fails when a host's TLS certificate expires within the number of days you set. | sandbox | `0 9 * * *` |
| API report | Fetches an HTTPS report with a token from the Keychain, saved as `report.json`. | sandbox | `0 6 * * *` |
| Repository mirror | Makes a `git clone --mirror` and saves it as `repo.bundle`. | sandbox | `0 4 * * 0` |
| AI review | Builds the `ai-review` Rust program from a repository (`rustc`, no crates), then asks a local Ollama on `127.0.0.1` for a verdict on the latest commit (`decision.json`, from `clef-flash`) and a written review (`review.md`, from `qwen3:8b`). The sandbox may reach only the program's host, the reviewed repository's host and the Ollama address. Runs by hand. | sandbox | by hand |

The inputs are checked before anything is written. A repository must be an `https://` URL with no shell syntax in it.
The inputs that become environment variables (the stale-branch cutoff, the expected status) never go into the command.
The API token is a secret file (`$KINHIN_SECRETS_DIR/API_TOKEN`), never part of the command.

Two limits apply:

- **Sandbox templates need the sandbox users**: `sudo kinhin sandbox install` once, and a network host list, which a VM
  cannot enforce. Repositories must be public: the clone has no credentials.
- **Task names are unique.** A template's default name gets a number when a task already has it
  (`nightly-dependency-audit-2`), and you can type any other name in the sheet.

## Secrets

A secret reaches a run as an owner-only file. It can also be an environment variable, for programs that read their
settings from the environment.

`KINHIN_SECRETS_DIR` holds the directory, and each entry of `secrets:` is one file in it, named after the entry:

```bash
cat "$KINHIN_SECRETS_DIR/API_TOKEN"
```

Write an entry as `{keychain: ITEM, env: true}` to also set the value as the environment variable the entry is named
after:

```yaml
secrets:
  API_TOKEN: report-token                        # file only
  DATABASE_URL: { keychain: db-url, env: true }  # file and $DATABASE_URL
```

Then a program that reads `process.env` runs as it is, with no wrapper:

```bash
npm test   # reads process.env.DATABASE_URL
```

`keychain: db-url` names the Keychain item stored with `kinhin task set-secret db-url`; the secret itself is never in
the config. `kinhin task add` writes the same entry with `--env-secret DATABASE_URL=db-url`; `--secret NAME=ITEM` stays
file only. In the New Task sheet, the
**Env** toggle sets `env: true` on a secret row, and is disabled when Isolation is Docker or None. A saved task's detail view shows
**Also an env var** on its env secrets; edit `config.yaml` to change them.

The directory is `0700` and each file `0600`. A file holds the Keychain value byte for byte, with no newline added.
The files are removed when the run ends. With `env: true`, the value is exported as `$NAME` (the entry's name) for the
whole run, and the file is still written. Every tier delivers the files this way. Names you set under `env:` are
ordinary variables and cannot share a name with a secret.

A task with `isolation: shared` runs in the sandbox as your own user, and `isolation: none` runs on the host as you.
Another job of your user can read the [environment and arguments of those processes](isolation.md#tier-b-the-task-sandbox),
so `env: true` is refused for both: the config check names the entry and says that `isolation: strict` is needed. A
`strict` task runs in its own VM, container or sandbox user, which keeps its environment inside that instance. Keep a
file-only secret that another process must not see out of the environment and out of arguments:

- Do not `export` a file-only secret, and do not pass it as an argument of a program (`curl -H "Authorization: ..."` puts
  it in `ps`).
- Hand it over on stdin or as a file path: `printf` and `read` are built into the shell, so
  `printf '%s' "$(cat "$KINHIN_SECRETS_DIR/API_TOKEN")" | tool --token-stdin` starts no process with the value.

A run's log shows `[REDACTED]` in place of a secret's value, and of each line of a value with several. Values and lines
shorter than 8 characters are **not** masked, because masking them would mangle ordinary text; kinhin warns in its own log
when a task uses such a value. Its base64 and percent-encoded forms are masked too. A value the task changes in another way (hex,
or one with a `'` in it under `set -x`) is not recognized.

## Managing secrets

Store a value for a Keychain item (hidden prompt):

```bash
kinhin task set-secret report-token
```

Or without a TTY:

```bash
kinhin task set-secret report-token --token-stdin < secret.txt
kinhin task set-secret report-token --from-file ./secret.txt
```

On a Mac the value goes into your Keychain. Linux has no Keychain, so kinhin keeps it in a file only your user can read, and
asks whether to encrypt that file (AES-256-GCM) when you store a secret at a terminal. Press Enter for yes. kinhin then
makes a key, encrypts everything in the file, and finds the key by itself from then on, in the daemon too.

The key is sealed to the machine with `systemd-creds` where that works (systemd 256 or later, for an ordinary user), and
otherwise kept in `~/.config/kinhin/token-key`. Without its key the file cannot be read. Back a key file up apart from the
secrets. A sealed key works only for your user on that machine, so keep your own copy of the secrets: after a reinstall or
on a new machine you have to store them again. Encryption protects a copied file or a backup, not secrets from someone who
can read your files or is root.

If you answer no, or a script stores the secret with `--token-stdin`, the file stays **plain text** and `set-secret` says
so. kinhin asks again the next time. For a script, supply a key yourself:

```bash
(umask 077; openssl rand -base64 32 > ~/.kinhin-key)
export KINHIN_TOKEN_KEY_FILE=~/.kinhin-key
```

Set that variable for the daemon too, or it cannot read the file. The [security page](security.md#known-limits) has the other
ways to supply a key.

List the items tasks reference (names only, never values):

```bash
kinhin task secrets list
```

Check, rotate or delete one:

```bash
kinhin task secrets check report-token
kinhin task secrets rotate report-token
kinhin task secrets delete report-token
```

A run resolves every `secrets:` entry before it starts. If an item is missing, the run fails once with the full list of
missing items, not one at a time.

## Where a task runs

On a Mac, leave `runtime` out for a fresh VM. If you want something lighter, or kinhin runs on Linux, the choice is usually between
the [sandbox](#sandboxed-runs) and [Docker](#docker-runs):

- **The sandbox** runs the task on the machine itself, with the tools you have installed, and can hold it to a list of
  hosts.
- **Docker** runs the task in its own container, with only the tools in its image. It can reach any public IPv4 address.

Both share a kernel with something else, so neither is as strong as a VM. [This table](#sandbox-or-docker) compares them.

### Mac and Linux

| | Mac | Linux host |
| --- | --- | --- |
| No `runtime` set, `strict` | a fresh Tart VM | does not run: there are no VMs, so set `runtime: docker` |
| `runtime: tart` or `container` | yes | no |
| `runtime: docker` | only with `isolation: shared` | with `strict` (the default) or `shared` |
| A Docker task shares a kernel with | your other Docker containers | the host itself |
| `runtime: sandboxed`, `strict` | as a separate [sandbox user](isolation.md#a-separate-macos-user) | refused |
| `runtime: sandboxed`, `shared` | as your user, in Seatbelt | as your user, in [bubblewrap](#sandboxed-runs-on-linux) |
| `isolation: none` | directly on the Mac | directly on the host |
| An `env: true` secret | `strict` VM, Apple container or sandbox user | `strict` Docker task |
| Secret values are kept in | your Keychain | an owner-only file, encrypted if you say yes when [kinhin asks](#managing-secrets) |
| Managed from | the app or the CLI | the CLI |

The shortest config that works on both names Docker and `isolation: shared`. On a Linux host, leave `isolation` out to get
`strict`.

### What each setting does

This table is for a Mac unless it says otherwise.

| `isolation` | `runtime` | The task runs |
| ----------- | --------- | ------------- |
| `strict` (default) | unset or `tart` | in a fresh Tart VM (macOS or Linux, by the image), deleted afterwards. Softnet is required. |
| `strict` | `container` | in a fresh Apple `container`, deleted afterwards |
| `strict` | `sandboxed` | in the task sandbox as a [sandbox user](isolation.md#a-separate-macos-user), once `sudo kinhin sandbox setup` has made one. Refused on a Linux host. |
| `shared` | unset or `sandboxed` | in the [task sandbox](isolation.md#tier-b-the-task-sandbox) on a Mac or [Linux host](#sandboxed-runs-on-linux), as your user. On a Mac an administrator must [allow this](isolation.md#tier-b-the-task-sandbox) first; until then the task is refused. |
| `shared` | `tart` or `container` | in a fresh VM or container; Softnet follows `tart_softnet` |
| `shared` | `docker` | in a fresh, hardened [Docker container](#docker-runs), deleted afterwards |
| `strict` | `docker` | the same on a Linux host; refused on a Mac |
| `none` | | directly on the machine as your user, on a Mac or a Linux host, with **no isolation**. `runtime`, `image`, `profile` and `network` are refused. |

kinhin never falls back to a weaker tier: if it cannot give a task what it asks for, the run fails and says why. So a
`strict` task with `runtime: sandboxed` fails, naming the install command, until the sandbox users are installed. That
tier was [attacked](isolation.md#what-is-verified) in a macOS 26 VM only. `kinhin task list` shows where each task runs
(`sandbox user`, `sandbox`, `VM`, `container`, `Docker container`, or `cannot run` for a task this machine refuses); the app says **Sandbox user** or **Sandbox (you)** for the two sandbox
kinds.

### VM and container runs

The image must be one `kinhin image prepare` built (the container default is the first `container:` pool's image, else
`kinhin-ci-linux`). The command, variables and secrets reach the guest on stdin, never as arguments, and no host folder
is shared with it. The guest writes the secret files itself, outside the working directory. A Tart run is refused if Softnet is required and not installed
([setup](runtimes.md#isolating-runner-vms-from-each-other)).

### Docker runs

`runtime: docker` runs a task in a fresh Docker container. It is one more choice beside the VM, the Apple container and
the [sandbox](#sandboxed-runs), and replaces none of them. It is never chosen for you: a task has to name it. On a
[Linux host](install.md#linux), which has no Tart or Apple `container`, the choice is Docker or the sandbox.

```yaml
tasks:
  - name: link-check
    runtime: docker
    isolation: shared        # needed on a Mac; leave it out on a Linux host
    image: "ubuntu:24.04"
    run: ./check-links.sh
```

**It is weaker than a VM.** The container has no kernel of its own. On a Mac it shares one with every other Docker
container, so `strict` refuses it there, as it does for runners. On a Linux host it shares the host's own kernel: a kernel
exploit in a task reaches the host, your files and kinhin's tokens.

Every Docker task gets the limits of a [strict container](isolation.md#the-network-of-a-strict-container), under `shared` too:
few capabilities, `no-new-privileges`, a process limit, and a firewall that allows public IPv4 addresses only. No host
folder and no Docker socket is mounted. kinhin builds the firewall image on first use, and runs nothing in a container
the firewall does not hold in.

In the app, choose **Docker** under **Isolation** in the New Task sheet. It saves `isolation: shared`.

The image needs `bash`, and defaults to `docker.image`, else `kinhin-ci-linux`. CPUs and memory follow `docker.cpus` and
`docker.memory_gb`. On a Mac, an `env: true` secret needs `strict`, so a Docker task there gets its secrets as files only.

### Sharing the Mac with CI

Tasks and the fleet are held to one limit: Apple's two macOS VMs, and the instances this Mac fits (your reserve and
`max_runners`). It holds across processes, so a `kinhin task run` beside the daemon counts too. A run waits, up to its
own timeout, for a free slot, and waiting is first come, first served: neither tasks nor CI jobs can keep the other
out by being quicker to ask. While a task waits, the fleet gives up one idle instance for it (a warm VM first, else a
runner the forge reports idle) and replaces it after the task, `min_runners`, `min_idle` and `warm_pool` included. A
busy runner is never stopped for a task, and neither is a VM kinhin did not create, so a task can still time out.

If the process running a task is killed or crashes, the daemon's sweep (and `kinhin task history`) records the run as
failed, interrupted. Its `kinhintask-*` instance stays behind until kinhin sweeps it:
the daemon does that when it starts and then every minute, and so does the next task run that uses a VM or container.
Each instance has a record, held by the process that created it for as long as it lives, so a sweep never touches a run
that is still going (another `kinhin task run` beside the daemon included) and never deletes anything kinhin did not
create. Processes with a different support directory (`KINHIN_SUPPORT_DIR`) keep separate records and leave each
other's instances alone. A secret file that a killed process left on the machine is removed the same way.

Known gaps:

- Docker and host-mode runners are not counted against that limit, except that a Docker task counts Docker runners. Your
  other Docker containers never count. VMs of another macOS user, or of a process with a
  different support directory, count only once `tart list` shows them running, or not at all for another user's.
- A `strict` task in an Apple container reaches public addresses only ([firewall](isolation.md#the-network-of-a-strict-container)). A `shared` one reaches your LAN and this Mac.

### Sandboxed runs

The sandbox needs Node.js 22.12 or later, ripgrep and one exact release of Anthropic's
[sandbox-runtime](https://github.com/anthropic-experimental/sandbox-runtime):

```bash
brew install node ripgrep && npm install -g @anthropic-ai/sandbox-runtime@0.0.83
```

`kinhin doctor` checks these when a task or host route needs them. A task that runs as a sandbox user needs them
installed system-wide, not under your home. What the sandbox protects, and what it does not, is
in [Isolation](isolation.md#tier-b-the-task-sandbox). Read it before running anything you do not trust there.

A `strict` sandboxed task also needs the sandbox users, installed once:

```bash
sudo "$(command -v kinhin)" sandbox setup   # add --dry-run (no sudo needed) to see what it would do
```

It first copies Node, ripgrep and `srt` into `/usr/local` where the sandbox users can read them (the brew and npm
commands above are then optional), creates hidden users and a sudoers rule, copies the `kinhin` you ran to
`/private/var/kinhin-sandbox/bin` and adds a line per user to `/etc/passwd`. If `kinhin sandbox status` says the users
were installed by an older build, run `setup` again. These runs have no connection to `launchd`, so `launchctl` and `open` do not work in them. With
`profile: xcode`, SwiftPM builds work but `xcodebuild` opens no project (seen on macOS 27.2 with Xcode 27.2). See
[A separate macOS user](isolation.md#a-separate-macos-user).

A `shared` sandboxed task with the `generic` or `node` profile also runs without a connection to `launchd`, so the
task cannot ask your login session anything. Nothing in such a run can look your account up:

- `whoami` and `id -un` print a number, and Node's `os.userInfo()` throws. `USER` and `LOGNAME` are set; read those.
- `ssh` refuses to start (`No user exists for uid …`), so clone and push over HTTPS, with the host in `network:`.
- `git commit` works without setting an identity: the run's own `~/.gitconfig` names you and `user@hostname`. A
  repository's own config still wins.

A run that ends with exit 98 and `kinhin: the run can still reach launchd; nothing was run` was stopped before your
command started, because `launchd` still answered. The `xcode` profile keeps the connection, which `xcodebuild` needs,
so use it only for code you trust. See [A run without launchd](isolation.md#a-run-without-launchd).

#### Inspecting HTTPS

The `network:` list is checked by host name. An HTTPS connection is a tunnel the sandbox's proxy cannot look into, so a
server you allow that also serves other sites, such as a shared CDN, can be asked for one of those. To close this, set
`inspect_tls: true`:

```yaml
tasks:
  - name: fetch-report
    run: curl -fsS https://api.example.com/report -o report.json
    isolation: shared
    runtime: sandboxed
    network: [api.example.com]
    inspect_tls: true
```

The proxy then decrypts each HTTPS connection with a certificate authority it makes for that run, and refuses a request
whose `Host` is not the host the connection was opened to (status 421) and any tunnel it cannot read. The run trusts
that authority through `SSL_CERT_FILE`, `CURL_CA_BUNDLE`, `GIT_SSL_CAINFO` and `NODE_EXTRA_CA_CERTS`; its private key
stays outside the sandbox. It is off by default: a program that pins certificates, or that reads none of those variables,
fails to connect. In the app, tick **Inspect HTTPS** under the network hosts of the New Task sheet; from a terminal, pass
`--inspect-tls` to `kinhin task add`. A task that is not sandboxed, or that has no host to inspect, is refused with it.

### Sandboxed runs on Linux

On a [Linux host](install.md#linux) the same `srt` uses [bubblewrap](https://github.com/containers/bubblewrap)
instead of Seatbelt. The task has to say `isolation: shared`: `strict` with `sandboxed` means a separate macOS user, so it
is refused there.

```yaml
tasks:
  - name: link-check
    runtime: sandboxed
    isolation: shared
    network: [example.com]
    run: curl -fsS https://example.com > /dev/null
```

Install Node.js 22.12 or later (Ubuntu 24.04's own is too old), then:

```bash
sudo apt-get install -y bubblewrap socat ripgrep && sudo npm install -g @anthropic-ai/sandbox-runtime@0.0.83
```

Ubuntu 23.10 and later stop bubblewrap from making namespaces. This AppArmor profile allows it for `/usr/bin/bwrap`
only, which is narrower than turning the restriction off. Any program on the machine can then use bubblewrap to reach
kernel features that Ubuntu closes by default:

```bash
sudo tee /etc/apparmor.d/bwrap >/dev/null <<'PROFILE'
abi <abi/4.0>,
include <tunables/global>
profile bwrap /usr/bin/bwrap flags=(unconfined) {
  userns,
}
PROFILE
sudo apparmor_parser -r /etc/apparmor.d/bwrap
```

`kinhin doctor` says what is missing, and a task is refused rather than run without the sandbox.

- **The run sees only its own processes, shared memory and network.** It has no capabilities and cannot open Unix
  sockets, the Docker socket included. It reaches the hosts in `network:` and nothing else.
- **Home folders, `/root`, `/tmp`, `/var/tmp`, `/run`, `/srv`, `/media` and `/mnt` are hidden**, apart from the run's own
  folder, the tools it needs and `allow_read:`. The rest of the system, such as `/etc` and `/opt`, stays readable where
  your user can read it.
- **It shares the host's kernel**, like a Docker task, so a kernel exploit gets out.
- **A cancelled run ends at once**, without a chance to clean up. If kinhin itself crashes, the run goes on until the
  daemon's next sweep or the next task.
- **`profile: xcode` is refused**, and so is running kinhin as root.

### Tasks on a Windows host

> Only in the new engine, which is not released yet. The released kinhin has no tasks on Windows.

| On Windows | The task runs |
| ---------- | ------------- |
| `isolation: none` | directly on the machine as your user, with **no isolation**, in Windows PowerShell |
| `runtime: docker` with `isolation: shared` | in a Docker container, with the shell of its image |
| everything else, such as `strict` or `runtime: sandboxed` | does not run; the reason says so |

```yaml
tasks:
  - name: clean-builds
    isolation: none
    run: |
      Get-ChildItem C:\builds -Directory | Where-Object LastWriteTime -lt (Get-Date).AddDays(-14) |
        Remove-Item -Recurse
    schedule: { cron: "0 4 * * *" }
```

`run` is for **Windows PowerShell 5.1**, because every Windows has it, in the same version:

- **An error of a PowerShell command ends the run**, which then has failed. A program that exits with another code than 0 does
  not end it: the run goes on, and ends with the code of the last program. Write
  `if ($LASTEXITCODE) { exit $LASTEXITCODE }` after a program that has to succeed.
- **`&&` does not exist in 5.1.** Write one command per line.
- **A path in quotes needs `&` in front**: `& "C:\Program Files\Tool\tool.exe" --run`.
- **For another shell, call it**: `pwsh -File C:\scripts\report.ps1` or `cmd /c C:\scripts\report.bat`.
- **The run gets the variables Windows itself sets**, such as `PATH` and `USERPROFILE`, and those under `env:`. Other
  variables of kinhin are not passed on.
- **Everything the run started ends with it**, also what it left in the background.

### Sandbox or Docker

On a Linux host:

| | Sandbox | Docker |
| --- | ------- | ------ |
| Sees | your installed tools | only its image |
| `network:` list | enforced | refused; all public IPv4 is open |
| Runs as | your user | root in its container |
| `strict` | refused | allowed |

On a Mac it is the other way round for `strict`: the sandbox allows it, as a
[sandbox user](isolation.md#a-separate-macos-user), and Docker refuses it. The rest of the table holds there too, except that
a `strict` sandboxed task runs as that user and sees only tools installed system-wide.

## Running and watching tasks

```bash
kinhin task add nightly --run 'sw_vers' --cron "0 3 * * *"   # write a new entry to config.yaml
kinhin task add report --run 'npm test' --env-secret API_TOKEN=report-token   # also exported as $API_TOKEN
kinhin task set-secret report-token   # store a secret's value in the Keychain (hidden prompt)
kinhin task list                      # every task, its schedule, next run and last result
kinhin task run nightly               # run now, outside the schedule
kinhin task logs nightly              # output of the latest run
kinhin task history nightly           # past runs with result and duration
kinhin task disable nightly           # keep it in the config but stop scheduling it
kinhin task enable nightly
```

kinhin keeps the last 50 runs of each task with their
size-bounded logs and artifacts, and masks secrets it knows in logs. The app has a Tasks screen as well. See the
[CLI reference](https://kinhin.dev/cli/commands).

## Check a task

A task can look right and still fail on the runner, because the image has no `node`, no `pnpm` or no `go`. Check it
before you rely on the schedule:

```bash
kinhin task check nightly              # name from config.yaml
kinhin task check ./scripts/backup.sh  # a file: analyze it, then check it
```

The app has the same **Check** button in the task's detail view. What it does:

1. It builds a script: for each command the task's `run` names, catalog tool or not, a line that prints `KINHIN_CHECK
   tool=<name> state=found|missing version=<v>`, then `KINHIN_CHECK run=started`, then the task's `run` unchanged, then
   `KINHIN_CHECK run=exit code=<n>`. A run that fails on a tool no catalog lists, such as `jq` or `docker`, still gets a
   row for it.
2. It runs that script once through the task's own runner: same `runtime`, `image`, `isolation`, `profile`, `env` and
   `secrets`. Retries are 0, artifacts are not copied, a run that overlaps is allowed, and the timeout is the task's
   own capped at 10 minutes.
3. It reports each tool as found or missing, and the run's exit code and log tail. The run is in the task's history with
   the trigger `check`.

It is a **real run**, on the real runner, so it has the run's side effects. It proves that the runner can start and that
the tools are there; it does not replace a scheduled run.

| Exit code | Meaning |
| --------- | ------- |
| 0 | Every tool was found and the run exited 0. |
| 1 | A tool is missing, or the run failed. The report says which. |
| 2 | Usage error. |

## When a run is missed

A machine sleeps, restarts and gets updated. kinhin stores each task's next slot, so after a gap it knows what it missed. A
slot noticed more than two minutes late counts as missed: `missed: skip` records it and waits for the next one,
`missed: run-once` runs the task once, however many slots passed.

A daemon restart (`kinhin daemon restart`, `kinhin update` or the app) waits for the tasks that are running. Runs that
come due meanwhile are held and start once the new daemon is up. `--force` cancels the running ones and restarts at once.

## What tasks do not do

- **No dependencies between tasks.** There are no DAGs or "run after" rules.
- **One machine.** Tasks run on the Mac or Linux host that runs kinhin, with no scheduling across machines.
- **Not a replacement for your CI.** CI jobs still come from your forge; see [Why kinhin](why.md).

See also: [Isolation](isolation.md), [Alerts](alerts.md) and [Security](security.md).
