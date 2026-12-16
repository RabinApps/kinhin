# Sandbox setup architecture

How `sudo "$(command -v kinhin)" sandbox setup` (alias `install`) prepares the separate macOS users that
`isolation: strict` tasks with `runtime: sandboxed` run as, and how a task runs as one of them.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  admin[\"admin user on the Mac\"]

  subgraph setup[\"sudo kinhin sandbox setup\"]
    users[\"sandbox user pool\n_kinhinsb1 ... _kinhinsbN\ngroup _kinhinsb\"]
    files[\"root-owned state\n/private/var/kinhin-sandbox\nmanifest, locks, bin/kinhin\ntheir homes\")
    passwd[\"passwd lines and sudoers rule\n/private/etc/passwd\n/private/etc/sudoers.d/kinhin-sandbox\"]
    tools[\"Node, ripgrep and srt\ncopied where the users can read them\n/usr/local/bin and /usr/local/lib/node_modules\"]
  end

  subgraph run[\"one sandboxed task run\"]
    lockfile[\"holds the user's lock file\"]
    srt[\"srt / Seatbelt profile\nprivate home, temp and work\nno access to your home or Keychain\"]
    detach[\"root-owned kinhin helper\ngives up the launchd bootstrap port\"]
    task[\"task shell as _kinhinsbN\"]
  end

  admin -- runs once with sudo --> setup
  setup --> files
  setup --> passwd
  setup --> tools
  run --> lockfile
  srt --> detach
  detach --> task
  files -- owns the accounts and homes --> run
  tools -- needed by srt --> srt
```

## What `sandbox setup` installs

`sandbox setup` is the one-time macOS command that makes a pool of hidden users for sandboxed tasks:

- A pool of users named `_kinhinsb1`, `_kinhinsb2`, ... (default 2, 1 to 8 with `--users`) and group
  `_kinhinsb`. User and group ids come from the reserved range 450...499.
- A root-owned directory `/private/var/kinhin-sandbox` holding `manifest.json` (the proof of which accounts kinhin
  created), per-user lock files, a root-owned copy of the installing `kinhin` at `bin/kinhin` (used to give up
  `launchd`), and each user's home directory (mode 0700).
- Lines in `/private/etc/passwd` for the pool users, and `/private/etc/sudoers.d/kinhin-sandbox`, which lets the
  installing user run a process as one of the pool users without a password.
- Node, ripgrep and the pinned `srt` copied into `/usr/local/bin` (and `srt`'s package into
  `/usr/local/lib/node_modules/@anthropic-ai/sandbox-runtime`) as real files the sandbox users can read. A missing
  tool is reported as a warning; `kinhin sandbox status` lists what is missing.

`--dry-run` prints the exact steps without changing anything. `kinhin sandbox status` checks the pool, the sudoers
rule and the tools, and says whether tasks can run. The app shows the same state on its Isolation page and never runs
`sudo` itself.

## How a task runs as a sandbox user

With `isolation: strict` and `runtime: sandboxed`, a task runs as one of the pool users, under the task sandbox
(`srt` / Seatbelt):

- It gets its own home, temporary directory and working directory for the run; your home folder, Keychain, support
  directory and other runs' directories are denied by the sandbox profile.
- A lock file per sandbox user is held for the run, so two tasks do not share one account and `sandbox uninstall`
  refuses while a task is running.
- `SandboxDetach` drops the process's connection to `launchd` (using the root-owned `kinhin` helper), so the task
  cannot use `launchctl` agents or jobs. It keeps working through files and processes in its own sandbox.
- If the pool is missing or a tool is missing, a strict sandboxed task is refused. `isolation: shared` runs the task
  in the sandbox as your own user instead.

## Uninstall and reset

`sudo "$(command -v kinhin)" sandbox uninstall` removes only what the manifest lists and only while it is still as
`install` made it: the sudoers rule, the pool users' processes and homes, the accounts, the passwd lines, the helper
and the state directory. It leaves alone a user or group that was changed by someone else, and refuses while a task
holds a lock. `kinhin reset --scope sandbox` removes only the sandbox users; `--scope all` includes them and removes
the rest of kinhin's state too.

## What this does not do

- It does not install the guest-side `kinhin-netgate` daemon. That daemon is part of
  [strict runners per macOS VM](macOS-VM-runner-hardening.md#loopback-network), installed inside each strict Tart
  macOS guest by kinhin's registration script.
- The sandbox does not make a job already running as root safe, and the sandbox users share the kernel and shared
  temporary folders with every other user on the Mac. For untrusted CI jobs, use `runners_per_vm: 1`.
- See [Isolation](../isolation.md#what-is-verified) and [Security](../security.md#known-limits) for what the task
  sandbox was attacked with and what it still allows.
