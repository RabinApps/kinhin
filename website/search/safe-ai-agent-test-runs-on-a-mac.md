---
title: Safe test runs for AI agents on a Mac: VM, sandbox or neither
description: When an AI coding agent runs a test, install or fetch on your Mac, pick a fresh VM, a sandbox user or no isolation. A decision table for kinhin task run, with what each one blocks.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/safe-ai-agent-test-runs-on-a-mac.html
---

# Safe test runs for AI agents on a Mac: VM, sandbox or neither

An AI coding agent runs your tests, installs packages and fetches URLs, usually as your user. Each of those can run code
the agent wrote, or code a package ships, and that code runs with your files, your Keychain and your SSH keys in reach.
kinhin's `task run` moves that work into a boundary. This page decides which boundary.

## The decision

Start from the top. Stop at the first row that fits:

| The command | Run it as | Why |
| ----------- | --------- | --- |
| Installs packages, runs a test suite from code that was not reviewed, or builds a repository you cloned | **A fresh VM** (default): `kinhin task run NAME` with no `--runtime` | Each run gets a new VM, deleted afterwards. None of your files, Keychain or SSH keys are inside it. |
| A short, known check that talks to a few hosts | **A sandbox user**: `--runtime sandboxed --network HOST` | Faster to start. The task reaches only the hosts you list, and runs under a separate macOS user. |
| Needs your files, your Keychain or your SSH agent | **Nothing in kinhin**: ask the person first | A task cannot see your home folder, so routing it through a task is the wrong fix. |
| Anything the agent wrote, run with `--isolation none` | **Never** | `none` runs directly on your Mac, as you, with no isolation. |

## What each one blocks

| | Fresh VM | Sandbox user | `none` |
| - | -------- | ------------ | ------ |
| Your home folder and files | blocked (not in the guest) | blocked for the sandbox user's own home, and for your home folder | open |
| Your Keychain | blocked | blocked | open |
| The public internet | open | only the listed hosts | open |
| Your local network | blocked | blocked by the host list | open |
| Kernel and temporary folders | separate, in the guest | shared with your Mac | shared |
| Needs | Tart, Softnet and `kinhin image prepare` | `sudo "$(command -v kinhin)" sandbox setup` once | nothing |

A VM is the stronger boundary: it has its own kernel. The sandbox is faster and lighter, but it shares your Mac's kernel,
so a bug in the kernel crosses it. The [isolation page](/guide/isolation) has the detail, and what each tier was tested
against.

## Commands for each row

```bash
# A fresh VM: the default. Needs Tart and Softnet, and an image.
kinhin task add vet-package --run 'npm ci && npm test'
kinhin task run vet-package --json

# A sandbox user: quick checks against listed hosts. Needs sandbox setup, once.
kinhin task add ping-api --runtime sandboxed --network api.example.com \
  --run 'curl -fsS https://api.example.com/health'
kinhin task run ping-api --json
```

Both add an entry to `config.yaml`, so an agent should ask before it runs `task add`. Check the result with
`kinhin task logs NAME --json` when a run fails.

## Two rules that hold for every row

- **A run is only as safe as what you give it.** A key, token or secret that reaches the task can be used or leaked by the
  code it runs. Use a key with a low limit, and one key per task.
- **A task that fails is not a task that passed.** Read the run record's `status` and `exitCode`. Treat `timedOut` and
  `cancelled` as failures too.

Read the [tasks guide](/guide/tasks) for every option, and the [security page](/guide/security) for the limits that
apply to all tiers. For the agent side of this, see
[how to run AI coding agent commands in a sandbox](/how-to-run-ai-coding-agent-commands-in-a-sandbox).

<SearchNextSteps />
