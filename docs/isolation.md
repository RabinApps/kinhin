# Isolation

How kinhin isolates runners and sandbox users on macOS and Linux.

- [How kinhin isolates jobs](/guide/isolation/overview) — a plain-English overview of the tiers, strict mode, sandbox users and limits
- [macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) — runner users, the admin password lock, the guest agent, reaping, and the pf `rdr` + netgate loopback gatekeeper
- [Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening) — runner users, the admin password lock, reaping, and the shared network stack
- [Sandbox setup architecture](/guide/isolation/sandbox-setup-architecture) — what `sandbox setup` installs for sandboxed tasks and how a task runs as a sandbox user
- [Routing depth](/guide/architecture-diagrams/routing-depth) — how network traffic is routed between the host and VMs

## What is verified

The hostile-job tests aim decoy attacks at each tier. Policy and script checks run with `scripts/check.sh`; the live
ones attack only decoys, listeners and guests they make themselves.

- **Attacked live for this release (every tier):** `scripts/hostile.sh` ran end to end on December 16 (commit 147ee4e6) on
  one Mac and in guests on it, and no suite skipped or failed. Code has changed since, so it runs again before the release
  is tagged. It covers the task sandbox (also as a sandbox user), `runner_sandbox`, strict Apple
  containers, the Docker firewall, and a strict Tart VM's reach to this Mac and to a second VM. Docker Desktop's Linux
  VM stood in for a Linux host. Host routes, real forges or agents, and other devices on the LAN were not attacked. See
  [Security](security.md#known-limits).
- **Attacked live on this release (`strict_runners_per_vm`):** on macOS 26.6.2 (local `xcode` image) and Ubuntu
  (`ghcr.io/cirruslabs/ubuntu:latest`). The admin password lock, a sibling's files and processes, and clean-up of a
  finished runner held. On macOS the pf `rdr` gatekeeper was installed and probed, then attacked live: sibling TCP and
  UDP connections failed on IPv4, IPv6 and the VM address (including proxy-alias source spoofing, destination-alias and
  UDP source spoofing), while own-user loopback and admin controls passed. On Ubuntu the lock, sibling
  files/processes/IPC and clean-up held.
- **Also attacked live, as root in a `strict` Tart VM, and held:** IPv4 multicast and broadcast, and packets and ARP
  messages with a forged IP or MAC address, on macOS and Ubuntu. The same scripts reached this Mac from a VM on Tart's
  ordinary network, except frames with a forged Ethernet source, which that network drops too.
- **Found by later live tests and fixed before this release:**
  - In a macOS guest with several runners, a runner user could connect to Tart's guest agent over the VM's own vsock
    address, and the agent answered. The agent runs commands as `admin`, who has passwordless `sudo`, so this went round
    the password lock. Running a command through it was not attempted. kinhin now
    [turns the agent off](/guide/isolation/macOS-VM-runner-hardening#guest-agent) in these VMs. An Ubuntu guest refused
    the connection.
  - Clean-up of a finished runner on macOS left System V shared memory, queues and semaphores, and files inside locked
    folders (`chflags uchg`) in shared places. Both are now removed.
  - A file that a task with the `xcode` profile locked in its sandbox user's temporary folder survived clean-up, and the
    next task could read it. It is now unlocked and deleted, and the sandbox user is not used if anything remains.
- **Also attacked live, as a runner user, and held:** on macOS, debugger access (`task_for_pid`) to a sibling's process
  and reading or removing a sibling's shared memory; on Ubuntu, `ptrace`, `/proc/PID/mem`, `systemctl`, `systemd-run`,
  `loginctl` and `pkexec`. After clean-up, the whole guest was searched for files with the finished user's id, on both
  systems, and none were left.
- **Still open (`strict_runners_per_vm`):** a runner user can see a sibling's command-line arguments; on macOS a runner
  user can restart a sibling's or the admin user's `launchctl` jobs with `launchctl kickstart`; port squatting and
  connection-table exhaustion (denial of service) and traffic to remote hosts remain shared. On both OSes shared
  temporary directories, disk, memory and the kernel are shared; on Linux the whole network stack is shared. See the
  hardening pages for details.

## A separate macOS user

`isolation: strict` with `runtime: sandboxed` runs a task as one of a pool of hidden macOS users (`_kinhinsb1`,
`_kinhinsb2`, ...) made by `sudo "$(command -v kinhin)" sandbox setup`; `sudo ... sandbox uninstall` removes them.
Before and after each run, kinhin removes what is in the sandbox user's home and temporary folders, locked files
included, and does not use that sandbox user if anything is left in its home or temporary folder.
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
startup probe; on Linux the network stack stays shared. In a macOS guest kinhin also turns off Tart's guest agent, which
would run commands as `admin` for any runner user. See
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
