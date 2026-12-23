---
title: Safe AI agent test runs on macOS or Linux
description: When an AI coding agent runs a test, install or fetch on your machine, pick the isolation that fits a Mac or a Linux host. A decision table for kinhin task run and what each option blocks.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/safe-ai-agent-test-runs-on-macos-or-linux.html
---

# Safe AI agent test runs on macOS or Linux

An AI coding agent runs your tests, installs packages and fetches URLs, usually as your user. Each of those can run code
the agent wrote, or code a package ships, with your files and credentials in reach. kinhin's `task run` moves that work
into an isolated place. The place depends on the host: a Mac has VMs, and a Linux host has none. This page decides which
one to use.

## The decision

Start from the top. Stop at the first row that fits:

| The command | On a Mac | On a Linux host | Why |
| ----------- | -------- | --------------- | --- |
| Installs packages, runs a test suite from code that was not reviewed, or builds a repository you cloned | **A fresh VM** (default, no `--runtime`) | **A Docker container**: `--runtime docker` | A Mac VM is deleted afterwards, with its own kernel. A Docker container has no host folder, but shares the host's kernel. |
| A short, known check that talks to a few hosts | **A sandbox user**: `--runtime sandboxed --network HOST` | **The bubblewrap sandbox**: `--runtime sandboxed --isolation shared --network HOST` | Reaches only the hosts you list. The Mac sandbox runs under a separate user; the Linux one runs as yours. |
| Needs your files, your credentials or your SSH agent | **Nothing in kinhin**: ask the person first | **Nothing in kinhin**: ask the person first | A task cannot see your home folder, so routing it through a task is the wrong fix. |
| Anything the agent wrote, run with `--isolation none` | **Never** | **Never** | `none` runs directly on the host, as you, with no isolation. |

Linux has no VM tier. The strongest choice there is Docker for untrusted code, and the sandbox when the host list matters.

## What each one blocks

| | Mac: fresh VM | Mac: sandbox user | Linux: Docker | Linux: bubblewrap sandbox |
| - | ------------- | ----------------- | ------------- | ------------------------- |
| Your home folder | blocked (not in the guest) | blocked | blocked (no host folder mounted) | blocked (home folders hidden) |
| Your Keychain or credentials | blocked | blocked | not mounted | not mounted |
| The public internet | open | only the listed hosts | any public IPv4 address | only the listed hosts |
| Your local network | blocked | blocked by the host list | blocked by the firewall | blocked by the host list |
| Kernel | its own | shared with your Mac | shared with the Linux host | shared with the Linux host |
| Needs | Tart, Softnet and `kinhin image prepare` | `sudo "$(command -v kinhin)" sandbox setup`, once | Docker | bubblewrap, socat, ripgrep and Node.js 22.12 or later |

Only the Mac VM has its own kernel, so only it is protected from a kernel exploit in the task. The other three share one
with the host, which makes them weaker against that class of attack. The
[isolation page](/guide/isolation) has the detail, and what each tier was tested against.

## Commands for each row

On a Mac:

```bash
# A fresh VM: the default. Needs Tart and Softnet, and an image.
kinhin task add vet-package --run 'npm ci && npm test'
kinhin task run vet-package --json

# A sandbox user: quick checks against listed hosts. Needs sandbox setup, once.
kinhin task add ping-api --runtime sandboxed --network api.example.com \
  --run 'curl -fsS https://api.example.com/health'
kinhin task run ping-api --json
```

On a Linux host:

```bash
# A Docker container: the default for untrusted code. Needs Docker.
kinhin task add vet-package --runtime docker --run 'npm ci && npm test'
kinhin task run vet-package --json

# The bubblewrap sandbox: quick checks against listed hosts.
kinhin task add ping-api --runtime sandboxed --isolation shared --network api.example.com \
  --run 'curl -fsS https://api.example.com/health'
kinhin task run ping-api --json
```

Each `task add` writes an entry to `config.yaml`, so an agent should ask before it runs `task add`. Check a failed run
with `kinhin task logs NAME --json`.

## Two rules that hold for every row

- **A run is only as safe as what you give it.** A key, token or secret that reaches the task can be used or leaked by the
  code it runs. Use a key with a low limit, and one key per task.
- **A task that fails is not a task that passed.** Read the run record's `status` and `exitCode`. Treat `timedOut` and
  `cancelled` as failures too.

Read the [tasks guide](/guide/tasks) for every option, including the Linux sandbox setup and the Docker limits, and the
[security page](/guide/security) for the limits that apply to all tiers. For the agent side of this, see
[how to run AI coding agent commands in a sandbox](/how-to-run-ai-coding-agent-commands-in-a-sandbox).

<SearchNextSteps />
