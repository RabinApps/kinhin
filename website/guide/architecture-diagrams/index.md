---
outline: [2, 3]
---

# Architecture diagrams

Diagrams for how kinhin runs on a Mac: the fleet control plane, the runner isolation layers, and the sandbox setup.

## The fleet

kinhin takes queued jobs from your forges and starts a runner for each one, in a macOS VM, a Linux container or a Docker
container. On a Mac, Docker needs `isolation: shared` (or `none`): the default, `strict`, [refuses it](/guide/runtimes#docker).

:::::platform-tabs
:::platform{which=mac label="macOS" sync=macos}
<!-- diagram: fleet -->
:::
:::platform{which=linux label="Linux" sync=linux}
<!-- diagram: fleet-linux -->
:::
:::platform{which=windows label="WSL" sync=wsl}
<!-- diagram: fleet-windows -->
:::
:::::

## What keeps jobs apart

By default, each job in a Tart VM or an Apple container has a kernel to itself. Docker containers all share one Linux
kernel, so less stands between those jobs.

<!-- diagram: isolation -->

## More diagrams

The detailed isolation diagrams live under [Isolation](/guide/isolation):

- [How kinhin isolates jobs](/guide/isolation/overview) — a plain-English overview of the tiers, strict mode, sandbox users and limits
- [macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) — runner users, the admin password lock, reaping, and the pf `rdr` + netgate loopback gatekeeper
- [Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) — runner users, the admin password lock, reaping, and the shared network stack
- [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) — what `sandbox setup` installs for sandboxed tasks and how a task runs as a sandbox user

For the higher-level control-plane and fleet diagrams, see [Architecture](/guide/architecture).
