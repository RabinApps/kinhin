---
outline: [2, 3]
---

# Architecture diagrams

Diagrams for how kinhin runs on a Mac: the fleet control plane, the runner isolation layers, and the sandbox setup.

The detailed isolation diagrams live under [Isolation](/guide/isolation):

- [macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) — sandbox-exec, safe ps, ulimit, launchctl block, and loopback network
- [Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) — runner users, ulimit, namespaces, and network hardening
- [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) — what `sandbox setup` installs and how the job sandbox, ulimit, and loopback network come together

For the higher-level control-plane and fleet diagrams, see [Architecture](/guide/architecture).
