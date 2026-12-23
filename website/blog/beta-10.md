---
release: v0.0.1-beta-10
title: "Beta 10: strict isolation by default, scheduled tasks, and Linux support"
description: The tenth public beta of kinhin, the mindful CI for your Mac and Linux. Jobs are isolated by default, kinhin runs on Linux, scheduled tasks arrive, and three more CI platforms are supported. Read what to check before you upgrade from beta 9.
sidebar: false
aside: false
---

# Beta 10: strict isolation by default, scheduled tasks, and Linux support

<!-- byline -->

**kinhin** runs your CI jobs on your own machine. It watches the queue of your forge (the service that hands out CI jobs,
such as GitHub or GitLab), starts a fresh VM or container for each job, and deletes it afterwards. It is free, open source
(Apache-2.0), and sends no telemetry unless you point it at your own OpenTelemetry server.

The main changes since beta 9:

- **Jobs are isolated by default.** A job in a VM or container can no longer reach your Mac's ports or your local
  network unless you allow it.
- **Tasks.** kinhin can run your own scripts on a schedule, with no forge involved.
- **Linux.** The kinhin command line runs on a Linux machine, with jobs in Docker.
- **Azure DevOps Services, Buildkite and Bitbucket Cloud** are supported, no longer experimental.

**The new isolation default can stop runners that worked in beta 9.** Read [Upgrading](#upgrading) before you update.

## Upgrading

Beta 10 has a new setting, `isolation:`. If you do not set it, it is `strict`. If you only run code you trust and want to
tighten things later, add this line to `config.yaml` right after you update (beta 9 does not know the setting):

```yaml
isolation: shared
```

That keeps most of beta 9's behaviour. You can also set it on one account only. To use `strict`, check this list:

| If you use | Under `strict` | What to do |
| --- | --- | --- |
| macOS or Linux VMs (through Tart, the tool kinhin runs VMs with) | No VM starts without Softnet, Tart's network filter | [Install Softnet and set it up](/guide/install#installing-softnet). Both need macOS 26 |
| Docker on a Mac | Refused, because all its containers share one Linux VM | Move to Apple's `container`, or use `shared` |
| Apple `container` | Needs version 1.7 or later. Pools with `docker: true`, and `container.flags` that widen access, are refused | Upgrade `container`; use `shared` for those pools |
| A forge, registry or mirror on a private address | Containers cannot reach it, and a forge on a private address gets no runner | Use `shared` |
| Gitea older than 1.24, or Forgejo older than 15 | Runners only in Apple `container` (or Docker on Linux), with the runner's credential hidden from the job: these servers cannot limit a runner to one job | Run `kinhin image prepare` again for the container image, upgrade the server, or use `shared` |
| Bitbucket | Steps run in fresh macOS or Linux VMs or Apple containers, or in fresh Docker containers on a Linux host; Docker on a Mac and jobs directly on the Mac are refused | [Set up the runner on your Mac](/guide/forges/bitbucket#how-strict-runs-a-step) and give those steps no `image:`. For Docker, use `shared`, for code you trust |
| Tools that build their own sandbox in an Apple `container` (Chromium's sandbox, `bwrap`, rootless Podman) | They fail when not run as root | Use a VM, or `shared` |
| GitLab jobs that use `run:` (CI/CD steps) | The job fails | Use `shared` |
| `runners_per_vm` above 1 for Linux VMs or containers | Each takes one job at a time | Use `shared` to keep several |
| `share_cache` | The shared toolchain cache is not mounted | Bake the tools into the image, or use `shared` |

When `strict` refuses an account or a pool, its jobs wait in the queue. `kinhin doctor` names what was refused and why.

These changes apply whatever `isolation:` says:

- **`runners_per_vm` above 1: jobs lose `sudo`.** Each runner in a shared VM is now its own user, without `sudo` and
  without Homebrew installs. Beta 9 ran them all as `admin`, so one job could read another's credentials. If a job needs
  `sudo`, set `runners_per_vm: 1`. With `isolation: shared` you can set `runner_user_sudo: true` instead, which gives up
  that protection.
- **A GitLab group with a `runtime: host` route.** An account whose path is a subgroup no longer gets runners directly on
  the Mac, because any project in it could have run jobs there.
- **Per-project images are rebuilt once.** Jobs use the base image until that is done.
- **Projects made with `kinhin mobile init`:** run `kinhin mobile init --force`. The old iOS lane could leave your signing
  certificate, in a keychain with an empty password, on a runner that outlives the job.

**Update while no job is running.** The app doing this update is still beta 9, and it does not wait for jobs. Afterwards,
run `kinhin doctor`. I have not tested the in-app update from beta 9, or an upgrade with a long-lived setup, so keep a copy
of your `config.yaml`.

## Isolation by default

A CI job is someone's code running on your machine, and a pull request can change that code. In beta 9 a job could reach
more than it needed. Under `strict`:

- Each runner takes one job, and has a VM or container to itself unless you raise `runners_per_vm`.
- A VM can reach the internet, but not your other VMs, your local network or the ports on your Mac (DNS and DHCP aside).
- A Linux container can reach public IPv4 addresses only: not your Mac, your network, a VPN or another container.
- Jobs share no toolchain cache.

`shared` relaxes this for code you trust, and `none` removes the checks. Three limits to know:

- **Jobs you route to run directly on the Mac (`runtime: host`) are not isolated.** Use that only for code you trust.
- **`runners_per_vm` above 1 is weaker than one job per VM.** Under `strict` it works only for macOS VMs on GitHub (not
  scale sets), Gitea and Forgejo. Those jobs share a kernel, disk and temporary folders, and one can see another's
  command-line arguments. [What else stays open](/guide/isolation#several-strict-runners-in-one-vm).
- **On a Linux machine, Docker jobs share the machine's own kernel.** That is weaker than a VM.

[Isolation](/guide/isolation) has the details.

## Tasks: your own scripts, on a schedule

A task is a command kinhin runs for you, on a schedule or when you ask. On a Mac, each run gets a fresh VM by default:

```bash
kinhin task add nightly --run 'sw_vers' --cron "0 3 * * *"
kinhin task run nightly
kinhin task logs nightly
```

Schedules need the kinhin daemon (`kinhin daemon install`). The app has a Tasks page too, with a gallery of ready-made tasks.

- `kinhin task analyze PATH` reads a script or project folder and suggests the settings.
- `kinhin task check NAME` runs the task once and says which tools are missing.
- Secrets are stored in your Keychain (on Linux, in a file only you can read), and each run reads them as files.
- Tasks and CI jobs share the machine's capacity, first come, first served.

If a VM is more than you need, a task can also run in:

- **An Apple container**, with `runtime: container`.
- **Docker**, with `runtime: docker`. On a Mac this needs `isolation: shared`.
- **A sandbox on the machine itself**, with `runtime: sandboxed`. It uses your installed tools and can be held to a list of
  hosts. On a Mac it runs as a separate, hidden macOS user, so it cannot read your home folder. Create those users once:

  ```bash
  sudo "$(command -v kinhin)" sandbox setup
  ```

The sandbox and Docker are weaker than a VM, because they share a kernel with something else. You can run a sandboxed task
as your own user, but then it can read the environment variables of your other programs, so on a Mac an administrator has
to [allow it](/guide/isolation#tier-b-the-task-sandbox) first. `xcodebuild` does not work as the hidden user; use a VM for it.
[Tasks](/guide/tasks) covers all of this.

## kinhin on Linux

There is now a kinhin command line for Linux, on arm64 and x86_64. CI jobs run in Docker. Tasks run in Docker or the
sandbox. There is no Linux app, and no VMs, so macOS jobs still need a Mac. It needs Ubuntu 22.04, Debian 12 or newer.

On Ubuntu, `kinhin setup repair docker` can install Docker; it shows the commands and asks first. Tokens are kept in a file
only you can read, and kinhin offers to encrypt it. [Set it up](/guide/install#linux).

## Three more forges supported

These were experimental in beta 9. Each has now run real jobs against the real service, though not on every runtime:
[What has been run](#what-has-been-run) says which.

- **Azure DevOps Services.** To start from zero runners, the agent pool needs an
  [offline placeholder agent](/guide/forges/azuredevops#empty-pools). Without one, Azure fails the job at once and kinhin
  starts nothing. A hostile job can still stop other jobs in its pool from running, so give code you do not trust a pool of
  its own.
- **Buildkite.** Create a self-hosted queue in your cluster first. Under `strict`, each agent gets a token for one job, not
  your cluster's token. [Set it up](/guide/forges#buildkite).
- **Bitbucket Cloud.** Under `strict` the runner and its credential stay on your Mac, and each step gets a fresh macOS or
  Linux VM or Apple container. On a Linux host the runner stays on the host in a sandbox, and each step gets a fresh Docker
  container ([how](/guide/forges/bitbucket#docker-steps-on-a-linux-host)). Docker on a Mac and jobs directly on the Mac need
  `isolation: shared`, where a job can read its runner's credential and take more work with it, so serve only code you
  trust there. Bitbucket fails a step when no runner is online, so also set `min_runners: 1` and
  `max_runners: 2`. If you have a Bitbucket runner image from beta 9, rebuild it.
  [Set it up](/guide/forges#bitbucket-pipelines).

## Smaller changes

- **Updating.** `kinhin update` updates kinhin from the terminal, and later app updates wait for running jobs when the app
  runs the fleet.
- **Installing.** You can use Homebrew, npm or `npx kinhin`, or install the
  [command line without the app](/guide/install#ways-to-install).
- **Tools.** `kinhin toolchains add` [adds a tool](/guide/toolchains#add-a-tool-to-running-runners) without rebuilding the
  image.
- **Disk.** `vm.disk_gb` grows a VM's disk, and `tart_cache:` limits Tart's download cache.
- **Idle runners.** After 10 quiet minutes, [healing](/guide/healing) (the part of kinhin that fixes fleet problems) now
  deletes warm VMs and idle runners above your minimums. Set `healing.idle_reclaim: off` to keep them.
- **The app** works in a window as narrow as 650 points.
- **Fixed:** **Skip** and **Requeue** work on GitHub. A GitHub job that asks only for a pool's own label gets a runner. A
  Gitea or Forgejo runner is no longer deleted while its job runs.

The [changelog](https://github.com/RabinApps/kinhin/blob/develop/CHANGELOG.md) has every item.

## What has been run

This is what I ran against the three newly supported forges:

| Forge | Runtime | Isolation | Not run yet |
| --- | --- | --- | --- |
| Azure DevOps Services | Apple `container`, Tart macOS and Linux VMs, and Docker | `strict` (and `shared` on Apple `container` and Docker) | Docker on a Linux host, Azure DevOps Server, several Macs on one pool, real application builds |
| Buildkite | Apple `container` and Tart macOS and Linux VMs | `strict` | Docker, `shared`, a hostile job that tries to take another job |
| Bitbucket Cloud | Docker and Apple `container` | `shared` | VMs under `shared`, jobs directly on the Mac, a workspace-wide account |
| Bitbucket Cloud | Tart macOS and Linux VMs and Apple `container` | `strict` | Two runners at once, a hostile job that attacks the runner on the Mac |

[What has been tested](/guide/forges#what-has-been-tested) covers the other forges.

**Isolation.** I wrote attack tests, with Claude agents I directed, that try to break out of each kind of isolation. The
full set, 90 tests, ran again on this release on December 21, and every test passed. Some weaknesses are known and still open. The tests do not cover jobs run directly on the Mac, other devices on the
network, or a physical Linux machine. A pass means these attacks failed, not that none can work.
[What is verified](/guide/isolation#what-is-verified) has the full list, open weaknesses included.

**Not run yet:** installing Docker with `kinhin setup repair docker` on a real Ubuntu machine, the full end-to-end suite on
this release, and a long-running soak test.

## Try it

Install it, or update an idle beta 9, with:

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
```

On a Mac you need Apple Silicon, about 60 GB of free disk and an access token for your forge. The app needs macOS 15; VMs and
Apple `container` need macOS 26. The [Quick start](/guide/quick-start) goes from install to a running fleet, and the release
is on [GitHub](https://github.com/RabinApps/kinhin/releases/tag/v0.0.1-beta-10).

## What comes next

Before v0.1.0: mixed fleets on one pool, a nightly end-to-end run on a dedicated Mac, and a release candidate with a long
soak test ([beta roadmap](/guide/beta-roadmap)).

After that, kinhin moves off Swift, which ties it to the Mac:

- **A Rust core and CLI**, for speed: a faster `kinhin` command and daemon, and one engine for macOS, Linux and Windows.
- **One Flutter app** for macOS, Linux and Windows, from one design.
- **A small Swift helper** on the Mac, for the Keychain and other Apple-only APIs.

You will not have to migrate. `config.yaml`, state, tokens and images keep working, the commands and their output stay
the same, and the new engine arrives as an opt-in beta beside the current one. It is a plan: no Rust or Flutter code is in
this release. The longer story of how kinhin got here and where it is going is
[pinned in Announcements](https://github.com/RabinApps/kinhin/discussions/305).

## Where I need help

1. **Upgrades.** Did anything get lost, or did the daemon fail to start?
2. **`strict` on your projects.** What could a job not reach that it needed?
3. **Azure DevOps, Buildkite and Bitbucket.** Run a real project on a runtime I have not tried.
4. **Linux.** Try it on a physical machine, and tell me which distribution.
5. **Tasks.** Run `sandbox setup` on a Mac and tell me whether a sandboxed task found its tools.

One real report is valuable, including when it fails. Open a
[forge or runtime report](https://github.com/RabinApps/kinhin/issues/new/choose) and attach the output of
`kinhin doctor --bundle`. Look through it first: secrets are masked, but not perfectly.

## Thank you

Thank you for installing the betas and reporting what you find, and to the contributors whose pull requests are in this release.
If kinhin saves you CI minutes, you can [support it](/guide/support).

_Alex_
