# Isolation

How strongly kinhin separates one job or task from another and from your Mac: three tiers, what each protects, and what it does not.

[← Back to README](../README.md) · [Security](security.md) · [Tasks](tasks.md) · [Runtimes](runtimes.md)

> **What is shipped and what is planned.** Today, tier A (a fresh VM or container per job) and tier C (host mode) exist,
> and are described in [Security](security.md) and [Runtimes](runtimes.md). The `isolation:` setting that picks a tier,
> and tier B (sandboxed tasks), are planned and not in any release. Parts of this page that depend on them are marked
> `pending` in the source. Isolation across all three tiers has **not been verified against a hostile job**: no test suite
> tries to escape yet, so read every "protects" below as the design goal, not a guarantee.
> <!-- pending: isolation-config (the isolation: setting) -->
> <!-- pending: sandbox-tier (tier B) -->
> <!-- pending: hostile-job-suite (any verified isolation guarantee) -->

## The three tiers

| Tier | Boundary | What it shares with other tasks | Use it for |
| ---- | -------- | ------------------------------- | ---------- |
| **A. VM** | A Tart VM (macOS or Linux) or an Apple `container` microVM per task | A read-only base image (an APFS linked clone for Tart) | Code you do not trust, fork PRs, anything where a breach matters |
| **B. Sandboxed** | An ephemeral user plus a sandbox policy (macOS Seatbelt, or bubblewrap on Linux), with private HOME, temp and working directories | The kernel, the host or guest filesystem outside the policy, and a read-only toolchain store | Density, agent tasks and scripts from sources you mostly trust |
| **C. None** | The user that runs kinhin | Everything | Repositories and scripts you fully trust, by explicit opt-in |
<!-- pending: sandbox-tier (tier B), isolation-config (names strict, shared, none) -->

The planned `isolation:` setting maps onto them: `strict` is tier A, `shared` is several tasks in one guest, and `none` is
tier C. Tier B is the sandboxed runtime for a task. `strict` is intended to be the default for fork pull requests,
jobs of unknown origin and agent tasks. Whether it becomes the default for every project is undecided.
<!-- pending: isolation-config -->

## Tier A: a VM or microVM per task

Each task gets its own guest, cloned from a read-only base image and deleted afterwards. Tart VMs run on Apple's
Virtualization framework with their own kernel, and `container` runs each container in its own lightweight VM.

**Protects against:**

- A task reading or writing another task's files, processes, ports and `/tmp`: they are in different guests.
- A task changing the base image, so the next task starts clean.
- A task reading your home folder, Keychain and `~/.ssh`: the guest has none of them.

**Does not protect against:**

