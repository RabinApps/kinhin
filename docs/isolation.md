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

- **Attacked live for this release (every tier):** `scripts/hostile.sh` ran end to end on December 21 (commit 0b0cf548) on
  one Mac and in guests on it: 18 suites and 90 tests, none skipped or failed. The Tart VM suite passed on a second pass;
  on the first, a runner container left by the stopped fleet kept its clean-up waiting. It covers the task sandbox (also as a sandbox user), `runner_sandbox`, strict Apple
  containers, the Docker firewall, and a strict Tart VM's reach to this Mac and to a second VM. Docker Desktop's Linux
  VM stood in for a Linux host. Host routes, real forges or agents, and other devices on the LAN were not attacked. See
  [Security](security.md#known-limits).
- **Attacked live on December 19 (the task sandbox on a Mac, after two changes):** the sandbox suites ran again on macOS
  27.2.1, as your own user and as a sandbox user, once kinhin began to refuse POSIX shared memory and gained
  [`inspect_tls`](tasks.md#inspecting-https). Shared memory was refused under every profile and for sandbox users, a git hook
  planted by renaming `.git` did not leave its run, and with `inspect_tls: true` a request for another host was refused
  (421) while `curl`, `git clone` over HTTPS and `npm install` worked. The two tests that need a guest image were skipped,
  and `scripts/hostile.sh` was not run end to end again. `inspect_tls` was not attacked on a Linux host.
- **Attacked live on December 17 (Docker tasks):** hostile [`runtime: docker` tasks](tasks.md#docker-runs) on a Mac with
  Docker Desktop, under `shared`, and on an Ubuntu 24.04 VM running its own Docker, under `strict`. They could not load a
  kernel module, open host devices, reach the Docker socket, the host or private addresses, read another task's secrets or
  ports, or write outside the artifact folder, and cancelled or orphaned runs left no container. The Docker firewall
  tests passed on that Ubuntu VM too. A physical Linux machine was not attacked.
- **Attacked live on December 17 (sandboxed tasks on Linux):** hostile tasks in the bubblewrap sandbox on an Ubuntu 24.04
  VM. They could not read decoy keys, kinhin's files or another run's secrets, write outside the run, see or signal other
  processes, reach shared memory, message queues or keyrings of the same user, mount, make namespaces, or connect to a
  local port, a socket or an unlisted host. Nothing outlived a finished, cancelled or killed run. `srt` alone leaves shared
  memory open; kinhin closes it. The suite (`SandboxLinuxHostileLiveTests`) runs on a Linux host only, so
  `scripts/hostile.sh` does not cover it. A physical Linux machine was not attacked.
- **Attacked live on this release (several runners in one Tart VM):** on macOS 26.6.2 (local `xcode` image) and Ubuntu
  (`ghcr.io/cirruslabs/ubuntu:latest`). The admin password lock, a sibling's files and processes, and clean-up of a
  finished runner held. On macOS the pf `rdr` gatekeeper was installed and probed, then attacked live: sibling TCP and
  UDP connections failed on IPv4, IPv6 and the VM address (including proxy-alias source spoofing, destination-alias and
  UDP source spoofing), while own-user loopback and admin controls passed. On Ubuntu the lock, sibling
  files/processes/IPC and clean-up held.
- **Attacked live on December 18 (the task sandbox and `launchd`, on a Mac):** a `generic` or `node` task as your own
  user could not print a `launchd` variable, start a loaded job or disable one, as it starts
  [without a connection](#a-run-without-launchd). An `xcode` task could do all three and remove a loaded job that was
  not running, and kinhin [put back](#what-kinhin-puts-back-after-an-xcode-run) the disabled and removed job. No profile
  could load a job, set a variable, or stop or remove a running job. As a sandbox user, `xcodebuild` opened no project
  (macOS 27.2, Xcode 27.2) while SwiftPM built.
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
- **Also probed as the host-kernel and hypervisor boundary:** a `strict` container (Apple and Docker) is checked, as its
  root job, for loading a kernel module (`finit_module` returns `EPERM` without `CAP_SYS_MODULE`; Apple's container
  kernel has no module support at all), opening a host-memory
  device node (`/dev/mem`, `/dev/kmem`, `/dev/port`, `/dev/kcore`) or `/dev/kvm`, creating one with `mknod` for host
  memory or a host disk, and holding `CAP_SYS_MODULE`, `CAP_SYS_RAWIO`, `CAP_SYS_ADMIN` or `CAP_MKNOD`; a `strict` Tart VM
  (macOS and Linux) is checked for a mounted or writable host
  filesystem / Rosetta / virtiofs share, a host vsock service on `VMADDR_CID_HOST`, and nested virtualization (`/dev/kvm`
  on Linux, `kern.hv_support` on macOS). Each probe carries a positive control that proves it ran. Two surfaces cannot be
  probed from guest user space and are limits, not tests: a hypervisor memory- or disk-disclosure bug reached through a
  device node (a VM's `/dev/mem` is its own guest memory, not this Mac's), and VMware/QEMU-style backdoor I/O ports and
  `fw_cfg`, which Apple Virtualization.framework does not expose and which no user-space process can reach without a
  driver. See [Security](security.md#known-limits).
- **Still open (several runners in one Tart VM):** a runner user can see a sibling's command-line arguments; on macOS a runner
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

With the `xcode` profile, SwiftPM (`swift build`, `swift run`) works in such a run. **`xcodebuild` does not** on macOS
27.2 with Xcode 27.2: without `launchd` it opens no project, workspace or package (`does not contain an Xcode project,
workspace or package`, exit 66). Run `xcodebuild` in a VM, or under `isolation: shared` for code you trust.

## CI jobs on host routes

Host routes run jobs directly on this Mac and are not sandboxed; see [Security](security.md#known-limits). On a Linux host such a job
can also read kinhin's tokens and use Docker if your user can ([what it can reach](runtimes.md#host-mode-on-a-linux-host)).

## The network of a strict container

A strict Apple container (and a Docker container on a Linux host) has its own network and a firewall that leaves only
public IPv4 addresses, with public DNS (`1.1.1.1`, `1.0.0.1`). What it does not cover is listed in
[Security](security.md#known-limits).

## The kernel of a strict container

Kernel bugs often sit in features a CI job rarely needs, so a `strict` container's job is kept away from some of them:

| Feature | Apple container | Docker (Linux host) |
| --- | --- | --- |
| New user namespaces | off | refused by seccomp |
| `bpf()` | refused without `CAP_BPF` | refused by seccomp |
| `io_uring` | off | refused by seccomp |
| `perf_event_open`, kernel keyrings | **reachable** | refused by seccomp |

Apple `container` applies no seccomp filter, so kinhin sets kernel arguments (`user.max_user_namespaces=0`,
`kernel.unprivileged_bpf_disabled=1`, `kernel.io_uring_disabled=2`) that the job cannot change. On Docker the daemon's
seccomp profile does it. kinhin checks this inside every `strict` container before using it, and deletes one whose kernel
ignored the settings or whose Docker daemon runs with `seccomp-profile: unconfined`.

In a `strict` Apple container, tools that build their own sandbox from user namespaces as a non-root user (Chromium
without `--no-sandbox`, `bwrap`, rootless Podman) therefore fail. Use a Tart VM for those jobs, or `isolation: shared` for
code you trust.

`KernelSurfaceHostileLiveTests` makes these calls from a real container: let in under `shared`, refused under `strict`
(December 17, Apple `container` 1.7.1 and Docker Desktop). No test can show that the code a job can still reach has no
unknown bugs. A kernel exploit in a strict Apple container removes its firewall, and one under Docker reaches the host's
kernel.

## Image bakes are not strict

`kinhin image prepare` and the bakes the fleet starts run your base image, provision script and tools without the limits
`strict` puts on jobs: no firewall, and Softnet only with `tart_softnet: true`. A container bake also mounts the toolchain
cache writable. Use base images and tools you trust.

## Runtime versions

A container is only as strong as the runtime and kernel under it. kinhin does not keep Docker up to date, so
`kinhin doctor` (and the app's Diagnostics) reads the versions in use and warns about a container escape that is already
fixed upstream:

| Component | Warned about | Fixed in |
| --------- | ------------ | -------- |
| runc | [CVE-2025-31133](https://github.com/opencontainers/runc/security/advisories/GHSA-9493-h29p-rfm2), [CVE-2025-52565](https://github.com/opencontainers/runc/security/advisories/GHSA-qw9x-cqr3-wc7r), [CVE-2025-52881](https://github.com/opencontainers/runc/security/advisories/GHSA-cgrx-mc8f-2prm) | 1.2.8, 1.3.3, 1.4.0-rc.3. Older lines (1.1 and before) got no fix |
| Docker Desktop | [CVE-2025-9074](https://docs.docker.com/security/security-announcements/) | 4.44.3 |
| Docker Desktop (Docker Model Runner) | [CVE-2026-5817, CVE-2026-5843](https://docs.docker.com/security/security-announcements/) | 4.71.0 |

- These are warnings. They never make the report not ready, and `strict` still starts containers on an old runtime. A
  version kinhin cannot read is shown as unknown, without a warning.
- A runtime that only a [task](tasks.md) uses is checked too. Its warning appears under `security`, without a version row.
- The list is part of kinhin, so it knows only the escapes published before your kinhin release. No warning does not mean
  the runtime has no known problem.
- A Linux distribution can fix runc without raising its version number. The warning then says to check its security notices.
- runc's [CVE-2026-119101](https://github.com/opencontainers/runc/security/advisories/GHSA-g2c3-j8g3-7gpw) is not in the
  list: it needs a container to be checkpointed and restored, which kinhin never does.

**The kernel of Apple containers.** kinhin installs the Linux kernel that Apple's `container` recommends once, when there is
none. Neither kinhin nor an upgrade of `container` replaces it afterwards. `kinhin doctor` shows its name and how many days
ago it was installed, and warns when your `container` version recommends another one. To update it, upgrade `container`, then
run:

```bash
container system kernel set --recommended --force
```

Containers started after that boot the new kernel.

## What strict does not change

`strict` changes the runner boundary: one job per runner, Softnet for Tart VMs, no shared cache,
and no `runner_user_sudo`. See [Security](security.md#known-limits).

## Several strict runners in one VM

`isolation:` decides how runners are separated. `runners_per_vm` (1 to 8, default 1) decides how many share a VM, in every
mode. At 1, each job has a VM to itself.

Above 1, `strict` runs that many runners in each macOS Tart VM as separate Unix users (`kinhin-r1`, ...) without `sudo`.
There is no VM boundary between those jobs. A pf `rdr` gatekeeper refuses a sibling's loopback and VM-address TCP/UDP
after a startup probe, and kinhin turns off Tart's guest agent, which would run commands as `admin` for any runner user.
[macOS VM runner hardening](/guide/isolation/macOS-VM-runner-hardening) says what each layer does and what is still open.

`strict` keeps one runner per instance, whatever `runners_per_vm` says, in:

- Linux Tart VMs, because their runner users share the whole network stack
  ([Linux Tart VM runner hardening](/guide/isolation/linux-tart-runner-hardening)), and any Tart image whose system kinhin
  cannot read
- Apple containers, Docker containers and host routes
- every VM of a fleet with a GitHub scale set, GitLab, Buildkite, Azure DevOps or Bitbucket account, because those runners
  cannot share a strict VM and one number serves the whole fleet

`kinhin doctor`, `kinhin config validate`, the engine's log and the app's Runtimes page say which of these applies.

Jobs that share a strict VM cannot use `sudo` or install Homebrew packages, and `runner_user_sudo` is ignored. If a job
needs either, set `runners_per_vm: 1`.

## Tier B the task sandbox

A task runs in a macOS Seatbelt sandbox (`srt`) with a private home, temp and working directory. With `isolation: shared`
it runs as your user; with `isolation: strict` and `runtime: sandboxed` it runs as a separate sandbox user. See
[Security](security.md#known-limits) for what the sandbox hides and what it does not.

On a Mac, a run as your own user is off until an administrator allows it, because such a run can read the variables of
your other programs:

```bash
sudo "$(command -v kinhin)" sandbox allow-own-user    # refuse-own-user turns it off again
```

The app has the same switch on its Isolation page; macOS asks for an administrator's name and password. Until then a
task with `isolation: shared` and the sandbox is refused, and nothing is run. kinhin keeps the answer in a file only root
can write, not in `config.yaml`, so nothing running as you can turn it on. `kinhin sandbox status` shows it.

On a Linux host, `srt` uses bubblewrap instead, and only `isolation: shared` is accepted. A run there sees no other
process, shared memory or socket of yours ([Sandboxed runs on Linux](tasks.md#sandboxed-runs-on-linux)).

On a Mac, `launchd` does not consult the sandbox, so what a task can ask it depends on the profile:

| `profile` | `launchd`, as your own user |
| --------- | --------------------------- |
| `generic` (default) | [no connection](#a-run-without-launchd) |
| `node` | [no connection](#a-run-without-launchd) |
| `xcode` | kept: `xcodebuild` needs it |

A sandbox user's run has no connection to `launchd` under any profile ([above](#a-separate-macos-user)).

With the `xcode` profile, as your own user, a task can print your login session's services and the variables set with
`launchctl setenv`, start a LaunchAgent that is already loaded (with the agent's own program and arguments), disable or
enable your agents, kinhin's own daemon included, and remove a loaded agent that is not running. It cannot load one, set
a `launchd` variable, or stop or remove one that is running. `srt` offers no setting that closes this. Use the `xcode`
profile only for code you trust.

On a Mac, kinhin adds a rule of its own to the sandbox `srt` builds: POSIX shared memory is refused, under every profile
and for sandbox users too, so one run cannot leave a message there for another. `srt` has no setting for this, so kinhin
starts the run through a small launcher that adds the rule to the Seatbelt profile. A run that ends with exit 97 and
`kinhin: …; nothing was run` was stopped before your command started, because the launcher could not add the rule. The
app's Isolation page lists what a sandboxed task can still reach: click the info button on its banner.

### What kinhin puts back after an xcode run

An `xcode` run under your own user keeps its connection to `launchd`, so kinhin undoes what it can afterwards. Before
the run it notes which jobs of your login session are disabled and which are loaded. When the run ends, cancelled or
not, it enables what was disabled since, disables what was enabled since, and loads again a job that is gone and has a
file in `~/Library/LaunchAgents`, `/Library/LaunchAgents` or `/System/Library/LaunchAgents`. Each step is a warning in
`kinhin logs`.

This undoes; it does not prevent:

- What the task read with `launchctl print`, your `launchctl setenv` variables included, it has read.
- An agent the task started has run, and one it removed was gone until the run ended.
- A removed job without a file in those folders, such as one an app registered, is not loaded again.
- If kinhin itself dies before the run ends, or `launchd` does not answer when the run starts, nothing is put back.
- Only your login session (`gui/<uid>`) is looked at. A job removed from your background session (`user/<uid>`) is
  not loaded again; whether a task can remove one there was not tested.
- A job that is loaded again and has `RunAtLoad` runs again.
- Runs that overlap share one note of the session, taken before the first, when the same kinhin process started them.
  Two kinhin processes each take their own, so a run started by one while another's task is changing a job can put
  that change back in the wrong direction.
- A job that you, or another program, disabled, enabled or removed while the run was going is put back as well: kinhin
  cannot tell the two apart.
- A task that disables an agent and enables it again before it ends leaves nothing to see.

The live tests show an `xcode` run disabling and removing a loaded job, and kinhin enabling and loading it again.

### A run without launchd

`launchd` does not consult the sandbox, so a `generic` or `node` run under your own user starts without a connection to
it. kinhin starts the run through its own binary (`kinhin sandbox detach`), which gives up the bootstrap port, the one
way to ask `launchd` anything, before `srt` starts. It is the step a [sandbox user's run](#a-separate-macos-user) takes.
If `launchd` still answers, the run ends with exit 98 and `kinhin: the run can still reach launchd; nothing was run`.
The step is taken only when the running program is named `kinhin` or `kinhin-app`. Under another name, such as a
renamed binary or kinhin's own test runner, the run keeps its connection and is not refused; kinhin logs a warning.

Without `launchd` no program can look your account up. In such a run:

- `whoami` and `id -un` print the numeric user id, and `ls -l` shows numeric owners.
- `ssh` refuses to start (`No user exists for uid …`), so git over SSH does not work. Git over HTTPS to an allowed host
  does.
- Node's `os.userInfo()` throws, and `getpwuid` in Perl and Python finds nothing.
- `launchctl` answers nothing.

kinhin exports `USER` and `LOGNAME` for programs that fall back to them (the task's own `env:` values win). It also
writes a `~/.gitconfig` in the run's private home with your account's full name and `user@hostname` as the email, so
`git commit` works without setting an identity; a repository's own config still wins. `git init`, `clone` and `commit`,
and HTTPS through the proxy (`curl`, `npm install`, Node's `fetch`) were seen to work.

A task that needs those lookups can use a VM, or `profile: xcode` if you trust its code.

The live tests show that such a run cannot print a `launchd` variable, start a loaded job or disable one. A single
probe, not part of the tests, also found no way back to `launchd` through `launchctl` in every form, setuid programs
(`login`, `su`, `sudo`, `at`, `crontab`), `osascript`, `open`, launchd sockets or other processes' task ports. Attaching a
debugger was not tried.

## Docker tasks

`runtime: docker` is the other way to run a task without a VM. Each run gets its own container with the limits and the
firewall of a [strict container](#the-network-of-a-strict-container), in every isolation mode, and no host folder or Docker
socket. It shares a kernel: with your other Docker containers on a Mac, where `strict` refuses it, and with the host
itself on Linux, where `strict` allows it. See [Docker runs](tasks.md#docker-runs), and [how it compares with the
sandbox](tasks.md#sandbox-or-docker).

## One job per instance has an exception

Under `strict`, a runner runs one job regardless of `vm.ephemeral`; the exception is the narrow per-forge
job-acquisition tokens described in [Security](security.md#known-limits). A Bitbucket runner can also take a further step
before it is replaced, in [a fresh VM of its own](#how-strict-serves-bitbucket).

## Forges strict refuses

`strict` promises that a runner takes one job. Job code can read its runner's credential, so that promise holds only when
the credential cannot take a second job. Where nothing guarantees that, `strict` starts no runner and the jobs wait:

| Forge | Why | What to do |
| --- | --- | --- |
| Gitea older than 1.24, Forgejo older than 15, in a Tart VM or on the host ([containers serve it](#how-strict-serves-an-old-gitea-or-forgejo-server)) | The server ignores the request for a one-job runner. Its API cannot delete or disable a runner either, so the credential works even after the instance is deleted. In a VM the job can become root and read it; on the host it runs as the runner's user | Route those jobs to an Apple container pool (or Docker on a Linux host), or upgrade: these releases no longer get updates. Forgejo 11 LTS can go straight to 15 LTS |
| Bitbucket, except steps in fresh Tart VMs and Apple containers ([below](#how-strict-serves-bitbucket)) | The runner has no one-step mode, and in a container, a VM or on the Mac itself that runs it, a job can read its secret. The public OpenAPI lists `PUT /repositories/{workspace}/{repo_slug}/pipelines-config/runners/{runner_uuid}` with a `DISABLED` status and a `state.cordoned` flag, but documents no request body, and a user ticket ([BCLOUD-24202](https://jira.atlassian.com/browse/BCLOUD-24202)) says `cordoned` is read-only; kinhin has not tested it. Deleting a runner breaks the step it runs | Route those jobs to a Tart VM or an Apple container pool, or `isolation: shared` for code you trust |

Azure DevOps does not limit an agent to one job either, so there kinhin holds each job in its guest until Azure confirms
that the agent is disabled. A hostile job can then not read or run another job, but it can still **take jobs away from its
pool**, for up to 24 hours: give code you do not trust a pool of its own. This was tested live on apple/container and on
Tart macOS and Linux VMs ([how it works](forges/azuredevops.md#how-strict-serves-azure-devops)).

For Buildkite, kinhin reserves one named job through Buildkite's Stacks API and gives the agent a token for that job, never
the cluster's agent token. This ran live on apple/container and on Tart macOS and Linux VMs, and a hostile job that tries to take another job with
that token has not been run ([how it works](forges/buildkite.md#one-job-per-agent-under-strict)). See also [forges](forges.md).

### How strict serves an old Gitea or Forgejo server

Gitea before 1.24 and Forgejo before 15 keep a runner's credential valid after its job, so under `strict` kinhin keeps
that credential away from the job instead. A server whose release kinhin cannot read (`GET /api/v1/version` fails, or
answers something kinhin does not recognise) is treated as one of these until a later check reads it. This works only in a `strict` container: an Apple container pool, or Docker on
a Linux host. There the job is root but has no `CAP_SYS_PTRACE`, so it cannot read a process that has made itself
non-dumpable:

- `kinhin image prepare` builds gitea-runner from its release tag (pinned to its commit for the releases kinhin knows)
  with one added Go file that calls `prctl(PR_SET_DUMPABLE, 0)` before the runner starts. The released binary cannot be
  used, because nothing outside the process can make it non-dumpable once Docker's `no-new-privileges` is set.
- The runner is registered with `--ephemeral`, as on a newer server, and its daemon runs with `--once`, so it takes one
  job and exits.
- `.runner`, the file that holds the credential, never stays on disk: kinhin reads it after registering, hands it to the
  daemon once through a pipe at the same path, and puts an empty, locked directory there, so a daemon that tried to
  write the file back would fail.
- Before handing it over, kinhin checks that the daemon cannot be read. With an image built by an earlier kinhin it can
  be, and the instance stops before it takes a job: run `kinhin image prepare` again.
- Handing over the credential is the last thing the setup script does, so the script's own shell, which a job could read,
  has exited before the daemon has even reached the server.

Such an account's jobs wait when only Tart VMs or the host could take them, and `kinhin doctor` names it there. Each
instance leaves an offline runner behind on the server, with a credential nobody holds; the old API cannot delete it.

This was checked by hand on 2026-12-21: the bake script and the registration script kinhin generates ran against Gitea
1.23.8 in Docker with `strict`'s capabilities and `no-new-privileges`. A job running as root there could not read the
daemon's environment, memory, memory map or open files, found no `.runner` and no setup shell, and the daemon exited
after that one job. With the released gitea-runner in the same image the instance stopped before its daemon got the credential.
The non-dumpable runner was also checked in an Apple container with `strict`'s capabilities. kinhin's own end-to-end
suite has not run this yet.

### How strict serves Bitbucket

A Bitbucket runner's credential is good for more than one step, so under `strict` no guest gets it. Atlassian's runner stays
on the Mac with its credential, and each step runs in a fresh macOS or Linux Tart VM, or a fresh Apple container, that is
deleted afterwards. The guest has the usual `strict` network, and kinhin connects to a VM only with a pinned SSH host key.

All three use the same runner, helper and request checks, behind the `StepEnvironment` backend (`TartStepEnvironment` or
`AppleContainerStepEnvironment`), and each passed a live Bitbucket run: macOS Tart VMs on 2026-12-20, Linux Tart VMs and
Apple containers on 2026-12-21 (`StepPairings.liveTested`). An Apple container step mounts the step's folders at `/Volumes/My Shared Files/<name>`, runs
commands through `container exec` with a helper-only token in place of an IP, and gets the same strict container flags,
firewall and network as a strict Apple container runner ([Bitbucket Cloud](forges/bitbucket.md#apple-container-steps)).

The runner itself runs in a macOS sandbox. It cannot call Tart or SSH directly: it asks a kinhin helper, which accepts only
the few requests a step needs and picks the image and size itself. Its connections go through the same helper: the sandbox
lets it open TCP connections to one port only, where the helper relays HTTPS (`CONNECT`) to port 443 of public addresses
and refuses this Mac, private and link-local networks, CGNAT and multicast, whatever name leads there.

On a Linux host a fourth pairing is built and waits for its live run (`StepPairing.bitbucketDocker`): the runner runs
in a bubblewrap sandbox with Landlock and a network of its own, and each step runs in a fresh strict Docker container
([Bitbucket Cloud](forges/bitbucket.md#docker-steps-on-a-linux-host)). Until that run passes, `strict` refuses it
outside a debug build's trial.

Docker and host routes still need `isolation: shared` for Bitbucket. [Bitbucket Cloud](forges/bitbucket.md#how-strict-runs-a-step)
says how to set it up.

What this leaves open:

- **A runner can take more than one step.** It usually serves one and is then replaced, but it can take another before that.
  That step gets its own fresh VM or container, and kinhin refuses to start it if a folder shared with the previous one is
  still there.
- **The runner reads files the job wrote**, such as artifacts and caches. A bug in Atlassian's runner could let a job run code
  inside the runner's sandbox, where the credential is.
- **The disk limit holds for the instance, not for each step.** Every folder a step and the runner can write to is on a
  disk of the instance's own, a little smaller than `vm.disk_gb` (50 GB if unset), so a write past it fails and no more than that
  reaches the Mac's disk through them. That disk keeps the space its fullest step took until the runner stops. When the Mac
  has less free than `reserve.disk_gb` (10 GB by default), or the disk is no longer mounted, kinhin deletes the step's VM
  or container and files, and the step fails. The guest's own disk or container filesystem is not part of the limit
  ([details](forges/bitbucket.md#the-disk-limit)).
- **The runner's sandbox names a port, not an address.** macOS 26 ignores every sandbox rule about the Mac's own addresses
  (`localhost`), so the rule allows the relay's port on any host. The port is picked at random from the dynamic range
  (49152–65535) at each start, and on this Mac only the relay listens on it, on loopback. A server on another machine of your
  network that happens to listen on that port number could be reached. Every other port of this Mac and of your network
  is closed to the runner, also port 443 (checked in a macOS 26.6.2 VM and on macOS 27).
- **The relay is tested with one version of Atlassian's runner.** Runner 6.0.8 sends its OAuth, REST, media and
  websocket traffic through Java's proxy settings, and live steps ran through the relay on 2026-12-20 with nothing
  refused and no connection around it. A later runner that stops reading those settings would stay offline, not get out.
- **It relies on a mode of Atlassian's runner (`macos-tart`) that Atlassian does not document.** Atlassian has announced
  disposable macOS VMs for its runners, but as of March 2026 not released them, so this mode could change or need a paid plan.

Live-tested on 2026-12-20 ([what was tested](forges/bitbucket.md)). Hostile steps have been run against the part that
stays on the Mac (the helper, its sandbox and the step VMs) with a stand-in for Atlassian's runner
([what they try](e2e-testing.md#a-hostile-bitbucket-step-under-strict)), and one with Atlassian's runner itself: links to
a file of the Mac among a step's artifacts reached nothing of the Mac in the next step (2026-12-20).

## The isolation setting for CI jobs

`isolation:` takes `strict` (the default when unset), `shared` or `none`, fleet-wide, per project or per route.
`shared` keeps the old behaviour with a private copy of the shared cache per instance; `none` removes the checks.
