---
title: How to sandbox an AI agent or script on a Mac
description: Run an AI agent or a script you do not trust in a throwaway VM, or in a macOS sandbox under a separate user. What each one blocks and leaves open.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/how-to-sandbox-an-ai-agent-on-a-mac.html
---

# How to sandbox an AI agent or script on a Mac

Run it in a VM you throw away afterwards, or in a macOS sandbox under a separate user account. The VM is the stronger
boundary. The sandbox has nothing to boot and can limit which hosts the program reaches. kinhin tasks can do either, for any
command that runs without asking questions.

## In a throwaway VM

This is the default, and needs [Tart and Softnet](/guide/runtimes#isolating-runner-vms-from-each-other). The VM has none of
your files, Keychain or SSH keys, and it is deleted after the run:

```bash
kinhin image prepare
kinhin task add try-script \
  --run 'git clone --depth 1 https://github.com/you/repo && cd repo && ./script.sh'
kinhin task run try-script
```

The VM can reach the public internet, but not your local network. To keep a result, name the file with `--artifact`.

## In a sandbox on your Mac

Create the separate users once, then list the hosts the task may reach:

```bash
sudo "$(command -v kinhin)" sandbox setup
kinhin task add fetch --runtime sandboxed --network api.example.com \
  --run 'curl -fsS https://api.example.com/report'
kinhin task run fetch
```

The task runs under macOS's built-in sandbox with its own home folder, and cannot read yours. Add `--cron` to either kind to
run it on a [schedule](/guide/tasks).

## What neither one stops

- **Misuse of what you hand over.** An agent can use, or leak, any API key you give it. Use a key with a low limit.
- **Harm through allowed hosts.** In a VM that is the whole public internet.
- **In the sandbox, a kernel bug.** It shares your Mac's kernel, shared temporary folders and files that any user can read.
- **Files you bring back.** Read them first, and never run `git` in a folder a sandboxed task has touched.

## Status

Tasks need `v0.0.1-beta-10` or later. The VM and the sandbox were attacked with
[decoy tests](/guide/isolation#what-is-verified), not with a real AI agent, and kinhin has no agent-specific setup: the image
must have the tools your command needs.

<SearchNextSteps />
