# Plan: several strict runners, or sandboxed tasks, in one Linux instance

> **Status:** the plan for runners in a Tart VM was approved on 2026-12-17 and kept for later. Apple containers,
> Docker and [sandboxed tasks](#sandboxed-tasks-on-linux) were added afterwards, and two of their questions are
> [decided](#decided). [Docker tasks](#docker-tasks) (step 7) and [sandboxed tasks on a Linux
> host](../tasks.md#sandboxed-runs-on-linux) are built. Sharing one Linux instance is not, and the open decisions at the
> end are unanswered.

## Context

Under `isolation: strict`, a macOS Tart VM can hold up to 8 runners as separate guest users, but a Linux VM holds one.
The goal is the same density on Linux, without claiming more safety than the hostile suite proves. The same guest
sandbox could also run [scheduled tasks](../tasks.md), which today get a whole VM or container each on Linux.

The findings use beta-10's single `runners_per_vm` setting, which replaces `strict_runners_per_vm`. **Implement on top
of beta-10, after #280 merges.**

## Findings

1. **There is no two-VM limit on Linux.** Apple's limit counts macOS VMs only (`InstanceSlots.swift`, `macOSVMLimit =
   2`; `testLinuxGuestsAreNotHeldToTheMacOSLimit`). Strict Linux VMs already go past two, bounded by `max_runners`,
   CPU, memory and disk (50 GB assumed per Tart VM unless `disk_gb` is set). Sharing a VM therefore buys density (one
   OS's memory and disk), not permission to run more jobs.
2. **`runners_per_vm` is 1 to 8, and a deliberate gate holds Linux at 1.**
   - `StrictSharing.swift`: `strictSingleRunnerTargets` lists Linux images, Apple containers, Docker and host.
   - `FleetEngine+Isolation.swift`: `singleRunnerTargets` also holds any image Tart does not report as macOS;
     `satisfiesIsolation` retires a shared Linux guest; `stampIsolation` records the count.
   - One account on a GitHub scale set, GitLab, Buildkite, Azure DevOps or Bitbucket holds the whole fleet at 1.
3. **The stated reason is the network.** Runner users share one stack, and nftables cannot see who owns a listening
   socket. `RunnerBootstrap+StrictGuestNetwork.swift` only prints a warning on Linux.
4. **Most of the fix already exists.** `runner_sandbox` (`RunnerBootstrap+Sandbox.swift`) gives each Linux runner its
   own PID, mount and IPC namespaces, private temp directories, no capabilities, `no_new_privs`, and no Docker, D-Bus
   or SSH. But `Runtime.swift` (`RepoRoute.from`) turns it off under `strict`, and its network is still shared.
5. **The sandbox has never been attacked in a Tart VM.** `RunnerSandboxHostileLiveTests` runs in an Apple container
   with two runners and a stub Buildkite agent.

## Recommendation

For untrusted code, keep one runner per Linux VM and run more VMs. Build sharing only as an opt-in for trusted
contributors whose jobs need neither `sudo` nor Docker: both must stay off, because either one gives root in the
guest.

## Which Linux runtimes

| Runtime | Kernel | One runner per instance today | Share one instance? |
| --- | --- | --- | --- |
| Tart VM | Its own | A whole OS for each runner | **Yes**, with the design below |
| Apple `container` | Its own, in a small VM | A small VM for each runner | **Yes**, same design, with [changes](#changes-for-apple-containers) |
| Docker | Shared with every other container | No extra kernel or OS | **No.** [Run one container per runner](#docker-one-container-each) |

"Instance" below means a Tart VM or an Apple container.

## Design: `runner_sandbox` plus a network namespace

This is written for a Tart VM. The two sections after it say what differs for containers.

**Opt-in, no new key.** Share a strict Linux instance only when `runner_sandbox: true` is set and `runners_per_vm`
is 2 or more. Today strict ignores `runner_sandbox`, so fleets with only `runners_per_vm` set keep their current Linux
behaviour, `sudo` included. Limit Linux to 4 at first. Docker, host routes and unreadable images stay at 1.

1. **Network, per runner.** As root, before any runner starts:
   - Create namespace `kinhin-rN` with its own loopback and a veth pair on its own /30; start the sandbox inside it
     (`nsenter --net=… unshare …` in `kinhin_as`). Siblings' ports, `127.0.0.1` and abstract sockets are then
     separate.
   - nftables in the guest: NAT out through the VM; drop runner-to-runner forwarding, spoofed sources and everything
     aimed at the guest itself. Turn IPv6 off in the namespace. Softnet still guards the Mac and LAN.
   - Bind-mount a `resolv.conf` naming the gateway: Ubuntu's `127.0.0.53` is unreachable from the namespace.
2. **Kernel surface.** Set guest-wide, and verify: `user.max_user_namespaces=0`, `kernel.unprivileged_bpf_disabled=1`,
   `kernel.io_uring_disabled=2`, `kernel.yama.ptrace_scope` at least 1. Without the first, a job can make a user
   namespace and reach kernel code (nftables, mounts) that normally needs root. This breaks rootless Podman and
   Chrome's sandbox.
3. **Resources.** One cgroup per runner: memory, swap, process and CPU limits, divided from the VM's size.
4. **Cleanup.** Extend `reapRunnerUserScript`: kill the cgroup, then delete the namespace, veth and rules, then run
   the existing steps. Any failure deletes the VM, as today.
5. **Fail closed.** Probe every ordered pair of runners, own loopback, DNS and the cgroup before registering. If a
   tool, sysctl or probe fails, refuse the VM. Never fall back to the shared network.

### Changes for Apple containers

The container is its own small VM, so the boundary around all its runners stays as it is. Four things change:

1. **The strict firewall must learn about forwarded traffic.** `firewall/main.go` drops everything forwarded, so a
   runner in its own namespace would have no network. Its private-address blocks are only on the `output` chain, which
   forwarded traffic skips, so just allowing forwarding would open the Mac and LAN. Put the same blocks on `forward`,
   add NAT, and run the firewall's own probe from inside every runner's namespace, not only from the container.
2. **Setup needs more privilege than `strict` gives.** `strict` drops all capabilities but eight, and building the
   sandbox needs `SYS_ADMIN` and `NET_ADMIN`. Jobs would still get none, but root in the container could then remove
   the firewall. Prefer doing the setup in kinhin's init image, which already loads the firewall before the container
   starts. If that cannot work, add the two capabilities and attack the container again as root.
3. **No `nft` in the images.** The firewall program already sets rules without it, so extend that program.
4. **DNS is simpler.** Strict containers already use public resolvers, so `resolv.conf` needs no change.

Pools with `docker: true` or access-widening `flags:` stay refused under `strict`.

### Docker: one container each

Do not put several runners in one Docker container:

- **It saves little.** Containers already share a kernel and start no OS of their own, so many one-runner containers
  are already the dense setup.
- **It weakens the boundary.** The sandbox needs `SYS_ADMIN` in the container. On a Linux host that is the host's own
  kernel; on a Mac it is the one kernel that all Docker containers share. `runner_sandbox` refuses Docker for this
  reason.

So Docker stays at one runner per container, up to `max_runners`. `strict` keeps refusing it on a Mac and allowing it
on a Linux host, as today. Two later options could strengthen it: user-namespace remapping, so root in a container is
not root on the host, and a runtime such as gVisor that puts its own kernel layer in between. Both need a spike for
compatibility.

## Attacks needed before calling it safe

Add `RunnerUsersLinuxStrictHostileLiveTests` to `scripts/hostile.sh`. Run every attack **in a real Tart Linux VM and
in a strict Apple container**, with the script kinhin really generates (GitHub and Gitea paths) and **at least 3
runners**, because current tests use 2 and miss pair mistakes. Every attack needs a positive control.

| Area | Attack |
| --- | --- |
| Sibling network | TCP and UDP to a sibling's loopback, veth and VM address; IPv6; abstract sockets; forged source, raw packets, ARP; a listener on `0.0.0.0` |
| Guest network | Reach guest services through the veth gateway; change routes or rules; enter a sibling's `/run/netns` entry |
| Mac and LAN | Repeat `TartNetworkAttacks` from inside a runner namespace, since NAT adds a new path through Softnet |
| Sandbox escape | User namespaces, `setns`, mounts, `/proc/1/root`, cgroup writes, inherited file descriptors, setuid programs |
| Guest services | Connect to every reachable Unix socket; D-Bus, `systemd-run`, cron, `at`, SSH back in, guest agent over vsock |
| Now open, must close | Sibling command lines, IPC listing and planting, `/tmp`, `/var/tmp` and `/dev/shm` planting, loopback port |
| Apple container | From a runner's namespace: reach the gateway, Mac, LAN and a second container; remove the firewall; reach `vminitd` over vsock; write `core_pattern` |
| Root | Existing `su`, `sudo`, `ptrace`, `/proc/PID/mem` and Docker attacks, rerun inside the sandbox |
| Starvation | Fork bomb, memory, CPU, disk and inode fill, connection-table flood; the sibling must finish its job |
| Cleanup | Reap while forking; leave listeners, namespaces, cgroups and kernel keyrings; siblings keep their network |
| Setup failure | Missing `nft`, refused sysctl, failed probe, daemon restart mid-job: no runner may register |

Change each matching `OPEN:` assertion in the same commit as the fix and its docs.

## What would still be open

- **One shared kernel.** A kernel exploit reaches every job in the instance, and passing attacks cannot rule one out.
  More runners means more jobs exposed.
- **Disk.** There is no per-user quota, so one job can fill the disk. A fixed-size disk per runner would be a later
  step.
- **Shared IP, bandwidth and connection table.** Limits reduce flooding; they do not remove it.
- **Compatibility.** No `sudo`, `apt-get`, Docker, `container:` or `services:` jobs.
- **Accounts.** One unsupported forge account still holds the fleet at 1.

So the claim stays "separate sandboxed users, no VM boundary", never "as safe as one VM per job".

## Sandboxed tasks on Linux

### What exists

- **On a Mac, a Linux task gets its own instance per run:** a fresh Tart VM, or an Apple `container`, which is also a
  small VM with its own kernel (`VMTaskExecutor`). Both are deleted afterwards.
- **`runtime: sandboxed` runs on the host itself**, through `srt`: Seatbelt on a Mac, as you or as a sandbox user, and
  [bubblewrap on a Linux host](../tasks.md#sandboxed-runs-on-linux), as you. The Linux side needed none of the sharing
  work below, and it enforces `network:`.
- **On a Linux host** (preview), Tart and Apple `container` are missing, because both need a Mac. The isolated tasks are
  Docker and sandboxed ones.

### Recommended order for tasks

1. **Docker tasks, one fresh container per run.** This needs none of the sharing work and gives Linux hosts their
   first isolated tasks. See below.
2. **A pool of ready, single-use containers**, if measured start times are too slow. It hides the start time and keeps
   one instance per run.
3. **A shared instance**, only if 1 and 2 are still too slow or too large. Its gain is faster starts (expected, not
   measured), not a stronger boundary: `runtime: container` already gives each task its own kernel.

### Docker tasks

**Built** ([how they work](../tasks.md#docker-runs)), as [decided](#decided), as a Docker guest in `VMTaskExecutor`. The
rules it was built to:

- **Same rule as runners.** On a Linux host, `strict` and `shared` can use it. On a Mac, `strict` refuses it, because
  all Docker containers share one VM; `shared` allows it when the task names `runtime: docker`.
- **Always hardened**, under `shared` too: dropped capabilities, `no-new-privileges`, process limit and firewall. The
  Docker socket and host folders are never mounted.
- **Clean up after a crash.** `sweepLeftovers` removes Docker containers too.
- **Attack it on a Linux host first.** Done on 2026-12-17 in an Ubuntu 24.04 VM with its own Docker, under `strict`:
  `DockerTaskHostileLiveTests` and the Docker tests in `GuestFirewallLiveTests` passed. Not done on a physical machine.
- **Default on a Linux host:** keep requiring `runtime: docker` by name. A `strict` task with no `runtime:` means a
  VM, and must not silently become a container on the host's kernel.

### A shared instance, if it is built

One instance for tasks only: an Apple container first, since it is smaller, or a Tart VM. Never Docker, for the
reasons above. Each run is one sandbox in it, with the same namespaces, network rules, kernel settings, cgroup and
clean-up as a runner. What differs:

1. **Never in a runner's instance.** Tasks carry Keychain secrets, and CI jobs run code a forge hands over. The two
   must not share a kernel, so the task instance keeps the `kinhintask-` prefix, which the fleet does not adopt.
2. **Explicit opt-in.** `strict` promises a fresh instance per run, and a shared one does not. Add a new `runtime:`
   value (`linux-sandbox` as a working name) that is never a default, and is never chosen when another tier cannot
   start. `strict` with `runtime: sandboxed` is the precedent: a separate user on a shared kernel, only when spelled
   out.
3. **A new user per run.** Take a new uid each time and never reuse one in the same instance. The run's user, home,
   namespaces, network and cgroup go when it ends. If clean-up fails, the instance takes no more runs and is deleted
   once its others end.
4. **A short-lived instance.** A runner's instance ends with its jobs, but this one would outlive many runs, so a
   kernel break in one run would reach later ones. Delete it when idle, after a fixed number of runs, and at a maximum
   age.
5. **Secrets stay on stdin.** `kinhin_as` passes forwarded variables as `env` arguments, which `ps` shows. The script,
   `env:` and secrets must instead reach the sandbox on stdin and be set inside it, as `VMTaskExecution.script` does
   today.
6. **Artifacts are read as the run's user**, in a fresh sandbox, after the run's processes are gone and before its
   home is deleted. Reading them as root would follow links the task planted. Reuse `VMTaskExecution.collect`, which
   checks every name.
7. **One instance, several kinhin processes.** The daemon and `kinhin task run` both start tasks. Each run takes a
   lock on one slot of it, as `SandboxUserSlot` does for sandbox users. It counts as one instance in `InstanceLedger`,
   and the sweep must not delete it while any run holds a slot.

**Later: `network:` allow-lists.** A VM or container refuses a task with `network:` today, because it cannot enforce
one. A namespace per run could: block all egress except a proxy outside the sandbox that checks host names. That would
be the first Linux guest to support `network:` (the sandbox on a Linux host already does). It needs its own design
and attacks (DNS, direct IP addresses, names that resolve to private addresses), so the first version keeps refusing
`network:`.

### Extra attacks for tasks

For a shared instance, run every attack in the runner table with at least 3 tasks at once, plus the table below. For
Docker tasks, run the existing strict container attacks, and the Artifacts, Lifecycle and Wrong tier rows.

| Area | Attack |
| --- | --- |
| Secrets | Read another run's secret files, `env: true` values and script from `ps`, `/proc`, temp files and the SSH session that delivers them |
| Later runs | Leave files, processes, schedules, shared memory, keyrings and listeners; the next run must find none, under a new uid |
| Artifacts | Links to another run's files, files swapped while they are read, hostile names, output past the size limit |
| Lifecycle | Cancel, time out and kill kinhin mid-run; a second process starts a run while the sweep deletes the instance |
| Separation | A CI job and a task must never be placed in the same instance |
| Wrong tier | With the instance unavailable or a probe failing, the run must fail, not start in another tier |

### Linux hosts

Docker tasks are the first step there. A container shares the host's kernel, so a kernel exploit reaches the host, its
home folders and kinhin's token file; the docs must say so. Running tasks directly on the host, without a container,
is a separate project: it would need root to create users and namespaces. `srt` has a Linux backend and is the first
thing to evaluate for it.

## Measure first

Compare four one-runner Linux VMs (4 CPUs and 4 GB each) with one four-runner VM (8 CPUs and 16 GB), both cloned from
`ghcr.io/cirruslabs/ubuntu:latest`. Give each runner the same workload: hold 512 MB of random memory, write a 500 MB
random file and read `/usr`. Run at least three rounds of each, alternating the order. Record, idle and under load:

- guest memory in use (`MemTotal` minus `MemAvailable`);
- the memory footprint of each VM's process on the Mac (`footprint -p`, with the process found from its open
  `disk.img`);
- each clone's private disk bytes (`getattrlist` with `ATTR_CMNEXT_PRIVATESIZE`), since clones share the base image;
- boot time.

Repeat the comparison with Apple containers: four one-runner containers against one four-runner container, at the same
sizes. Also run four one-runner Docker containers, as the reference for what separate containers cost on one kernel.

For tasks, time a trivial task (`true`) from start to result, 20 times each: in a fresh Linux Tart VM, a fresh Apple
`container`, a fresh Docker container, and a hand-made sandbox in a running instance. Record the memory of each with
four tasks running at once.

Stop the fleet first, and do not run it beside `scripts/hostile.sh`, whose Tart tests skip while another VM is up.

## Order of work

Docker tasks (step 7) depended on nothing else here and were done first.

1. **Spike (go or no-go).** By hand, in `ghcr.io/cirruslabs/ubuntu:latest` and in an Apple container: check that veth,
   NAT, cgroup v2 and the sysctls work, that DNS works through Softnet, that setup can run from the init image, and
   that real GitHub and Gitea jobs run in the sandbox.
2. **Sandbox tests with 3 runners** under `shared`, in both. They have never run in Tart. Fix what they find.
3. **Network namespace, firewall, sysctls, cgroups and cleanup**, still under `shared`, with the attacks above.
4. **Open the strict gate** for Tart VMs and Apple containers. Both are built together, but each opens only once the
   full hostile suite passes for it with nothing skipped.
5. **Docs, doctor and app text.** App changes start in `design/kinhin-app.fig`.
6. **Shared task instance**, only after step 4 and only if the measurements justify it; `network:` later.
7. **Docker tasks**, with their attacks, docs and app text. Done.

## Critical files (paths on beta-10)

- Gate: `Sources/KinhinKit/Config/StrictSharing.swift`, `Fleet/FleetEngine/FleetEngine+Isolation.swift`
  (`satisfiesIsolation` must also require `record.sandbox`), `Fleet/ScalePlan+Density.swift`, `Runtimes/Runtime.swift`
- Guest: `Images/RunnerBootstrap/RunnerBootstrap+Sandbox.swift`, `+StrictGuestNetwork.swift`, `+StrictGuest.swift`,
  `+RunnerUserPrelude.swift`; `Runtimes/TartRuntime.swift`
- Tasks: `Tasks/TaskExecutor.swift` (routing), a new executor beside `Tasks/VMTaskExecutor.swift`,
  `Tasks/VMTaskExecution.swift`, `Tasks/TaskDefinition.swift`, `Tasks/ConfigLoader+Tasks.swift`,
  `Runtimes/InstanceSlots.swift`
- Containers: `Runtimes/LinuxContainerCLI.swift`, `AppleContainerRuntime.swift`, `DockerRuntime.swift`,
  `ContainerHardening.swift`, `StrictRefusal.swift`, `Runtimes/GuestFirewall/`, `firewall/main.go`
- Reuse: `StrictContainerHostileLiveTests.swift`, `GuestFirewallLiveTests.swift`, `RunnerUserAttacks.swift`,
  `TartNetworkAttacks.swift`, `RunnerSandboxHostileLiveTests.swift`
- Docs: `docs/isolation.md`, `docs/isolation/linux-tart-runner-hardening.md`, `docs/security.md`, `docs/scaling.md`,
  `docs/tasks.md`

## Verification

- Script and engine unit tests: gate on and off, unreadable image, mixed macOS and Linux fleet, retiring old VMs.
- `scripts/hostile.sh` with nothing skipped, then a real fleet with `runners_per_vm: 3` and simultaneous jobs.
- `scripts/check.sh`, `scripts/website-check.sh`, and `scripts/tsan.sh` if engine shared state changes.

## Decided

- **Docker tasks are allowed, if the attacks on a Linux host pass.** They passed. `strict` may use them on a Linux host, as it
  does for runners. On a Mac, `strict` still refuses Docker.
- **Docker tasks are an addition, not a replacement.** `runtime: sandboxed` works on a Mac and on
  a Linux host. Only a shared instance for tasks (step 6) is still a plan.
- **Tart VMs and Apple containers both get sharing.** Neither waits for the other.

## Open decisions

1. **Is density worth it?** Recommended: [measure first](#measure-first). If the saving is small, stop there.
2. **No `sudo` or Docker in shared Linux instances.** Acceptable for your jobs? If not, this design does not help
   them.
3. **Opt-in through `runner_sandbox: true`** (recommended), or have `runners_per_vm` alone turn it on? The latter
   would remove `sudo` from existing users' Linux jobs on upgrade.
4. **First limit for Linux:** 4 (recommended), or 8 to match macOS?
5. **Disk filling:** document it (recommended for a first version), or require a disk per runner before release?
6. **Do tasks need a shared instance?** Recommended: no, unless one container per run measures too slow or too large.
7. **How should a task ask for it?** A new `runtime:` value under `strict` (recommended), or only under `shared`, so
   that `strict` always means one kernel per run? The second is stricter, but `env: true` secrets need `strict` today.