- **The network, unless you set it up.** Tart's default network lets VMs reach each other and your LAN. `tart_softnet: true`
  isolates runner VMs from each other and the LAN ([setup](runtimes.md#isolating-runner-vms-from-each-other)).
- **Registration material in the guest.** A job can read the runner token its own runner registered with, and the
  [known limits](security.md#known-limits) list where tokens stay visible.
- **A shared writable toolchain cache**, if you turn `share_cache` on: a job can plant content that a later job runs.
- **Several runners in one VM.** With `runners_per_vm > 1` runners share one guest, so this is closer to tier B than tier A.
  Use `runners_per_vm: 1` for code you do not trust.
- **A hypervisor or kernel-level escape.** The boundary is only as strong as the Virtualization framework.

Apple's license also allows only two macOS VMs at a time on a Mac ([why this matters](why.md#why-the-usual-workarounds-fall-short)),
which is the main reason people want a lighter tier.

Docker and similar runtimes (Docker Desktop, OrbStack, Colima) put every container on one shared Linux kernel and keep
Docker's default capabilities, so treat them as closer to tier B than to a VM ([Security](security.md#known-limits)).

## Tier B: a sandboxed task (planned)

A task runs as a process on the host or inside a guest, inside an operating-system sandbox with a policy kinhin generates
per task. The planned engine is Anthropic's open source [sandbox-runtime](https://github.com/anthropic-experimental/sandbox-runtime)
(`srt`), which on macOS generates Seatbelt profiles
and on Linux uses bubblewrap. The policy denies writes by default, lists the paths a task can read and write, and
filters network access through a proxy with an allow-list of hosts.
<!-- pending: sandbox-tier (srt is adopted only if the spike passes; otherwise kinhin falls back to its own Seatbelt profile) -->

**Protects against (design goal):**

- A task writing outside its own working tree and temp directory.
- A task reading the Keychain, `~/.ssh` or another task's directory when the policy denies them.
- A task reaching hosts that are not on its allow-list.
- Secrets in command lines: they are passed over stdin or an owner-only file, never as arguments.

**Does not protect against:**

- **The kernel is shared.** Tier B is a process sandbox, not a VM. A kernel or sandbox vulnerability reaches the host.
  It is a weaker boundary than tier A and is documented as such.
- **What the policy allows.** Real builds need paths the sandbox would otherwise deny, such as Xcode's DerivedData,
  the Simulator and signing identities. The planned named profiles (`xcode`, `node`, `generic`) allow those narrowly, and
  every allowed path is a path the task can use.
- **CPU, memory and disk exhaustion.** A sandbox restricts access, not resource use.
- **Anything inside the allow-list**, including hosts you allowed and data in the paths you opened.

### Caveats of the planned engine

These come from the sandbox-runtime project itself and from Apple, and they are why tier B is described as planned:

- **It is a "Beta Research Preview"**, and its README says the API may change. kinhin would pin a version.
- **It needs Node.js 22.12 or later** (the package declares `node >=22.12.0`), which kinhin would install through `kinhin doctor` guidance on the host
  and through the image bake in guests.
- **Seatbelt is deprecated by Apple.** `sandbox-exec` still works, but its man page marks it DEPRECATED and points developers to App Sandbox, so Apple
  can change or remove it. Run `man sandbox-exec` on your Mac to see the notice.
- **Not yet checked:** the minimum macOS version, behaviour inside a Tart guest, and how Xcode, SwiftPM and git behave
  under a policy. These are being tested before tier B is built into kinhin.
<!-- pending: sandbox-tier (spike results: macOS support, Tart guest, Xcode and SwiftPM behaviour) -->

## Tier C: none

`isolation: none` (and today's `runtime: host`) runs the task as your user. It shares your home folder, Keychain,
`/tmp`, ports and caches with everything else you run. Nothing here is protected. It exists for trusted repositories and
scripts, and kinhin refuses a host route unless every account is scoped to a single repository. A planned change makes the
sandbox the default for host work, with `isolation: none` plus `consent: true` as an explicit opt-out that `kinhin doctor`
warns about.
<!-- pending: isolation-config, sandbox-tier (sandbox-by-default for host mode and the warn-only staging) -->

## Choosing a tier

- Code you do not trust (fork PRs, outside contributors, an agent you cannot supervise): tier A, `tart_softnet: true`,
  `runners_per_vm: 1` and `share_cache` off. For public repositories, read [Open-source projects](open-source.md) first.
- Your own scheduled scripts: tier A if you have a spare VM slot, otherwise tier B once it ships.
- Code you fully trust, where you need your real home folder or signing identities: tier C, knowingly.

`kinhin doctor` reports the current posture ([Security](security.md#check-your-settings-with-doctor)). The planned work adds the
task tiers and the `srt` checks to it.
<!-- pending: isolation-config (doctor rows for isolation posture) -->

## What is not verified

Passing unit tests proves kinhin matches its fakes, not that a hostile job cannot break out. A hostile-job suite that
tries to read a sibling's files, processes and ports, plant cache entries, reach the Keychain, other tasks' tokens and the
LAN, run per tier in CI, is planned. Until it exists and passes, kinhin makes no claim that any tier holds against a
hostile job. See [Security](security.md#known-limits).
<!-- pending: hostile-job-suite (the not-verified caveat stays until the suite passes) -->
