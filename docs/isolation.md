# Isolation

How strongly kinhin separates one job or task from another and from your Mac: what `isolation:` does, what each tier protects, and what it does not.

[← Back to README](../README.md) · [Security](security.md) · [Tasks](tasks.md) · [Runtimes](runtimes.md)

> **New in `v0.0.1-beta-10`.** The `isolation:` setting and the task sandbox are not in `v0.0.1-beta-9` or earlier.
> A hostile-job test suite tries some attacks, and some of them succeed. It does not cover every
> tier, so read each "protects" below together with [what is verified](#what-is-verified).

## The three tiers

| Tier | Boundary | What it shares | Use it for |
| ---- | -------- | -------------- | ---------- |
| **A. VM** | A Tart VM (macOS or Linux) or an Apple `container` microVM | A read-only base image | Code you do not trust |
| **B. Sandbox** | A macOS Seatbelt sandbox around one task, with private HOME, temp and working directories | The kernel, your user account and everything the policy does not deny | Tasks and scripts you mostly trust. Tasks only, not CI jobs |
| **B, separate user** | The same sandbox, run as a [sandbox user](#a-separate-macos-user) of its own | The kernel and what any user of this Mac can read | Strict tasks without a VM slot |
| **C. None** | The user that runs kinhin | Everything | Code you fully trust |

## The `isolation:` setting for CI jobs

`isolation:` takes `strict`, `shared` or `none`, for the whole fleet, per `projects:` entry or per `runtimes.routes`
entry. **Left unset, it is `strict`**, for every runner VM and container, whatever the job's origin. That changes what
earlier releases did:

| | `strict` (default) | `shared` | `none` |
| --- | --- | --- | --- |
| Runners per VM | 1, or `strict_runners_per_vm` ([weaker](#several-strict-runners-in-one-vm)) | `runners_per_vm` | `runners_per_vm` |
| Jobs per instance | 1, whatever `vm.ephemeral` says ([exception](#one-job-per-instance-has-an-exception)) | as configured | as configured |
| Tart Softnet | required; the VM does not boot without it, and reaches only DNS and DHCP on this Mac | `tart_softnet` | `tart_softnet` |
| Shared toolchain cache | not mounted | a private copy per instance; writes are discarded | the cache itself, writable |
| `runner_user_sudo` | ignored | applies | applies |
| Linux containers | capabilities dropped to a short list; Docker also sets `no-new-privileges` | runtime defaults | runtime defaults |
| Linux container network | a [firewall](#the-network-of-a-strict-container): the public internet only | the runtime's network | the runtime's network |
| Docker build cache volume (`build_cache`) | not used on Apple containers | used | used |

**Before you upgrade,** [install Softnet](runtimes.md#isolating-runner-vms-from-each-other) if you run Tart VMs, or set
`isolation: shared`. `shared` at the top level of `config.yaml` restores the old behaviour, with one difference: the
shared cache is now a read-only seed, and each instance writes to its own copy.

```yaml
isolation: shared   # fleet-wide; applies to every job, fork PRs included
```

A forge hands a job to any runner with matching labels, so kinhin builds each instance for the strictest job it could be
given, not for the job that caused it. That has two consequences:

- For an account scoped to one repository, that repository's `projects:` or route setting applies.
- For an account covering many repositories (an organisation, group or pool), any override can tighten it and none can
  loosen it. Only the top-level `isolation:` can.
- A GitLab account is always treated that way, whatever its `scope:`, because a path such as `acme/platform` may be a
  subgroup holding many projects. A `projects:` or route setting can tighten it; only the top-level `isolation:` loosens
  it.

A `runtimes.routes` entry that sets `isolation:` must name one repository: routes match exactly, so a pattern with `*`
is refused. Use a `projects:` entry for `owner/*`.

The strictest account also sets the runners per VM for the whole fleet. When a config edit makes an existing instance too
weak, kinhin deletes it once it is idle. That covers the mode, and also turning on `tart_softnet` or `runner_sandbox`,
or turning off `runner_user_sudo` for guests with several runners. An instance kinhin has no record of these for (built
by an older version) counts as built without them.

### One job per instance has an exception

Under `strict`, a credential a job can read must be unable to take another job:

- **GitHub** runners are single-use.
- **GitLab** runner tokens are revoked before the job starts. Jobs that use `run:` (CI/CD steps) fail.
- **Gitea and Forgejo** runners register as ephemeral. Gitea 1.24+ and Forgejo 15+ give such a runner one job and remove
  it when the job ends. Older servers ignore the request, so `strict` refuses them (below).
- **Buildkite** runners get a
  [job acquisition token](https://buildkite.com/docs/agent/self-hosted/job-acquisition-tokens) that registers one agent
  for one job; the cluster agent token stays on your Mac ([details](forges/buildkite.md#one-job-per-agent-under-strict)).
  Not yet verified against Buildkite itself.
- **Azure DevOps and Bitbucket** have no credential that is good for one job only, so `strict` refuses them (below).

### Forges `strict` refuses

An Azure DevOps agent keeps a credential on disk that its job can read and that can receive more jobs. kinhin can
disable an agent once it sees it running its job and delete it when the job ends, but that only narrows the window: a
job that ends before a poll sees it can hand the agent one more job, so `strict` refuses Azure DevOps instead. A
Bitbucket runner's OAuth secret is a process argument, visible to its job ([#199](https://github.com/RabinApps/kinhin/issues/199)),
and the runner takes further steps. A Gitea server older than 1.24 or a
Forgejo server older than 15 leaves a runner's credential valid after its job, and after its instance is deleted: a job
reads it from the runner process and can use it from anywhere. kinhin reads the server's release
(`GET /api/v1/version`), and stops a registration the server did not make ephemeral. Under `strict` (the default), kinhin
starts no runner for such an account: its jobs wait, idle instances it had are deleted, and `kinhin doctor` and
`kinhin status` name the account. Nothing fails: the jobs stay queued until you change `isolation:` or move them. Busy
instances finish their job first.

To keep using one, set `isolation: shared` (or upgrade the Gitea or Forgejo server). The account can say so itself, so
the rest of the fleet stays `strict`:

```yaml
accounts:
  - name: ado
    forge: azuredevops
    scope: Default            # the pool
    instance: https://dev.azure.com/acme
    isolation: shared         # this account's runners only
```

The app sets it on the Isolation page, under Accounts. An account's `isolation:` replaces the fleet's for that account's runners. A `projects:` or route entry that names a
repository still wins for a `workspace/repo` account, and a `strict` project or route entry tightens a pool or workspace
account (they cover many repositories). It is your statement that everything that account runs is code you trust: a
job there can keep its runner's credential and take other jobs of the same pool or workspace, not jobs of other
accounts. Pointing the account at another scope or server in the app drops a `shared` or `none` setting, because that
trust was about the old one.

- **A Bitbucket `workspace/repo` account** serves one repository, so a `projects:` or route setting for it works too.
- **A Bitbucket workspace or an Azure DevOps pool** covers many repositories: set the account's `isolation: shared`,
  or the top-level `isolation:` to `shared` (or `none`).

### What `strict` does not change

- **The job's rights inside the guest.** With one runner per VM (and with several, as [separate users](#several-strict-runners-in-one-vm) that have no sudo), the job runs as the image's own user (`admin`, with
  passwordless sudo in the stock Tart images; `root` in a container). `strict` relies on the VM or container boundary.
- **Some setups start nothing under `strict`:** an Azure DevOps or Bitbucket account, or one on an older Gitea or
  Forgejo server ([above](#forges-strict-refuses)), a `container` pool with `docker: true` or with `flags:` that widen
  access (`--ssh`, `--publish-socket`, `--publish`, `--cap-add`, `--kernel`, `--kernel-arg`, `--init-image`,
  `--network`, `--runtime`, `--virtualization`, `--env-file`, `--masked-path NONE`, `--read-only-path NONE`, `--volume`, `--mount`
  other than tmpfs), and the Docker runtime on macOS. `kinhin doctor` names each such entry. Each Apple container gets
  its own network (`kinhin-net-…`), removed with it, and its own [firewall](#the-network-of-a-strict-container).
- **Docker runtimes** (Docker Desktop, OrbStack, Colima) still share one Linux kernel.
- **Host routes** (`runtime: host`) are [not sandboxed](#ci-jobs-on-host-routes).

### Several `strict` runners in one VM

`strict` puts one job in one VM, so a hostile job has only its own guest to attack. That halves the concurrent macOS
jobs Apple's two-VM limit allows. `strict_runners_per_vm` trades part of the boundary for them:

```yaml
isolation: strict            # or unset
strict_runners_per_vm: 2     # 1 (the default) to 8
```

**macOS and Linux differ.** On a macOS guest kinhin installs pf `rdr` rules on `lo0` and a root gatekeeper daemon on
two loopback aliases (`127.0.0.254` and `fd6b:696e:6869:6e00::1`, port 45999). Local TCP and UDP connections (IPv4 and
IPv6, to loopback or the guest's VM addresses) are redirected to the gatekeeper, which looks up the original
destination and the owners of both sockets, then closes the TCP connection or drops the UDP datagram when a runner
user reaches a socket another runner user owns. Own-user loopback and admin or system traffic pass. Before any runner
starts, a probe checks own-user loopback, admin traffic both ways, and sibling denial over TCP and UDP on IPv4, IPv6
and the VM address; if the probe fails, the guest is not used ([measured live](#what-is-verified)). This stops local
cross-runner connections, not port squatting or connection-table exhaustion (a runner binding a port a sibling wants or
filling the shared relay can deny service) or traffic to remote hosts. A Linux guest has no equivalent rule (nftables cannot see a listener's owner), so its network stack is
fully shared.

Each runner of the VM is its own guest user (`kinhin-r1`, `kinhin-r2`, …), takes one job and is never reused. **There is
no VM boundary between those jobs, only a Unix user boundary.** It is off unless you set it, and `kinhin doctor` warns
while it is on. It applies to Tart VMs (macOS and Linux) and to GitHub runners (not scale sets), Gitea and Forgejo.
One account on any other forge holds every `strict` VM to one runner, and `kinhin doctor` names it. Apple containers
stay at one. `runners_per_vm` plays no part under `strict`. Everything else `strict` does still applies: Softnet,
no shared cache, no sudo for runner users, one job per runner.

What kinhin does for the users:

- Before any runner starts, it replaces the password of the guest's own user (`admin`) with a random one that is kept
  nowhere. That user has passwordless `sudo`, and the stock Tart images give it a known password, so otherwise any
  runner user could `su admin` and be root. If the password cannot be replaced and checked, the VM is not used. The
  same lock applies to every Tart guest with several runners, under `shared` and `none` as well (`runners_per_vm`
  above 1), and not to a single-runner guest, whose job runs as `admin`. With `runner_user_sudo: true` the runner
  users are root anyway, so the lock changes nothing there; it is applied all the same. kinhin reaches the guest by
  SSH key and the guest agent, never by password, so the lock does not affect it.
- When a runner's job is over and its siblings are still at work, kinhin kills every process of its user, removes the
  files it owns in the shared temporary directories, and deletes the account and its home. This waits for a fresh
  answer from the forge that the runner is gone, never the few-second cached list. If the user cannot be removed
  cleanly, the VM is deleted, siblings' jobs included. When the last runner is done the VM goes, as for any `strict` VM.
- There is no refill: a finished runner's slot stays empty until the VM is deleted. With 2 VMs and
  `strict_runners_per_vm: 2`, up to 4 jobs run at once if they arrive together; jobs that arrive one by one do not fill a
  second slot after the first runner is gone.
- Lowering `strict_runners_per_vm` deletes idle instances built with more runners, once the forge confirms them idle.

What a job in one of these VMs can still do to the job beside it:

| Reachable | |
| --- | --- |
| The other user's files, credentials, keychain, processes' environment, signals | No: Unix permissions. Attacked live on macOS 26.6.2 and Ubuntu with no leak found ([what is verified](#what-is-verified)) |
| The other user's process arguments | **Yes, on both.** On Linux `/proc` is not mounted with `hidepid`, so `/proc/<pid>/cmdline` and `ps` show every user's command lines (`/proc/<pid>/environ` is owner-only). On macOS `ps` lists every user's arguments too (seen live), while the environment of another user's process stays hidden. Keep secrets out of arguments |
| The loopback and VM network | **Partly, on macOS; fully on Linux.** On macOS, pf `rdr` sends local TCP and UDP traffic (IPv4 and IPv6, loopback or the VM address) to a root gatekeeper daemon that closes or drops a runner user's connection to a socket another runner user owns; own-user loopback and admin or system traffic pass. It does not stop a runner binding a port a sibling wants or exhausting the shared connection table (denial of service), or separate traffic to remote hosts. On Linux no per-user rule can express this (nftables cannot see a listener's owner), so the stack is fully shared, and a job can take the other's ports and flood it |
| `/tmp`, `/private/var/tmp` and other shared directories | **Yes.** It can plant files there and read what the other leaves world-readable |
| Disk, memory, CPU and the process table | **Yes.** Nothing is limited per user: one job can starve the other (on the macOS guest one user may hold 1333 of the 2000 processes, so a fork bomb can stop the other job from starting processes) |
| `launchd` | **Yes, partly.** Runner users keep `launchd` (builds need it), unlike the [sandbox users](#a-separate-macos-user). Seen live on macOS: `launchctl kickstart -k` as one runner user restarts (kills) a job of the other runner's domain (its pasteboard server) and of the admin user's (Dock, Finder, `cfprefsd`). `launchctl print` and `bootout` on another user's domain are refused. It is a way to disturb the other job, not to read it |
| The kernel | **Yes.** A privilege-escalation bug in macOS or Linux gives root in the VM: the other job's secrets (`GITHUB_TOKEN`, repository secrets) and every job that VM still takes. In a one-runner VM such a bug gains nothing |

Use it for your own repositories and trusted contributors. Keep one runner per VM for code you do not trust.

## The network of a `strict` container

A `strict` Linux container (Apple `container`, or Docker on a Linux host) reaches **public IPv4 addresses and nothing
else**. nftables rules in its network namespace:

- refuse all IPv6, every private, link-local, shared (100.64.0.0/10, Tailscale), multicast and reserved range, and the
  networks the host itself is on, whatever range they use;
- refuse IPv4 options (a source route would get round the list);
- drop every connection opened from outside, by this machine, the LAN or another container.

The container resolves names through `1.1.1.1` and `1.0.0.1`, not through your router or this machine.

**So a forge, registry, package mirror, cache or proxy on your LAN, this Mac or a VPN is out of reach, and internal DNS
names do not resolve.** A runner for a self-hosted forge on a private address needs `isolation: shared`. Under `strict`
no runner starts for an account whose `instance` is a private address or a local name, and `kinhin doctor` names it.

The job has no `NET_ADMIN` or `NET_RAW`, so root in the container cannot change the rules. Before anything runs in the
container, kinhin connects from inside it to the gateway and to this machine's addresses. Unless every attempt is
refused by the rules, the container is removed and the start fails.

**How it is built.** kinhin carries the source of a small Go program ([`firewall/`](../firewall/main.go), using
`github.com/google/nftables`) and builds it on first use, with `container build` or `docker build`:

- **Apple `container`:** an init image, passed as `--init-image`, that loads the rules before any network interface
  exists and then starts `vminitd`. It wraps the `vminit` image your `container` release already uses, so a new release
  means a new build.
- **Docker:** a helper image. A short-lived container with `NET_ADMIN` joins the job container's network namespace,
  loads the rules and exits.

The Go toolchain image is pinned by digest and the modules by `go.sum`. The first build needs the internet and downloads
about 75 MB (the toolchain image) and 4 MB of modules; on a Mac, `container`'s builder starts if it is not running.
The built image is kept (`kinhin-firewall-init` or `kinhin-firewall` in the image list).

**Limits:**

- The host's addresses are read when a container starts. A public address it gets later is not blocked. Every address
  but `127.0.0.0/8` counts, one on the loopback interface included: a Linux host answers on it.
- Not covered: a public address that leads back into your network (your router's WAN address with port forwarding),
  and public-range addresses reached through a VPN's routes rather than a network this machine is on.
- A container with `runner_sandbox: true` also has `SYS_ADMIN`, for kinhin to build the sandbox. The job runs without
  capabilities, but a job that broke out of that sandbox to root could probably undo the rules. Not attacked.
- Public DNS is not configurable. A network that blocks it leaves a `strict` container without name resolution.

## Tier A: a VM or microVM

Tart VMs run on Apple's Virtualization framework with their own kernel, and `container` runs each container in its own
lightweight VM. CI jobs use this by default, and so do [tasks](tasks.md#where-a-task-runs).

**Protects against:**

- Reading or writing another instance's files, processes and `/tmp`: they are in different guests.
- Changing the base image, so the next job starts clean.
- Reading your home folder, Keychain and `~/.ssh`: the guest has none of them.

**Does not protect against:**

- **The LAN and this Mac, outside `strict`.** Softnet is required for `strict` Tart VMs, which are also cut off from
  multicast and from every port on this Mac except DNS and DHCP. Softnet alone (`tart_softnet: true` under `shared` or
  `none`) leaves the Mac's ports reachable through the gateway. `strict` Apple containers have a
  [firewall](#the-network-of-a-strict-container); `shared` and `none` containers reach your LAN and this Mac.
- **Registration material in the guest.** A job can read the token its own runner registered with
  ([known limits](security.md#known-limits)).
- **A hypervisor or kernel-level escape.** The boundary is only as strong as the Virtualization framework.

Apple's license allows only two macOS VMs at a time on a Mac ([why this matters](why.md#why-the-usual-workarounds-fall-short)).

## Tier B: the task sandbox

A [task](tasks.md) runs as a process on your Mac under Anthropic's
[sandbox-runtime](https://github.com/anthropic-experimental/sandbox-runtime) (`srt`), which generates a Seatbelt profile.
Each run gets a private directory, deleted afterwards, and an environment holding only locale and terminal variables plus
the task's own `env`; its `secrets` are [files](tasks.md#secrets) in that directory. Under `isolation: shared` it runs as
your own user; `isolation: strict` with `runtime: sandboxed` runs it as a [separate one](#a-separate-macos-user).

| `profile` | Writable beyond the run's own directory | Network |
| --------- | --------------------------------------- | ------- |
| `generic` (default) | nothing | only the task's `network:` hosts |
| `node` | nothing | adds the npm registry |
| `xcode` | the temp directory of the user the task runs as | only the task's `network:` hosts |

A run reads the system and its own directory, but nothing under `/Users`, `/Volumes`, `/private/tmp`, `/private/var/tmp`
or `/private/var/folders` apart from the tools it runs from there (`node`, ripgrep, `srt` and toolchains on the `PATH`) and
the paths the task's [`allow_read:`](tasks.md#defining-a-task) names. `allow_read:` cannot open a home folder, `~/.ssh`,
the Keychains or kinhin's support directory. SwiftPM's and `xcodebuild`'s caches are inside the run, so each run
resolves and builds from nothing.

**What it stops:**

- Writing outside the paths above.
- Reading your home folder, other volumes and shared temp folders, `~/.ssh`, the Keychain files, kinhin's support
  directory and other runs' directories, also through links, copies or renames.
- Reaching hosts that are not allowed, loopback ports the task did not list, local sockets, or listening on a port.
- Signalling other processes, loading, submitting, stopping or removing launchd jobs, setting launchd variables,
  opening apps, reading or writing preferences, and reaching the clipboard, Spotlight or the `container` service.
- A command that plainly needs the iOS Simulator or Keychain code signing is refused before it runs.
- Reading the environment of `kinhin`, its daemon and the app. Programs they start are not covered.
- Processes left behind, a child in its own session included: kinhin ends every process still in a run's sandbox when the
  run ends, or at the next sweep if kinhin died. A process that keeps forking was caught in the tests, but macOS gives no
  way to end such a chain in one step, so this is not guaranteed. What survives stays in the sandbox.

**What it does not stop:**

- **Reading what is outside those folders,** such as `/Applications`, `/opt`, `/etc` and `/usr/local`, plus whatever
  you name in `allow_read:`. With any allowed host, a task can send what it reads there.
- **Reading other processes (as your own user).** A task can list your processes and read their arguments and environment variables.
  System binaries such as `/bin/sh` hide their variables; `node`, Python and Homebrew tools do not. So it can read
  another task's `env` while such a tool runs, and tokens your own programs inherited. A task's `secrets` are
  [files](tasks.md#secrets) in its own run directory, which other runs cannot read, unless the task's own script puts
  a value into a variable or an argument. Do not run code you do not trust in the sandbox next to a process holding a
  secret that way.
- **Asking your launchd session (as your own user).** `launchd` does not consult the sandbox for every request. A task
  can print your login session's services and the variables set with `launchctl setenv`, start a LaunchAgent that is
  already loaded (with the agent's own program and arguments), and disable or enable your agents, kinhin's own daemon
  included. A disabled agent stays disabled after the run. It cannot load, stop or remove one. `srt` offers no setting
  that closes this.
- **The service on an allowed port.** A loopback entry names its port (`localhost:3000`) and opens that one only, to
  clients that use the sandbox's proxy. It sets `NO_PROXY` for loopback, so tell such a client otherwise (`curl --noproxy ''`,
  or unset `NO_PROXY`), and use the same name or address as the entry. An allowed name that resolves to a private (LAN)
  address is also dialed.
- **The `xcode` profile reads and writes your temp directory (as your own user),** which your apps and other `xcode`
  tasks share. Xcode needs it. Use that profile only for code you trust.
- **The kernel is shared,** CPU, memory and disk are not limited, and it is not isolation from other local processes.

**git** works in the sandbox, including `git clone` and `git commit`. Writing hooks is denied, but a task can get around
that by renaming a `.git` directory inside its `work/` directory. Treat any repository a task has touched as hostile: do
not run git in it from outside the sandbox. Collected artifacts leave out everything named `.git`, on every tier, but
other files of a task's choosing can still steer a tool run over them.

`srt` is a beta research preview, so kinhin accepts one exact version (0.0.83). `sandbox-exec`, which it uses, is marked
deprecated by Apple. kinhin's settings were checked on Apple Silicon with macOS 27 only.

### A separate macOS user

A task that Seatbelt confines but that runs as you can still read the environment and arguments of your other processes.
Only another user, or a VM, stops that. `isolation: strict` with `runtime: sandboxed` therefore runs the task under `srt`
as a user of its own, and is refused until you have installed those users once:

```sh
sudo "$(command -v kinhin)" sandbox install --dry-run   # what it would do; needs no sudo
sudo "$(command -v kinhin)" sandbox setup               # the tools, then two users; --users N for up to 8
kinhin sandbox status                                   # also part of `kinhin doctor`
sudo "$(command -v kinhin)" sandbox uninstall
```

`setup` and `install` are the same command. Run as root, it first looks for Node, ripgrep and `srt` (on `PATH` and in
the usual Homebrew and user-level npm locations, which `sudo` drops) and copies each into `/usr/local` as real files,
because the sandbox users cannot read your home folder; if it cannot, it warns and goes on, and `kinhin sandbox status`
says what is missing. `install --dry-run` copies nothing. `setup`, `install` and `uninstall` run as root, so they run the
`kinhin` binary you give `sudo`, which your own user may be able to change. No other kinhin code runs as root. The users
part creates:

- a group `_kinhinsb` and hidden users `_kinhinsb1`, `_kinhinsb2`, …, not in `staff`, with no password, no login shell
  and so no login keychain, with ids between 450 and 499;
- `/private/var/kinhin-sandbox`: a root-owned record of what it made, one home per user (mode 0700) and one lock file per
  user that only you can open;
- `/private/etc/sudoers.d/kinhin-sandbox`, checked with `visudo` before it is put in place. It lets you, and only you,
  run one command per sandbox user as root without a password, spelled out in full with no wildcard:
  `/bin/launchctl asuser <uid> /usr/bin/sudo -n -H -u <user> /bin/bash --noprofile --norc -s`. That moves to the sandbox
  user's own `launchd` domain, which only root can do, and leaves root for that user before the shell reads anything;
- `/private/var/kinhin-sandbox/bin/kinhin`, a root-owned copy of the `kinhin` you installed with, which a run uses to
  give up `launchd` (below);
- one line per sandbox user in `/etc/passwd`, so its name can still be looked up without `launchd`. Every other line
  is kept.

**A sandbox user's run has no connection to `launchd`.** `launchd` lets every local user start another user's loaded
job by its name, and no sandbox rule can forbid that. So before the task starts, the run gives up its bootstrap port,
the one way to ask `launchd` anything, and nothing it starts can get one back. If `launchd` still answers, the run is
refused. What goes with it:

- macOS services that are reached through `launchd` answer nothing: preferences, Launch Services, the pasteboard,
  the system's certificate check (which the sandbox already blocked) and the like. Programs that carry their own
  certificates, such as `git` and Node, work as before.
- `launchctl` and `open` do not work.
- With the `xcode` profile, `xcodebuild` builds and tests with its device lookup switched off, and the run may also
  write to `/private/tmp/TemporaryDirectory.*`, where Swift's linker step then works. Two `xcode` runs going at once
  could pass each other files there; they are removed with the run's user.

If the sandbox users were installed before this, `kinhin sandbox status` says so: run `install` again.

It refuses to go on if a user, group or rule of those names exists that kinhin did not create, and `uninstall` removes
only what is still as `install` made it. The rule is put in place only if `sudo visudo -c` accepts your whole sudo
configuration with it, so another file in `sudoers.d` with the wrong mode stops the install at its last step: fix that
file and run `install` again.

The sandbox users cannot read your home folder, so **Node, ripgrep and `srt` must be installed system-wide**, in
`/usr/local` or `/opt/homebrew`. One under your home (nvm, mise, fnm, `n`, a Homebrew in `~`) is not used, and neither is
an Xcode kept there. `allow_read:` and local repositories under your home do not work for these tasks either: use
`isolation: shared`, or keep the files somewhere every user can read.

Each run takes one user, so no more tasks of this kind run at once than there are users. The script, variables and
secrets reach the user on stdin, never as arguments, and artifacts come back the way they do from a VM. Before and after
every run kinhin ends all of the user's processes and removes its files; a user that cannot be cleaned is not used, and
what a killed kinhin left is cleaned at the daemon's next sweep.

Limits of this tier:

- The kernel is shared, and whatever every user of the Mac can read is readable, subject to the sandbox's own rules.
- Any program running as you can use the sudoers rule to run a shell as a sandbox user. That user has no rights of its
  own, but such a program can read what a running task holds.

## CI jobs on host routes

`runtime: host` runs a job as your user, and **host jobs are never sandboxed**:

- With no `isolation:` set (or `shared`), the job runs unsandboxed, and `kinhin doctor` warns and lists what a sandbox
  would block. The sandbox is intended to become the default in a later release.
- With `isolation: strict` on the project or fleet, kinhin refuses to start the host runner.
- `isolation: none` on the route says you accept it.

kinhin also refuses a host route unless every account is scoped to a single repository.

## Choosing

- Code you do not trust: leave `isolation:` unset (or `strict`), use Tart VMs, keep `share_cache` off, and read
  [Open-source projects](open-source.md) first.
- Your own CI, where you want several runners per VM or a warm toolchain cache: `isolation: shared`.
- Your own scheduled scripts: a VM if you have a slot free, otherwise the sandbox (`strict` with a sandbox user, or
  `shared` as yourself).
- Work that needs your real home folder or signing identities: `none`, knowingly.

`kinhin doctor` and the app report the posture ([Security](security.md#check-your-settings-with-doctor)). `kinhin task
list` shows where each task runs, and the app also lists the tasks that run with `isolation: none`; `kinhin doctor` does
not.

## What is verified

The hostile-job tests aim decoy attacks at each tier. The checks of generated policies and scripts run with
`scripts/check.sh`; the live ones attack only decoys, listeners and guests that they make themselves.

| Tier | Attacked live (macOS 27, Apple Silicon) | Succeeds today |
| --- | --- | --- |
| Task sandbox (`srt` 0.0.83) | Decoy SSH key, unlisted home files, support directory, sibling run and its secret files, Keychain item; writes outside the run and to shared caches; detached processes; signals; launchd, `open`, preferences; loopback ports, Unix sockets, other hosts, another run's proxy; git hooks; `/var/tmp`; files by device and inode; the clipboard server, `cfprefsd`, Spotlight and the `container` service; nesting a sandbox; a process that keeps forking | Reading other processes' environment (`env:`, not secrets); the `.git` rename; reading and planting files in the temp directory under `xcode`; printing the launchd session, starting a loaded agent and disabling one |
| Task sandbox as a sandbox user (macOS 26 in a VM) | Your processes' arguments and environment (`ps`, `KERN_PROCARGS2`), files in shared temp folders, a named pasteboard, a throwaway Keychain, signals, another sandbox user's home, `sudo`; your `launchd` jobs and variables, loaded jobs included, and ways to get `launchd` back (setuid programs, `at`, `cron`, XPC, launchd sockets, other processes' ports); files, shared memory, `cron`, jobs and preferences left for the next run; the sudoers rule with other arguments, users and ids | Nothing found |
| `runner_sandbox` (Apple container, Ubuntu 24.04, stub agent) | Sibling's files, processes, `/tmp`, IPC and token; privileges; mounts | Reaching a sibling's ports |
| `strict` (Tart, macOS guest, Softnet 0.26.0) | TCP and UDP to this Mac through the gateway and at its own addresses, its LAN address included; TCP to its IPv6 addresses and IPv6 multicast; a second `strict` VM over IPv4, IPv6 and ping. The internet and SSH from the Mac still work (IPv6 does not, in either direction). IPv4 multicast was checked by hand | Nothing tried |
| `strict` (Apple containers, `container` 1.7.1, Ubuntu 24.04) | Another instance's files, processes and ports; capabilities; mounts. As root: this Mac's addresses and gateway (TCP, UDP), private, link-local and a stand-in public host address, IPv6 multicast, raw and packet sockets, vsock, `nft` flush and add; a connection into the container from this Mac. Public DNS and HTTPS still work | Nothing found. A real LAN host was not probed |
| `strict_runners_per_vm` (Tart, macOS 26.6.2 guest, local `xcode` image) | `su admin` with the stock password before the lock (reaches root) and after it (refused, `dscl -authonly` refuses `admin`); a sibling's files, home listing, keychain, admin's `.ssh`, process environment (`ps -E`), signals (`kill`, `STOP`), `lsof`, `sudo`, `su` to the sibling or admin, writing `sudoers.d`, `launchctl print` and `bootout` of the sibling's and admin's domains; what a removed user leaves behind (processes, listener, files in `/tmp`, `/private/var/tmp` and `/private/var/folders`, home, group) while the sibling's process and files stay. Also tried as a runner user, all refused: `ssh` to the admin user (key only), `bpf` and `tcpdump` on `lo0`, the raw disk, the admin user's password hash, `sudo` in several forms, `dscl -create`, `at`, `launchctl submit`, `/Library` writes, and `sample`, `lldb` and `dtrace` against the sibling. Two things the attacks found are fixed: Screen Sharing listened on port 5900 on every address (the lock now switches it off), and a runner user could write into directories of system daemons (`/private/var/protected`, the asset locks, `OOPJit`) that the cleanup did not sweep (it does now, and the final check covers the same list). Positive controls were present in every run. The pf `rdr` gatekeeper for the network was installed and probed, then attacked independently: runner users could not reach each other's TCP or UDP listeners on `127.0.0.1`, `::1`, `localhost` or the VM address, and spoofing a proxy alias as source did not bypass it; destination-alias and UDP source spoofing also failed; own-user loopback (TCP and UDP, IPv4/IPv6/VM address/name) and admin traffic both ways (TCP and UDP, IPv4/IPv6) worked, with positive controls present | **Open, found live:** `ps` lists the sibling's command-line arguments; `launchctl kickstart -k` restarts the sibling's and admin's jobs. Shared: `/tmp`, traffic to remote hosts; a runner can bind a port a sibling wants or fill the shared relay (denial of service). On Linux the whole network stack is shared |
| `strict_runners_per_vm` (Tart, Ubuntu guest, `ghcr.io/cirruslabs/ubuntu:latest`) | `su` to the admin user with the stock password before the lock (reaches root) and after it (refused); a sibling's files, `/proc` entries, signals, `su`, `sudo`, privileged groups, System V shared memory, `/tmp`, `/var/tmp` and `/dev/shm`, a loopback port; what a removed user leaves behind (processes, files, IPC, account, group, shadow entry) while the sibling's process and files stay. Also tried as a runner user, all refused: `ssh` to the admin user, raw and packet sockets, `/proc` of the sibling and the admin user (`environ`, `mem`, `maps`, `fd`, `cwd`, `ptrace`), `/etc/shadow`, logs and the journal (a runner user sees only its own entries), `dmesg`, `/dev/mem`, `useradd`, `su` with an empty password. Fixed: a runner user could write to `/var/crash`, `/run/lock`, `/run/screen` and `/dev/mqueue`, which the cleanup did not sweep (it does now). Positive controls were present | **Open (as documented):** the sibling's command line in `/proc`, System V IPC listing and planting, the shared temporary directories, the loopback network |
| `strict` (Tart, Ubuntu guest, Softnet 0.26.0) | This Mac at its own addresses over IPv4 and IPv6, and a second `strict` VM over IPv4, IPv6 and ping. The internet still works | Nothing tried |
| `strict` (Docker on Ubuntu 24.04 in a VM: Docker 29, rootful and rootless, arm64 and emulated amd64) | As root: the host's addresses (one on its loopback interface included), the bridge gateway, metadata, a sibling container, IPv4-mapped IPv6, ping, raw, packet and vsock sockets; flushing the rules; mounts and the Docker socket; a connection from a sibling. Public HTTPS still works | Nothing found. A real LAN host was not probed |

`scripts/check.sh` lets the live tests skip when what they need is missing. `scripts/hostile.sh` runs them all and fails
if any skips, naming what is missing; it is part of [cutting a release](releasing.md). It needs `srt` (`KINHIN_SRT` names
one that is not on `PATH`), the sandbox users, `KINHIN_HOSTILE_GUEST_IMAGE` set to a local Ubuntu image for Apple
`container` (the firewall test then installs `nftables` in the guest from the Ubuntu mirrors),
`KINHIN_HOSTILE_DOCKER_IMAGE` for the Docker firewall, and `KINHIN_HOSTILE_TART_IMAGE` and
`KINHIN_HOSTILE_TART_LINUX_IMAGE` set to local macOS and Linux Tart VMs, which it clones and deletes. The Tart attacks skip while
any other VM is running: stop the fleet first. Another VM has been seen to shut down when a test VM stopped beside it,
and why is not known.

**Not attacked:** amd64 on real amd64 hardware, amd64 Apple containers, host routes, real runner agents, other devices
on the LAN, kernel or hypervisor exploits, and any hardware, macOS or Linux version other than those above. For those,
kinhin makes no claim that a tier
holds against a hostile job. See [Security](security.md#known-limits).

## Test verification

`RunnerUsersLinuxHostileLiveTests` was executed against a local Linux Tart image (`ghcr.io/cirruslabs/ubuntu:latest`): 3 tests, 0 failures (28.5 s). The macOS suite (`RunnerUsersHostileLiveTests`) uses the same `LEAK:` assertions and runs when `KINHIN_HOSTILE_TART_IMAGE` is set.
