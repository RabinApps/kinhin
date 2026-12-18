# Sandbox setup architecture

How `sudo "$(command -v kinhin)" sandbox setup` (alias `install`) prepares the separate macOS users that
`isolation: strict` tasks with `runtime: sandboxed` run as, and how a task runs as one of them.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  %% kinhin: view=flat title="Sandbox setup, then one task run"
  admin["Admin user on the Mac"]

  subgraph setup["sudo kinhin sandbox setup, run once"]
    users["Sandbox user pool<br>_kinhinsb1 ... _kinhinsbN"]
    state["Manifest and helper<br>owned by root"]
    homes["Home folders<br>each owned by its sandbox user"]
    rule["Login rules<br>passwd lines, sudoers rule"]
    tools["Tools in /usr/local<br>Node, ripgrep, srt"]
  end

  subgraph run["one sandboxed task run"]
    lock["Lock file<br>held by your kinhin"]
    detach["Detach helper<br>runs as _kinhinsbN, gives up launchd"]
    srt["srt / Seatbelt profile<br>no access to your home or Keychain"]
    task["Task script"]
  end

  admin -- runs with sudo --> setup
  setup -- prepares --> run
  lock --> detach
  detach --> srt
  srt --> task
  rule -- allows --> detach
  tools -- provides --> srt
  %% kinhin: setup role=kinhin
  %% kinhin: run role=host
  %% kinhin: admin role=host icon=user
  %% kinhin: users role=host icon=user
  %% kinhin: state role=host icon=file
  %% kinhin: homes role=host icon=folder
  %% kinhin: rule role=host icon=key
  %% kinhin: tools role=host icon=box
  %% kinhin: lock role=kinhin icon=lock
  %% kinhin: detach role=kinhin icon=shield
  %% kinhin: srt role=host icon=shield
  %% kinhin: task role=host icon=terminal
```

## What `sandbox setup` installs

`sandbox setup` is the one-time macOS command that makes a pool of hidden users for sandboxed tasks:

- A pool of users named `_kinhinsb1`, `_kinhinsb2`, ... (default 2, 1 to 8 with `--users`) and group
  `_kinhinsb`. User and group ids come from the reserved range 450...499.
- A root-owned directory `/private/var/kinhin-sandbox` holding `manifest.json` (the proof of which accounts kinhin
  created), a root-owned copy of the installing `kinhin` at `bin/kinhin` (used to give up `launchd`), a lock file per
  user (owned by the installing user), and each user's home directory (owned by that user, mode 0700).
- Lines in `/private/etc/passwd` for the pool users, and `/private/etc/sudoers.d/kinhin-sandbox`, which lets the
  installing user run a process as one of the pool users without a password.
- Node, ripgrep and the pinned `srt` copied into `/usr/local/bin` (and `srt`'s package into
  `/usr/local/lib/node_modules/@anthropic-ai/sandbox-runtime`) as real files the sandbox users can read. A missing
  tool is reported as a warning; `kinhin sandbox status` lists what is missing.

`--dry-run` prints the exact steps without changing anything. `kinhin sandbox status` checks the pool, the sudoers
rule and the tools, and says whether tasks can run. The app shows the same state on its Isolation page and never runs
`sudo` itself.

## Running it again

Run `sandbox setup` again on a Mac that already has the setup and it updates it in place: the group and users are kept,
and only what is missing or changed is written. The tools are kept as they are when they are intact (not links, not
writable by other users, and `srt` at the pinned version), and the output says so. That skips the full check of the
`srt` package and its libraries, which copies them again from a source outside the install folder. Add `--verify` to
run that check. Every run still refuses a link where a program goes and never writes through one.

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
  temporary folders with every other user on the Mac. For untrusted CI jobs, keep
  `runners_per_vm: 1` (the default).
- See [Isolation](../isolation.md#what-is-verified) and [Security](../security.md#known-limits) for what the task
  sandbox was attacked with and what it still allows.
