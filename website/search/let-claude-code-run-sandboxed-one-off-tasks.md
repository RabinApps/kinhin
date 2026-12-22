---
title: Let Claude Code run sandboxed one-off tasks on your Mac
description: Tell Claude Code to run untrusted installs, tests and fetches through kinhin task run, in a VM or sandbox, instead of on your Mac. A CLAUDE.md snippet and a worked example.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/let-claude-code-run-sandboxed-one-off-tasks.html
---

# Let Claude Code run sandboxed one-off tasks on your Mac

Claude Code runs shell commands through its Bash tool, with your user's permissions. Most of the time that is what you
want. For a command you do not trust, such as an install script from a repository you just cloned, a test run against
code the agent wrote, or a fetch from an unknown host, you want a boundary. kinhin tasks give Claude Code one: each
command runs once in a fresh VM or a macOS sandbox user, and Claude Code reads the result back.

## Set the rule once in CLAUDE.md

Claude Code reads `CLAUDE.md` at the start of a session. A short rule there tells it when to use a task, and when to ask
first:

```markdown
## Running untrusted commands

- For an install script, a test run on code you have not read, or a network fetch, do not run it directly.
  Run it as a kinhin task: `kinhin task add NAME --run '...' --runtime sandboxed --network HOST`, then
  `kinhin task run NAME --json`, then `kinhin task logs NAME --json`.
- `kinhin task add` writes to `config.yaml`. Ask before adding a task.
- Never use `--isolation none`, and never pass `--secret` or `--env-secret` values into a task without asking.
- Read the run record's `status` and `exitCode` before you report a result.
```

The rule keeps two decisions with you: whether a command is run at all, and whether a task is added to the config. The
agent only does the work inside the sandbox.

## A worked example

You ask Claude Code to check whether a new library's tests pass before you add it. It runs the check as a task, not on
your Mac:

```bash
kinhin task add check-lib --run 'git clone --depth 1 https://github.com/example/lib repo && cd repo && npm ci && npm test' \
  --runtime sandboxed --network github.com --network registry.npmjs.org
kinhin task run check-lib --json
kinhin task logs check-lib --json
```

If the daemon is running, the first call only queues the run, so Claude Code waits for the outcome by checking
`kinhin task history check-lib --json`. Without the daemon, the run record printed by `task run --json` already holds the
result.

## Set up the sandbox once

The sandbox runs each task as one of a pool of hidden macOS users. You create them once, with administrator rights:

```bash
sudo "$(command -v kinhin)" sandbox setup
```

Claude Code cannot run this step for you: it needs your password. Run it yourself, then start the session.

## Choose the strongest tier the command needs

| If the command | Use | Why |
| -------------- | --- | --- |
| installs packages, runs code it did not write, or builds a stranger's repository | the default VM (no `--runtime`) | a fresh VM is deleted after the run, with none of your files or Keychain in it |
| runs a quick, known check against a few hosts | `--runtime sandboxed --network HOST` | faster, and limited to the hosts you list, but it shares your Mac's kernel |
| needs your files or your Keychain | do not sandbox it: ask first | a task cannot see your home folder, so a task is the wrong tool |

Hosts listed with `--network` are the only ones the sandbox reaches. A VM reaches the public internet and nothing on your
local network.

## What to check before you trust the result

- A run that passes shows `"status": "succeeded"` and `"exitCode": 0`. Anything else is a failure, even if the output
  looks right.
- Artifacts are copied out after the run. Read them before you act on them.
- The agent can use, or leak, any key you give it. Give a task a key with a low limit, and only the one it needs.

There is no kinhin plugin or skill that teaches Claude Code the task commands. The `CLAUDE.md` rule above is the whole
integration, and the [agent guide](/guide/agents) lists the other commands an agent can use.

<SearchNextSteps />
