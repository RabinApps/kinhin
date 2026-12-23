---
title: VM vs container isolation for CI jobs
description: Containers share a kernel and a VM has its own. Here is when that matters for CI jobs, and how Tart VMs, Apple containers and Docker compare on a Mac.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/vm-vs-container-isolation-for-ci-jobs.html
---

# VM vs container isolation for CI jobs

Use a VM for code you do not fully trust, and for anything that needs macOS. A container is often enough for your own Linux
jobs. The difference is the kernel: ordinary containers share one, so a kernel bug can let a job out, while a VM has its own.
The Kubernetes documentation makes
[the same point](https://kubernetes.io/docs/concepts/security/multi-tenancy/#sandboxing-containers) about running untrusted code.

## The options on a Mac

| | Tart VM | Apple `container` | Docker |
| --- | --- | --- | --- |
| Runs | macOS or Linux | Linux | Linux |
| Kernel | Its own | Its own, in a small VM | Shared by all containers |
| At once | Two macOS VMs; Linux by capacity | By capacity | By capacity |

Apple's tool blurs the line: it runs
[a lightweight VM for each container](https://github.com/apple/container/blob/main/docs/technical-overview.md), so you work
with container images and still get a kernel per job.

## Choosing in kinhin

- **iOS and macOS builds:** Tart. Xcode needs macOS, and macOS does not run in a container.
- **Linux jobs:** Apple `container`, or a Tart Linux VM.
- **Docker:** your own code only. Under `isolation: strict`, the default, kinhin does not start Docker runners on a Mac.

[Choosing a Linux runtime](/guide/runtimes#choosing-a-linux-runtime) compares speed, disk and memory.

## The kernel is not the whole story

A job with its own kernel can still attack over the network. Under `strict`, a Tart VM cannot reach your local network or
other VMs, and an Apple container reaches public IPv4 addresses only. A registry or CI server on a private address is out of
reach too, unless you set `isolation: shared`.

## Limits

No option is a guarantee. kinhin's strict Tart VMs and Apple containers were attacked with a
[fixed set of tests](/guide/isolation#what-is-verified) on one Mac. They check that known ways to the host's kernel and
hypervisor are closed, and cannot rule out an unknown bug in either. The `isolation:` setting needs `v0.0.1-beta-10` or later.

<SearchNextSteps />
