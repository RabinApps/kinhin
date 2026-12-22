---
title: How to run AI coding agent commands in a sandbox on a Mac
description: Give an AI coding agent a one-off sandbox with kinhin task run. The agent adds a task, runs it in a fresh VM or sandbox user, and reads the result as JSON.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/how-to-run-ai-coding-agent-commands-in-a-sandbox.html
---

# How to run AI coding agent commands in a sandbox on a Mac

A coding agent such as Claude Code, Codex or Cursor runs shell commands on your Mac with your permissions. Some of those
commands should never touch your files, Keychain or SSH keys: installing a package the agent has not vetted, running a
test suite from a repository you just cloned, or fetching a page. kinhin gives the agent a one-off place to run them.

The pattern is one task per command. The agent defines the task once, runs it, and reads the result from the run record.

## The three commands an agent needs

```bash
kinhin task add probe-deps --run 'npm ci && npm test' --runtime sandboxed --network registry.npmjs.org
kinhin task run probe-deps --json
kinhin task logs probe-deps --json
```

- `task add` writes an entry to `config.yaml`. Without `--cron` or `--every` the task is ad hoc: it runs only when asked.
- `task run --json` runs it once and prints the run record: its `id`, `status` (`succeeded`, `failed`, `timedOut`,
  `cancelled`), `exitCode`, `attempts` and `artifacts`.
- `task logs --json` returns the output of the latest run, so the agent can read what failed.

`task run` exits 0 when the run succeeded and 1 otherwise, so a shell step can branch on it.

## Two ways `task run` behaves

Read this before you script it. The result depends on whether the daemon is running:

- **With the daemon** (`kinhin daemon install`), `task run --json` only queues the run and prints
  `{"queued": ..., "task": ...}`. It returns at once with exit 0, and the run happens later. The agent must poll
  `kinhin task logs NAME --json` or `kinhin task history NAME --json` to see the outcome.
- **Without the daemon**, the run happens in the command's own process. `--json` prints the finished record, and the exit
  code is the result.

An agent that expects the outcome from the first call should check which of the two it got.

## Where the command runs

Choose the isolation the command needs. The default is the strongest:

| Task setting | The command runs in | Use it for |
| ------------ | ------------------- | ---------- |
| default (no `--runtime`) | a fresh Tart VM, deleted afterwards | untrusted code and installs; needs [Tart and Softnet](/guide/runtimes#isolating-runner-vms-from-each-other) and `kinhin image prepare` |
| `--runtime sandboxed --network HOST` | a macOS sandbox user, reaching only the listed hosts | quick, scripted checks; needs `sudo "$(command -v kinhin)" sandbox setup` once |
| `--isolation none` | directly on your Mac, as you | never for agent-written code |

A task with `--network` cannot run in a VM or container, because those cannot enforce a host list. kinhin refuses the run
rather than falling back to a weaker tier.

## Get the output back

Name the files the agent should keep with `--artifact`. They are copied out after the run, and the record lists them:

```bash
kinhin task add lint-report --run 'npm run lint -- -f json > lint.json' --artifact lint.json
kinhin task run lint-report --json
```

Artifacts are capped at 1,000 files and 256 MiB. Read them before you act on them, and never run `git` in a folder a
sandboxed task has touched.

## What neither one stops

- **Misuse of what you hand over.** An agent can use, or leak, any API key it is given. Give it a key with a low limit.
- **Harm through allowed hosts.** In a VM, the whole public internet is reachable. In the sandbox, only the hosts you list.
- **Kernel bugs, in the sandbox.** A sandboxed task shares your Mac's kernel and temporary folders.

The [sandbox guide](/how-to-sandbox-an-ai-agent-on-a-mac) covers the same boundaries for a single script. The
[isolation page](/guide/isolation#what-is-verified) says what has been attacked, and how.

## Status

Tasks ship in `v0.0.1-beta-10`. kinhin has no agent integration for tasks: the agent calls the CLI from a shell, and the
image must already have the tools the command needs.

<SearchNextSteps />
