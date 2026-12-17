---
title: Can you run multiple self-hosted runners on one machine?
description: Yes. Each runner takes one job at a time, so parallel jobs need several. Here is what they share, and how separate users or VMs keep them apart.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/can-you-run-multiple-self-hosted-runners-on-one-machine.html
---

# Can you run multiple self-hosted runners on one machine?

Yes. A GitHub Actions runner takes one job at a time, so to run jobs in parallel you install several runners, each in its own
folder with its own name. The catch is what they share. Runners under one user account can read each other's files and
credentials, and collide on ports, caches and the Keychain.

## Three ways to keep them apart

| Setup | What jobs still share |
| --- | --- |
| Several runners, one user | Files, processes, credentials, network |
| One Unix user per runner | Kernel, disk space, memory, temporary folders, parts of the network |
| One VM per runner | The Mac's hardware and its virtualization layer |

## How kinhin does it

By default kinhin gives each job its own VM or container, and starts as many as the Mac can hold. Apple allows
[two macOS VMs at once](/how-many-macos-vms-can-run-at-once), so for more parallel macOS jobs, put several runners in each VM:

```yaml
runners_per_vm: 2 # 1 to 8, default 1
```

Each runner then gets its own Unix user, home folder and work folder, and cannot read a sibling's credential files. Under
`isolation: strict`, the default, kinhin also blocks connections from one runner to another runner's local ports in that VM.

## What to know before you raise it

- **It is weaker than one VM per job.** A job can see a sibling's command-line arguments, leave files in shared temporary
  folders and use up CPU or memory. Keep `runners_per_vm: 1` for code you do not trust.
- **No `sudo` or `brew install`.** Put the tools your jobs need in the
  [image](/guide/runner-images#runner-users-in-shared-vms) instead.
- **Only macOS VMs share under `strict`.** Linux VMs and containers keep one runner each. So does every VM in a fleet with a
  GitHub scale set, a GitLab account or a few other forges.
- **Size the VM for all its jobs.** See [Job density](/guide/scaling#job-density).

This sharing under `strict` needs `v0.0.1-beta-10` or later. [Isolation](/guide/isolation#several-strict-runners-in-one-vm)
lists what was tested and what is still open.

<SearchNextSteps />
