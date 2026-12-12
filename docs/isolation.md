# Isolation

How strongly kinhin separates one job or task from another and from your Mac: what `isolation:` does, what each tier protects, and what it does not.

[← Back to README](../README.md) · [Security](security.md) · [Tasks](tasks.md) · [Runtimes](runtimes.md)

> **Not in a release yet.** The `isolation:` setting and the task sandbox are unreleased (`v0.0.1-beta-9` and earlier
> do not have them). A hostile-job test suite tries some attacks, and some of them succeed. It does not cover every
> tier, so read each "protects" below together with [what is verified](#what-is-verified).

## The three tiers

| Tier | Boundary | What it shares | Use it for |
| ---- | -------- | -------------- | ---------- |
| **A. VM** | A Tart VM (macOS or Linux) or an Apple `container` microVM | A read-only base image | Code you do not trust |
| **B. Sandbox** | A macOS Seatbelt sandbox around one task, with private HOME, temp and working directories | The kernel, your user account and everything the policy does not deny | Tasks and scripts you mostly trust. Tasks only, not CI jobs |
| **C. None** | The user that runs kinhin | Everything | Code you fully trust |

## The `isolation:` setting for CI jobs

`isolation:` takes `strict`, `shared` or `none`, for the whole fleet, per `projects:` entry or per `runtimes.routes`
entry. **Left unset, it is `strict`**, for every runner VM and container, whatever the job's origin. That changes what
earlier releases did:

| | `strict` (default) | `shared` | `none` |
| --- | --- | --- | --- |
| Runners per VM | 1 | `runners_per_vm` | `runners_per_vm` |
| Jobs per instance | 1, whatever `vm.ephemeral` says ([exception](#one-job-per-instance-has-an-exception)) | as configured | as configured |
| Tart Softnet | required; the VM does not boot without it, and cannot reach this Mac | `tart_softnet` | `tart_softnet` |
| Shared toolchain cache | not mounted | a private copy per instance; writes are discarded | the cache itself, writable |
| `runner_user_sudo` | ignored | applies | applies |
| Linux containers | capabilities dropped to a short list; Docker also sets `no-new-privileges` | runtime defaults | runtime defaults |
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

### One job per instance has exceptions

Under `strict`, Gitea and Forgejo runners register as ephemeral. Gitea 1.24+ and Forgejo 15+ give such a runner one
job and remove it when the job ends, so its credentials cannot fetch another. Older servers ignore the request: the
runner process still exits after one job, but job code can use its credentials to fetch more until the instance is
deleted. kinhin warns in the log, and `kinhin doctor` reports it after the first registration.

Bitbucket runners do not deregister after a job. kinhin deletes the instance after a short idle grace period, and a
`strict` runner can take a second job in that window.

### What `strict` does not change

- **The job's rights inside the guest.** With one runner per VM, the job runs as the image's own user (`admin`, with
  passwordless sudo in the stock Tart images; `root` in a container). `strict` relies on the VM or container boundary.
- **Some setups start nothing under `strict`:** a `container` pool with `docker: true` or with `flags:` that widen
  access (`--ssh`, `--publish-socket`, `--publish`, `--cap-add`, `--kernel`, `--kernel-arg`, `--init-image`,
  `--network`, `--virtualization`, `--env-file`, `--masked-path NONE`, `--read-only-path NONE`, `--volume`, `--mount`
  other than tmpfs), and the Docker runtime on macOS. `kinhin doctor` names each such entry. Each Apple container gets
  its own network (`kinhin-net-…`), removed with it.
- **Docker runtimes** (Docker Desktop, OrbStack, Colima) still share one Linux kernel.
- **Host routes** (`runtime: host`) are [not sandboxed](#ci-jobs-on-host-routes).

## Tier A: a VM or microVM

Tart VMs run on Apple's Virtualization framework with their own kernel, and `container` runs each container in its own
lightweight VM. CI jobs use this by default, and so do [tasks](tasks.md#where-a-task-runs).

**Protects against:**

- Reading or writing another instance's files, processes and `/tmp`: they are in different guests.
- Changing the base image, so the next job starts clean.
- Reading your home folder, Keychain and `~/.ssh`: the guest has none of them.

**Does not protect against:**

- **The LAN and this Mac, without Softnet.** Softnet is required for `strict` Tart VMs, which are also cut off from
  every port on this Mac and from multicast. Softnet alone (`tart_softnet: true` under `shared` or `none`) leaves the
  Mac's ports reachable through the gateway. Apple containers have no equivalent and can reach your LAN and this Mac.
- **Registration material in the guest.** A job can read the token its own runner registered with
  ([known limits](security.md#known-limits)).
- **A hypervisor or kernel-level escape.** The boundary is only as strong as the Virtualization framework.

Apple's license allows only two macOS VMs at a time on a Mac ([why this matters](why.md#why-the-usual-workarounds-fall-short)).

## Tier B: the task sandbox

A [task](tasks.md) runs as a process on your Mac under Anthropic's
[sandbox-runtime](https://github.com/anthropic-experimental/sandbox-runtime) (`srt`), which generates a Seatbelt profile.
Each run gets a private directory, deleted afterwards, and an environment holding only locale and terminal variables plus
the task's own `env`; its `secrets` are [files](tasks.md#secrets) in that directory. There is no separate macOS user.

| `profile` | Writable beyond the run's own directory | Network |
| --------- | --------------------------------------- | ------- |
| `generic` (default) | nothing | only the task's `network:` hosts |
| `node` | nothing | adds the npm registry |
| `xcode` | your user's temp directory | only the task's `network:` hosts |

A run reads the system and its own directory, but nothing under `/Users`, `/Volumes`, `/private/tmp` or
`/private/var/folders` apart from the tools it runs from there (`node`, ripgrep, `srt` and toolchains on the `PATH`) and
the paths the task's [`allow_read:`](tasks.md#defining-a-task) names. `allow_read:` cannot open a home folder, `~/.ssh`,
the Keychains or kinhin's support directory. SwiftPM's and `xcodebuild`'s caches are inside the run, so each run
resolves and builds from nothing.

**What it stops:**

- Writing outside the paths above.
- Reading your home folder, other volumes and shared temp folders, `~/.ssh`, the Keychain files, kinhin's support
  directory and other runs' directories, also through links, copies or renames.
- Reaching hosts that are not allowed, loopback ports the task did not list, local sockets, or listening on a port.
- Signalling other processes, submitting launchd jobs, opening apps and writing preferences.
- A command that plainly needs the iOS Simulator or Keychain code signing is refused before it runs.
- Reading the environment of `kinhin`, its daemon and the app. Programs they start are not covered.
- Processes left behind, a child in its own session included: kinhin ends every process still in a run's sandbox when the
  run ends, or at the next sweep if kinhin died.

**What it does not stop:**

- **Reading what is outside those folders,** such as `/Applications`, `/opt`, `/etc` and `/usr/local`, plus whatever
  you name in `allow_read:`. With any allowed host, a task can send what it reads there.
- **Reading other processes.** A task can list your processes and read their arguments and environment variables.
  System binaries such as `/bin/sh` hide their variables; `node`, Python and Homebrew tools do not. So it can read
  another task's `env` while such a tool runs, and tokens your own programs inherited. A task's `secrets` are
  [files](tasks.md#secrets) in its own run directory, which other runs cannot read, unless the task's own script puts
  a value into a variable or an argument. Do not run code you do not trust in the sandbox next to a process holding a
  secret that way.
- **The service on an allowed port.** A loopback entry names its port (`localhost:3000`) and opens that one only, to
  clients that use the sandbox's proxy. It sets `NO_PROXY` for loopback, so tell such a client otherwise (`curl --noproxy ''`,
  or unset `NO_PROXY`), and use the same name or address as the entry. An allowed name that resolves to a private (LAN)
  address is also dialed.
- **The `xcode` profile reads and writes your user's temp directory,** which your apps and other `xcode` tasks share.
  Xcode needs it. Use that profile only for code you trust.
- **The kernel is shared,** CPU, memory and disk are not limited, and it is not isolation from other local processes.

**git** works in the sandbox, including `git clone` and `git commit`. Writing hooks is denied, but a task can get around
that by renaming a `.git` directory inside its `work/` directory. Treat any repository a task has touched as hostile: do
not run git in it from outside the sandbox. Collected artifacts leave out everything named `.git`, on every tier, but
other files of a task's choosing can still steer a tool run over them.

`srt` is a beta research preview, so kinhin accepts one exact version (0.0.83). `sandbox-exec`, which it uses, is marked
deprecated by Apple. kinhin's settings were checked on Apple Silicon with macOS 27 only.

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
- Your own scheduled scripts: a VM if you have a slot free, otherwise the sandbox.
- Work that needs your real home folder or signing identities: `none`, knowingly.

`kinhin doctor` and the app report the posture ([Security](security.md#check-your-settings-with-doctor)). Neither yet
lists tasks that run `shared` or `none`.

## What is verified

The hostile-job tests aim decoy attacks at each tier. The checks of generated policies and scripts run with
`scripts/check.sh`; the live ones attack temporary directories and loopback only.

| Tier | Attacked live (macOS 27, Apple Silicon) | Succeeds today |
| --- | --- | --- |
| Task sandbox (`srt` 0.0.83) | Decoy SSH key, unlisted home files, support directory, sibling run and its secret files, Keychain item; writes outside the run and to shared caches; detached processes; signals; launchd, `open`, preferences; loopback ports, Unix sockets, other hosts; git hooks | Reading other processes' environment (`env:`, not secrets); the `.git` rename; reading and planting files in the temp directory under `xcode` |
| `runner_sandbox` (Apple container, Ubuntu 24.04, stub agent) | Sibling's files, processes, `/tmp`, IPC and token; privileges; mounts | Reaching a sibling's ports |
| `strict` (Tart, macOS guest, Softnet 0.26.0) | A port on this Mac through the gateway; that the internet and SSH from the Mac still work. Multicast was checked by hand | Not yet attacked: other VMs, the LAN, IPv6 |
| `strict` (Apple containers) | Another instance's files and processes; capabilities; mounts | Reaching the Mac and your LAN |

The live tests skip when what they need is missing. The sandbox ones run when `srt` is installed (`KINHIN_SRT` names one
that is not on `PATH`); the guest ones need `KINHIN_HOSTILE_GUEST_IMAGE` set to an image that is already local, and the Tart one
`KINHIN_HOSTILE_TART_IMAGE` set to a local macOS VM, which it clones and deletes.

**Not attacked:** Tart Linux VMs, Docker, host routes, real runner agents, the LAN, kernel or hypervisor exploits,
and any Mac or macOS version other than the one above. For those, kinhin makes no claim that a tier
holds against a hostile job. See [Security](security.md#known-limits).
