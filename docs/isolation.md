# Isolation

How kinhin isolates runners and sandbox users on macOS and Linux.

- [macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) — sandbox-exec, safe ps, ulimit, launchctl block, and loopback network
- [Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) — runner users, ulimit, namespaces, and network hardening
- [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) — what `sandbox setup` installs and how the job sandbox, ulimit, and loopback network come together
- [Routing depth](/guide/architecture-diagrams/routing-depth) — how network traffic is routed between the host and VMs

## What is verified

See the macOS and Linux hardening pages for verified isolation layers.

## A separate macOS user

Each runner gets its own macOS user account with restricted permissions.

## CI jobs on host routes

How CI job traffic is routed on the host.

## The network of a strict container

Network isolation for strict-mode containers.

## What strict does not change

Limits of strict isolation mode.

## Several strict runners in one VM

Running multiple strict runners in a single VM.

## Tier B the task sandbox

Task-level sandboxing for CI jobs.

## One job per instance has an exception

Exception case for single-job instances.

## Forges strict refuses

How forges handle strict isolation refusal.

## The isolation setting for CI jobs

Configuration for isolation in CI jobs.
