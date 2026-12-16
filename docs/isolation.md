# Isolation

How kinhin isolates runners and sandbox users on macOS and Linux.

- [How kinhin isolates jobs](/guide/isolation/overview) — a plain-English overview of the tiers, strict mode, sandbox users and limits
- [macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) — runner users, the admin password lock, reaping, and the pf `rdr` + netgate loopback gatekeeper
- [Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) — runner users, the admin password lock, reaping, and the shared network stack
- [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) — what `sandbox setup` installs for sandboxed tasks and how a task runs as a sandbox user
- [Routing depth](/guide/architecture-diagrams/routing-depth) — how network traffic is routed between the host and VMs

## What is verified

The hostile-job tests aim decoy attacks at each tier. Policy and script checks run with `scripts/check.sh`; the live
ones attack only decoys, listeners and guests they make themselves.

- **Earlier in development (not repeated on the release commit):** the task sandbox (also as a sandbox user),
  `runner_sandbox`, strict Apple containers, the Docker firewall on a Linux host, and a strict Tart VM's reach to this
  Mac and to a second VM were attacked on one Mac and in VMs on it. Host routes, real forges or agents, and other
  devices on the LAN were not attacked. See [Security](security.md#known-limits).
- **Attacked live on this release (`strict_runners_per_vm`):** on macOS 26.6.2 (local `xcode` image) and Ubuntu
  (`ghcr.io/cirruslabs/ubuntu:latest`). The admin password lock, a sibling's files and processes, and clean-up of a
  finished runner held. On macOS the pf `rdr` gatekeeper was installed and probed, then attacked live: sibling TCP and
  UDP connections failed on IPv4, IPv6 and the VM address (including proxy-alias source spoofing, destination-alias and
  UDP source spoofing), while own-user loopback and admin controls passed. On Ubuntu the lock, sibling
  files/processes/IPC and clean-up held.
- **Still open (`strict_runners_per_vm`):** a runner user can see a sibling's command-line arguments; on macOS a runner
  user can restart a sibling's or the admin user's `launchctl` jobs with `launchctl kickstart`; port squatting and
  connection-table exhaustion (denial of service) and traffic to remote hosts remain shared. On both OSes shared
  temporary directories, disk, memory and the kernel are shared; on Linux the whole network stack is shared. See the
  hardening pages for details.
- **Still outstanding:** `scripts/hostile.sh` end to end on the release commit. `scripts/check.sh` and
  `scripts/tsan.sh` ran on the release commit.

## A separate macOS user

`isolation: strict` with `runtime: sandboxed` runs a task as one of a pool of hidden macOS users (`_kinhinsb1`,
`_kinhinsb2`, ...) made by `sudo "$(command -v kinhin)" sandbox setup`; `sudo ... sandbox uninstall` removes them.
See [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) and [Tasks](tasks.md).

## CI jobs on host routes

Host routes run jobs directly on this Mac and are not sandboxed; see [Security](security.md#known-limits).

## The network of a strict container

A strict Apple container (and a Docker container on a Linux host) has its own network and a firewall that leaves only
public IPv4 addresses, with public DNS (`1.1.1.1`, `1.0.0.1`). What it does not cover is listed in
[Security](security.md#known-limits).

## What strict does not change

`strict` changes the runner boundary: one runner per VM or one job per instance, Softnet for Tart VMs, no shared cache,
and no `runner_user_sudo`. See [Security](security.md#known-limits).

## Several strict runners in one VM

`strict_runners_per_vm` (1 to 8, default 1) runs several runners in one strict Tart VM as separate Unix users
(`kinhin-r1`, ...). On a macOS guest a pf `rdr` gatekeeper refuses sibling loopback and VM-address TCP/UDP after a
startup probe; on Linux the network stack stays shared. See
[macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) and
[Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) for what each layer does and what is
still open.

## Tier B the task sandbox

A task runs in a macOS Seatbelt sandbox (`srt`) with a private home, temp and working directory. With `isolation: shared`
it runs as your user; with `isolation: strict` and `runtime: sandboxed` it runs as a separate sandbox user. See
[Security](security.md#known-limits) for what the sandbox hides and what it does not.

## One job per instance has an exception

Under `strict`, an instance runs one job regardless of `vm.ephemeral`; the exception is the narrow per-forge
job-acquisition tokens described in [Security](security.md#known-limits).

## Forges strict refuses

Under `strict`, Azure DevOps and Bitbucket accounts and Gitea older than 1.24 or Forgejo older than 15 get no runners.
See [forges](forges.md).

## The isolation setting for CI jobs

`isolation:` takes `strict` (the default when unset), `shared` or `none`, fleet-wide, per project or per route.
`shared` keeps the old behaviour with a private copy of the shared cache per instance; `none` removes the checks.
