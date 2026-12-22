# Why kinhin

Self-hosted CI runners do one job at a time. kinhin gives your machine real concurrency and isolation.

[← Back to README](../README.md)

Short answers to common questions: [How many macOS VMs can run at once?](https://kinhin.dev/how-many-macos-vms-can-run-at-once) · [Self-hosted alternative to GitHub-hosted macOS runners](https://kinhin.dev/self-hosted-alternative-to-github-hosted-macos-runners)

## The problem

A self-hosted runner is built to do one thing at a time. Register a single runner with your CI platform
and your machine builds one job while every other job waits in the queue. Each platform draws the line a
little differently, but none of them gives you concurrency for free:

| Platform | How concurrency is limited | Source |
| -------- | -------------------------- | ------ |
| GitHub Actions | An ephemeral runner is assigned exactly one job; GitHub recommends autoscaling a fleet of them for clean, concurrent builds. | [Self-hosted runners](https://docs.github.com/en/actions/reference/runners/self-hosted-runners), [Ephemeral runners & autoscaling](https://github.blog/changelog/2021-09-20-github-actions-ephemeral-self-hosted-runners-new-webhooks-for-auto-scaling/) |
| GitLab CI/CD | Job concurrency is set by hand with `concurrent` and per-runner `limit` in `config.toml`. | [Advanced configuration](https://docs.gitlab.com/ee/runner/configuration/advanced-configuration.html) |
| Gitea / Forgejo Actions | `act_runner` runs `capacity: 1` task at a time unless you raise it. | [act_runner config example](https://gitea.com/gitea/act_runner/src/branch/main/internal/pkg/config/config.example.yaml) |

The details differ (a per-runner setting on one platform, an organization or plan limit on another), but
the shape is the same: to run jobs in parallel you need many runners, and someone has to create,
register, clean up, and retire them.

## Why the usual workarounds fall short

- **Several runners on one OS.** Jobs share one filesystem, one set of ports, and one toolchain cache, so
  state leaks between builds and parallel jobs collide.
- **Long-lived VMs per runner.** Isolation improves, but idle VMs hold RAM and disk all day and every
  platform needs its own bespoke setup.
- **Hand-rolled autoscalers.** Each forge has its own queue API and registration flow, so the glue is
  rewritten per platform.
- **Self-hosted runners don't isolate jobs for you.** GitHub's hosted runners "execute code within ephemeral and
  clean isolated virtual machines". A self-hosted runner gives no such guarantee: GitHub says self-hosted runners
  "should almost never be used for public repositories", and GitLab's shell executor runs jobs "with the permissions
  of the GitLab Runner's user" ([GitHub](https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions#hardening-for-self-hosted-runners),
  [GitLab](https://docs.gitlab.com/runner/security/)).
- **macOS adds a hard ceiling.** Apple's license and Virtualization framework allow only two macOS guest
  VMs at once on a Mac, so "one VM per runner" tops out at two. Linux guests are not subject to that limit
  ([Eclectic Light](https://eclecticlight.co/2022/08/04/virtualisation-on-apple-silicon-macs-8-how-apple-limits-vms/),
  [Apple Developer Forums](https://developer.apple.com/forums/thread/830383)).

Weighing kinhin against another tool, such as Woodpecker CI, Actions Runner Controller, Orchard or a hosted Mac service?
See [Compare kinhin to other CI options](compare.md).

## What kinhin does instead

kinhin watches the queued jobs on every forge you configure and scales a fleet of ephemeral runners to
match. A queued job gets a fresh linked-clone VM (or container), runs, and the runner is deregistered and
the instance deleted. Nothing carries over between jobs, and nothing sits idle waiting for work.

- **One engine, every forge.** The same fleet serves GitHub, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and
  Bitbucket from one pool ([where each has run](forges.md#what-has-been-tested)).
- **Concurrency without the VM ceiling.** `runners_per_vm` runs several runner processes inside one Tart VM,
  and Linux jobs run in containers, microVMs, or full Tart Linux VMs, so you are not held to two simultaneous jobs.
- **A Mac or a Linux machine.** On a Mac, jobs run in Tart VMs, Apple containers or Docker. On Linux, the CLI runs
  them in Docker ([Linux](install.md#linux)).
- **Never overcommits your machine.** The cap is computed from your cores, RAM, and free disk after reserving
  host headroom (see [How scaling works](scaling.md)).

## Isolation by default

A CI job runs code you did not write, and so will the tasks you hand to kinhin. A runner that shares your user, your home
folder and your Keychain turns every job into a risk. kinhin starts from the opposite end: each job gets a fresh
linked-clone VM or container that is deleted afterwards, so one job cannot see another's files, processes or caches
([Security](security.md)).

There are three tiers: a VM per job (the default), a sandbox for [tasks](tasks.md) that shares the kernel and hides your
home folder but not the whole Mac, and no isolation at all. A task can also run in a [Docker
container](tasks.md#docker-runs), which is weaker than a VM because it shares a kernel. [Isolation](isolation.md) says what each does not protect. The
choice between tiers is new in v0.0.1-beta-10. The tiers were attacked live with hostile jobs: some attacks succeed, and
the results and what was not attacked are written down ([what is verified](isolation.md#what-is-verified)).

## Scheduled tasks

Jobs are not only CI. The nightly backup, the report script and the agent you let loose on a repository all want a clean,
disposable machine too. A `tasks:` section in the config gives each task a cron schedule or an interval, a timeout,
retries, a policy for runs missed while the machine slept, and an isolation tier. kinhin's daemon runs the scheduler, and by
default each run on a Mac gets a fresh VM; the sandbox and Docker are there when you ask for them, and are the choices on
Linux ([Tasks](tasks.md)).

macOS already has launchd for scheduling, but launchd starts a command as your user with no isolation of its own
([compare](compare.md#launchd)). Tasks are new in v0.0.1-beta-10.
