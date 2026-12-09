# Isolation

How strongly kinhin separates one job or task from another and from your Mac: what `isolation:` does, what each tier protects, and what it does not.

[← Back to README](../README.md) · [Security](security.md) · [Tasks](tasks.md) · [Runtimes](runtimes.md)

> **Not in a release yet, and not verified against hostile code.** The `isolation:` setting and the task sandbox are
> unreleased (`v0.0.1-beta-9` and earlier do not have them). No test suite tries to break out of any tier, so read
> every "protects" below as the design goal, not a guarantee ([what is not verified](#what-is-not-verified)).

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
| Tart Softnet | required; the VM does not boot without it | `tart_softnet` | `tart_softnet` |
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

The strictest account also sets the runners per VM for the whole fleet. When a config edit makes an existing instance too
weak, kinhin deletes it once it is idle.

### One job per instance has an exception

Gitea, Forgejo and Bitbucket runners do not deregister after a job. kinhin deletes the instance after a short idle grace
period, and a `strict` runner can take a second job in that window.

### What `strict` does not change

- **The job's rights inside the guest.** With one runner per VM, the job runs as the image's own user (`admin`, with
  passwordless sudo in the stock Tart images; `root` in a container). `strict` relies on the VM or container boundary.
- **Pools that run Docker inside the container** keep their capabilities.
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

- **The LAN, without Softnet.** Softnet is required for `strict` Tart VMs. Apple containers have no equivalent and can
  reach your LAN.
- **Registration material in the guest.** A job can read the token its own runner registered with
  ([known limits](security.md#known-limits)).
- **A hypervisor or kernel-level escape.** The boundary is only as strong as the Virtualization framework.

Apple's license allows only two macOS VMs at a time on a Mac ([why this matters](why.md#why-the-usual-workarounds-fall-short)).

## Tier B: the task sandbox

A [task](tasks.md) runs as a process on your Mac under Anthropic's
[sandbox-runtime](https://github.com/anthropic-experimental/sandbox-runtime) (`srt`), which generates a Seatbelt profile.
Each run gets a private directory, deleted afterwards, and an environment holding only locale and terminal variables plus
the task's own. There is no separate macOS user.

| `profile` | Writable beyond the run's own directory | Network |
| --------- | --------------------------------------- | ------- |
| `generic` (default) | nothing | only the task's `network:` hosts |
| `node` | your user's temp directory | adds the npm registry |
| `xcode` | your user's temp and cache directories, SwiftPM's caches | only the task's `network:` hosts |

**What it stops:**

- Writing outside the paths above.
- Reading `~/.ssh`, the Keychain files in `~/Library/Keychains`, kinhin's support directory and other runs' directories.
- Reaching hosts that are not allowed.
- A command that plainly needs the iOS Simulator or Keychain code signing is refused before it runs.

**What it does not stop:**

- **Reading the rest of your Mac.** Reads are allowed unless denied, so a task can read your other files, including
  credentials such as `~/.aws` or `~/.config/gh`. With any allowed host, it can send them there.
- **The `node` and `xcode` profiles write directories shared with you and other tasks,** so a task can poison a cache.
  Use them only for code you trust.
- **The kernel is shared,** CPU, memory and disk are not limited, and it is not isolation from other local processes.

**git** works in the sandbox, including `git clone` and `git commit`. Writing hooks is denied, but a task can get around
that by renaming a `.git` directory inside its `work/` directory. Treat any repository a task has touched as hostile: do
not run git in it from outside the sandbox, and that includes collected artifacts.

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

## What is not verified

Passing unit tests proves kinhin matches its fakes, not that hostile code cannot break out. A hostile-job suite that
tries to read a sibling's files, processes and ports, plant cache entries, reach the Keychain, tokens and the LAN is
planned. Until it exists and passes, kinhin makes no claim that any tier holds against a hostile job. See
[Security](security.md#known-limits).
