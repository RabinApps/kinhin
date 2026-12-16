---
outline: [2, 3]
---

# Architecture diagrams

Diagrams for how kinhin runs on a Mac: the fleet control plane, the runner isolation layers, and the sandbox setup.

The detailed isolation diagrams live under [Isolation](/guide/isolation):

- [How kinhin isolates jobs](/guide/isolation/overview) — a plain-English overview of the tiers, strict mode, sandbox users and limits
- [macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) — runner users, the admin password lock, reaping, and the pf `rdr` + netgate loopback gatekeeper
- [Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) — runner users, the admin password lock, reaping, and the shared network stack
- [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) — what `sandbox setup` installs for sandboxed tasks and how a task runs as a sandbox user

For the higher-level control-plane and fleet diagrams, see [Architecture](/guide/architecture).
