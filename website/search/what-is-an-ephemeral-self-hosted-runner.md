---
title: What is an ephemeral self-hosted runner?
description: An ephemeral runner takes one job, then unregisters. It does not clean the machine it ran on. Here is the difference, and how to get both on a Mac.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/what-is-an-ephemeral-self-hosted-runner.html
---

# What is an ephemeral self-hosted runner?

An ephemeral runner takes one job and is then removed from GitHub. That covers the registration, not the machine: files,
caches and background processes stay behind unless something wipes them. For a clean start each time, you also need a new VM
or container for each job.

## Ephemeral, just-in-time and clean are different things

- **Ephemeral:** registered with `config.sh --ephemeral`. GitHub gives it one job, then removes the registration. Wiping the
  machine is [left to your own automation](https://docs.github.com/en/actions/reference/runners/self-hosted-runners#ephemeral-runners-for-autoscaling).
- **Just-in-time (JIT):** an ephemeral runner created through the REST API. It also runs at most one job. GitHub warns that
  [reusing hardware for JIT runners](https://docs.github.com/en/actions/reference/security/secure-use#using-just-in-time-runners)
  can expose information from the environment.
- **Clean environment:** a machine with nothing on it from earlier jobs. Neither of the above gives you this.

A cleanup step in the workflow helps with leftover files, but it runs inside the job it has to clean up after.

## How kinhin does both

kinhin registers a GitHub runner with `--ephemeral`, or with a JIT configuration when you use a
[scale set](/guide/forges/github#scale-set-mode-in-kinhin). It starts each runner in a VM or container made from your base
image and deletes that VM or container afterwards. These are the defaults:

```yaml
isolation: strict
runners_per_vm: 1 # one job at a time in each VM
vm:
  ephemeral: true # delete the VM when its work is done
```

Set it up with [How to run GitHub Actions on a self-hosted Mac](/how-to-run-github-actions-on-a-self-hosted-mac).

## Limits

- A fresh VM costs a clone and a boot for each job. A [warm pool](/guide/scaling#warm-pool) hides most of that wait.
- [Host mode](/guide/runtimes#host-mode-run-jobs-directly-on-your-mac) uses an ephemeral runner too, but on your Mac itself,
  which is not reset between jobs.
- With `runners_per_vm` above 1, jobs share a VM while they run.
- The `isolation:` setting needs `v0.0.1-beta-10` or later.

[How kinhin isolates jobs](/guide/isolation/overview) explains the rest.

<SearchNextSteps />
