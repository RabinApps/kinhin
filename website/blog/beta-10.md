---
date: "2026-12-21"
title: "Beta 10: strict isolation by default, Linux support, and sandbox users for tasks"
description: The tenth public beta of kinhin, the mindful CI for your Mac and Linux. What is new in beta 10, the breaking changes to check before you upgrade, what has been run, what has not, and where I need your help.
sidebar: false
aside: false
---

# Beta 10: strict isolation by default, Linux support, and sandbox users for tasks

_Monday, December 21, 2026 · Alex Rabin_

**kinhin** watches your CI queue and, for each queued job, starts a fresh VM or container on your Apple Silicon Mac,
registers a one-job runner, lets it run, then deletes it. By default nothing idles and nothing is left over; the
exceptions are runners you keep with `min_idle` and the Docker caches. It is free, open source (Apache-2.0), and sends
no telemetry unless you point it at your own OpenTelemetry server.

Beta 10 is about what a job can reach. A runner is a VM or container that runs someone's code, and until now the default
let that code reach more than it needed to. **This release has breaking changes**, and they are in
[Upgrading](#upgrading), which I would read first. This post covers what is new, what has been run, and what has not.

Beta 10 also adds **Linux host support**: tasks run in Docker or in a sandbox on a Linux
machine, one command installs Docker on Ubuntu, and there is a Linux CLI. [Linux](#linux) and
[Tasks in Docker, and tasks on Linux](#tasks-in-docker-and-tasks-on-linux) come right after the isolation default.

## What is new

### `isolation:` is on, and `strict` is the default

`isolation:` is new, and unset it means `strict` for every runner VM and container. Under `strict`:

- Each VM runs one job unless you raise `runners_per_vm`, with no shared toolchain cache and no `runner_user_sudo`.
- Tart VMs go through Softnet and cannot reach ports on your Mac other than DNS and DHCP.
- Apple containers (and Docker containers on a Linux host) each get their own network and a firewall that allows public
  IPv4 addresses only, with public DNS. They cannot reach your Mac, your LAN, VPN or Tailscale addresses, or each other.
- Gitea and Forgejo runners register as ephemeral, a GitLab runner's token is revoked before the job's first stage, and a
  Buildkite agent takes one job with a job token. An Azure DevOps job waits in its guest until
  its agent is closed to other jobs. Bitbucket cannot offer one job per credential, so kinhin starts no runner for a
  Bitbucket account under `strict`; set `isolation: shared` for it to keep running.

`isolation: shared` keeps the old behaviour, and `none` removes the checks. Read
[Isolation](/guide/isolation) for what each tier does and does not stop, including a table of what has been attacked
live and what has not.

### Linux

- `kinhin setup repair docker` installs Docker on Ubuntu 22.04, 24.04 and 26.04 from Ubuntu's packages. It shows the
  `sudo` commands and runs them only after a yes. The `docker` group is like root, so the command says when a new login
  or a restart is needed. On other distributions it gives a link to Docker's install page.
- On Linux, storing a token or secret at a terminal asks whether to encrypt the file. Enter means yes. kinhin seals the
  key with `systemd-creds` where that works. A sealed key cannot be read on another machine or after a reinstall, and the
  command says so. Scripts are not asked.
- On Linux, `kinhin task analyze` suggests `runtime: docker`, not a macOS VM.
- `kinhin doctor` warns about Docker Desktop and runc versions with container escapes that are fixed upstream, and shows
  the age of the kernel Apple containers boot.
- A task that runs `kinhin-toolchain install` can use the tools it installed in the rest of its run.

### Tasks in Docker, and tasks on Linux

A task can now run in Docker. Say `runtime: docker`, or choose **Docker** under **Isolation** in the New Task sheet:

```yaml
tasks:
  - name: link-check
    runtime: docker
    isolation: shared        # needed on a Mac; leave it out on a Linux host
    image: "ubuntu:24.04"
    run: ./check-links.sh
```

Each run gets a fresh container that is deleted afterwards, with no folder of yours, no Docker socket and a firewall that
allows public IPv4 addresses only. It is weaker than a VM, because it shares a kernel: with your other Docker containers
on a Mac, and with the host itself on Linux.

Docker is one more choice. VMs, Apple containers and the sandbox work as before, and a VM is still the default. Sandboxed
tasks now run on a Linux host too, with `isolation: shared`. [Sandbox or Docker](/guide/tasks#sandbox-or-docker) compares
the two.

| | Mac | Linux host |
| --- | --- | --- |
| Default | a fresh VM | none: there are no VMs, so a task names Docker or the sandbox |
| Docker | with `isolation: shared` | with `strict` or `shared` |
| Sandbox | under `strict` as its own macOS user, or under `shared` as you once an administrator [allows it](#the-task-sandbox-tightened) | only under `shared`, as you |

[Mac and Linux](/guide/tasks#mac-and-linux) has the full list.

### More than one runner in a strict VM

`runners_per_vm` (1 to 8, default 1) works under `strict` too: a macOS Tart VM hosts that many runners, each its own guest user, so
`strict` no longer halves the macOS jobs Apple's two-VM limit allows. It is weaker than one job per VM: the jobs share
the VM's kernel, disk, temporary directories and remote-host network, and [Isolation](/guide/isolation#several-strict-runners-in-one-vm)
says what that leaves open. `kinhin doctor` warns while it is on. GitHub (not scale sets), Gitea and Forgejo only. A pf `rdr` gatekeeper refuses a runner user's local TCP and UDP connections (IPv4 and IPv6, loopback and the VM address) to a socket another runner user owns, after a startup probe; own-user loopback and admin or system traffic still work. Linux VMs and containers keep one runner each under `strict`.

**Coming from beta 9 with `runners_per_vm` above 1?** Those jobs used to run as one `admin` user with `sudo`. They still
share a macOS VM, but each is now its own user without `sudo` or Homebrew installs. If a job needs those, set
`runners_per_vm: 1`.

### A separate macOS user for sandboxed tasks

A [task](/guide/tasks) with `runtime: sandboxed` and `isolation: strict` now runs as its own hidden macOS user, so it
cannot read your processes' environment or your home folder. One command makes the users, and copies Node, ripgrep
and `srt` where they can be read:

```bash
sudo "$(command -v kinhin)" sandbox setup
```

`kinhin sandbox status` says whether it worked, the app's Isolation page and New Task sheet show the same, and nothing in
the app ever runs `sudo`. Without the users, a strict sandboxed task is refused.

### The task sandbox, tightened

The hostile tests listed seven attacks on the task sandbox that worked. Four of them need the task to run as your own
user (`isolation: shared`), and the other three are closed in this release.

- **Sandboxing a task as your own user is off until an administrator turns it on.** Such a task can read the variables
  and arguments of your other programs, and with the `xcode` profile it also reaches `launchd` and your temp folder.
  macOS gives me no way to stop that, so on a Mac the task is now refused until you allow it:

  ```bash
  sudo "$(command -v kinhin)" sandbox allow-own-user    # refuse-own-user turns it off again
  ```

  The app has the same switch on its Isolation page, and macOS asks for an administrator's name and password. The
  answer is a file only root can write, not a key in `config.yaml`, so a task or anything else running as you cannot
  turn it on. It governs what kinhin starts, not what a program already running as you starts by itself.
- **Shared memory between runs is refused**, under every profile and for sandbox users. One run could leave a message
  there for another.
- **`inspect_tls: true`** makes the sandbox decrypt HTTPS to the hosts in `network:` and refuse a request meant for
  another site the same server hosts (a shared CDN, for example). It is off by default, because programs that pin
  certificates stop working. `kinhin task add --inspect-tls` sets it, and the New Task sheet has an **Inspect HTTPS**
  checkbox. [Inspecting HTTPS](/guide/tasks#inspecting-https) has the details.
- **A git hook a task plants stays in its run.** A task can still write one by renaming `.git`, but nothing runs git
  there from outside, artifacts leave `.git` out, and the run's folder is deleted.

The Isolation page no longer says "some sandbox attacks succeed". Its banner is neutral while own-user sandboxes are
off and a warning that names the limits while they are on, and an info button lists what a sandboxed task can still
reach.

### Tasks: start from a folder, check, and keep secrets

- `kinhin task analyze PATH` (and **New Task → Choose a File or Folder…**) reads a folder or script and fills in the
  name, `run`, runtime, image, isolation, profile, timeout and network.
- `kinhin task check NAME|PATH` runs the task once and says which of its tools were found or missing.
- `kinhin task secrets list|check|rotate|delete` and `kinhin task set-secret ITEM --from-file PATH` manage the Keychain
  items behind `secrets:`. A run reads each as a file in
  `$KINHIN_SECRETS_DIR`; an entry with `env: true` is also set as an environment variable, which needs `isolation: strict`.
- The **New task** sheet is one smooth scrolling column: environment variables and secrets are separate rows with masked
  values and a reveal button while you type, and secrets go to the Keychain. The Tasks flow and sheet are translated
  into all seven app languages.

### Azure DevOps is supported

Azure Pipelines is no longer experimental on Azure DevOps Services, and it runs under `strict`. A job can read its
agent's credential, so kinhin holds each job until Azure confirms that its agent is disabled. I ran a hostile job against this on
real Azure, on apple/container, and it could not take the next job. It can still stop other jobs in its pool from running, so give
code you do not trust a [pool of its own](/guide/forges/azuredevops#how-strict-serves-azure-devops).

To scale from zero the agent pool needs an [offline placeholder agent](/guide/forges/azuredevops#empty-pools): without one, Azure
fails the job at once and kinhin starts nothing. What I have and have not tested is under
[What has been run](#what-has-been-run).

### Buildkite is supported

Buildkite is no longer experimental. Under `strict`, kinhin reserves one job through Buildkite's Stacks API and gives the
agent a token for that job, never the cluster's agent token. It has run on real Buildkite, on apple/container under `strict`
only. The other runtimes and `isolation: shared` have not been run, and neither has a hostile job that tries to take another
job with its agent's token. [Set it up](/guide/forges#buildkite).

### Bitbucket Pipelines is supported, with `isolation: shared`

Bitbucket is no longer experimental, so every forge kinhin knows is now supported. It has run on real Bitbucket Cloud, on
Docker. Two things differ from the other forges:

- The default, `strict`, starts no runner for it: a job can read its runner's credential and take more steps with it. Set
  `isolation: shared` for code you trust.
- Bitbucket fails a step at once when no runner is online, so kinhin cannot scale from zero. Set `min_runners: 1` and
  `max_runners: 2`: kinhin then keeps a used runner until its replacement is online.

[Set it up](/guide/forges#bitbucket-pipelines).

### Install and update

`kinhin update` updates kinhin, `kinhin daemon restart` waits for running jobs and tasks, and there are new ways to
install: `install.sh --cli-only`, `npx kinhin`, `npm i -g @kinhin/cli` and the Homebrew cask and formula. There is a
Linux CLI too. See [Ways to install](/guide/install#ways-to-install).

### Smaller changes and fixes

- The app window can be as narrow as 650 points, and its sidebar folds to icons below 860.
- A hostile-input review of the host side: bounded and validated forge replies, redirects, daemon socket, state files,
  imports and logs, and more secrets masked in the support bundle. The changelog lists each.
- GitHub **Skip** and **Requeue** work, and a job in progress inside a run GitHub reports as queued is shown.
- `kinhin daemon restart` fails, naming the last daemon error, when the new daemon never answers.
- `kinhin mcp` answers each request as it arrives.

The [changelog](https://github.com/RabinApps/kinhin/blob/develop/CHANGELOG.md) has every item.

## Upgrading

Check these before you update. Each has a one-line way back.

- **`isolation: strict` is the default.** Jobs on Tart VMs need `softnet` installed or the VM does not boot. To keep the old
  behaviour, set `isolation: shared`, fleet-wide or per account.
- **Containers lose private-network access.** A self-hosted forge, registry or mirror on a private address is out of reach
  from an Apple container under `strict`, and `kinhin doctor` names the account. Use `isolation: shared` for it.
- **Some runners are no longer started.** Bitbucket accounts, Gitea servers older than 1.24 and Forgejo older than 15 get
  no runner under `strict`, because a job there could use its runner's credential to take another job. Their jobs wait and
  nothing fails; `kinhin doctor` names them. Upgrade the Gitea or Forgejo server; for Bitbucket set `isolation: shared` if
  you trust the code ([why](/guide/isolation#forges-strict-refuses)).
- **`container.flags` that widen access, Docker-in-container pools and the Docker runtime on macOS** are refused under
  `strict`.
- **Sandboxed tasks need the sandbox users.** Run `sudo "$(command -v kinhin)" sandbox setup` once.
- **A task sandboxed as your own user is refused on a Mac.** That is `isolation: shared` with the sandbox. Move such a
  task to `isolation: strict` with `runtime: sandboxed`, or allow it with
  `sudo "$(command -v kinhin)" sandbox allow-own-user` or the switch on the app's Isolation page. Linux hosts are not
  affected.
- Update from beta 9 in the app, or install over it when no jobs are running. **The first update from beta 9 does not wait
  for running jobs**, because the app doing the update is the old one. Update when the fleet is idle.

## What has been run

**Run** means it was executed for this release. **Not yet** means it has not been, and I am not claiming it.

- **Run:** the unit suite and the repository's release checks (`scripts/check.sh`), and the website checks, on the release
  commit.
- **Run:** ThreadSanitizer on the release commit (`scripts/tsan.sh`).
- **Run:** every live hostile suite (`scripts/hostile.sh`): 55 tests in 11 suites, 0 failures, 0 skipped. They attack the
  task sandbox, the sandbox user, `runner_sandbox`, `strict` Tart and container networking, the Docker firewall and
  several runners in one VM, listed in [what is verified](/guide/isolation#what-is-verified).
- **Run (December 19):** the live sandbox suites again, as my own user and as a sandbox user, after the shared-memory
  rule, `inspect_tls` and the own-user switch: 60 tests, 0 failures. Two were skipped because they need a guest image
  that was not set up, so this is not a full `scripts/hostile.sh` run. By hand, with `inspect_tls: true`, `git clone` over
  HTTPS and `npm install` worked and a request for another host got status 421; an own-user sandboxed task was refused and
  a strict one ran as the sandbox user.
- **Not yet:** turning the own-user switch on for real. The administrator prompt and the allowed path are covered only
  by tests that use a stand-in file. I have not checked whether the prompt offers Touch ID.
- **Not yet:** `inspect_tls` on a Linux host.
- **Run, but not on the release commit:** hostile Docker tasks on a Mac and in an Ubuntu 24.04 VM, and hostile sandboxed
  tasks in that VM. None of the attacks worked in the final runs. A physical Linux machine was not attacked.
- **Run:** several runners in one VM, on a real macOS 26.6.2 VM and an Ubuntu VM (`ghcr.io/cirruslabs/ubuntu:latest`). The admin password lock, a sibling's files and processes, and cleanup of a finished runner held. The macOS pf `rdr` gatekeeper was installed and probed, then attacked live: sibling TCP and UDP connections failed on IPv4, IPv6 and the VM address, including proxy-alias source spoofing, destination-alias and UDP source spoofing, while own-user loopback and admin controls passed. Found and left open: a runner user can see the other's command-line arguments, and on macOS can restart the other's and the admin user's `launchd` jobs; port squatting, connection-table exhaustion and remote-host traffic remain shared. The first live run also found a real bug (the lock failed on a macOS user with a SecureToken), fixed in this release.
- **Run:** one pipeline job on Azure DevOps Services (December 18), with `isolation: shared`, Apple container and a placeholder
  agent in the pool. kinhin scaled from zero, the runner took the job in under 30 seconds, the job ran for over 4 minutes and
  succeeded, and the instance was deleted when the engine stopped.
- **Not yet:** Azure DevOps Server, several Macs on one Azure pool, real application builds there, the Docker runtime in that
  test, and the rest of the Azure end-to-end lane.
- **Run:** jobs on Buildkite (December 18, free plan, one cluster with a self-hosted queue), under `strict` on Apple
  container, scaled from zero. A job ran in a fresh container that was gone afterwards, a failing job was reported failed
  and the next still ran, and result and run time reached telemetry, also for a job shorter than the poll interval.
- **Not yet:** Buildkite on Docker or Tart, Buildkite with `isolation: shared`, and a hostile Buildkite job
  that tries to take another job with its agent's token.
- **Run:** jobs on Bitbucket Cloud (December 19, one repository), with `isolation: shared` on Docker. A job
  ran in a fresh container that was gone afterwards, a failing job was reported failed and the next still ran, a runner
  stayed online until its replacement was, and job times reached telemetry.
- **Not yet:** Bitbucket on apple/container, Tart (macOS and Linux VMs) and the host runtime, and a workspace-wide Bitbucket account.
- **Not yet:** a Docker install from `kinhin setup repair docker` on a real Ubuntu machine.
- **Not yet:** the sealed-key path with systemd 257, in a container. I have no record that it ran.
- **Not yet:** an upgrade from beta 9 with real state, or the in-app update from beta 9.
- **Not yet:** the full end-to-end suite on this release. It runs only in CI.
- **Not yet:** a long-running soak test.

Multi-account fleets and the nightly end-to-end run, which the roadmap had under beta 10, move to a later beta.

## Try it

The release is published on [GitHub](https://github.com/RabinApps/kinhin/releases/tag/v0.0.1-beta-10). Install it with:

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
```

You need an Apple Silicon Mac on macOS 15 or newer with about 60 GB of free disk and an access token for your forge. The
[Quick start](/guide/quick-start) goes from install to a running fleet.

## Where I need help

1. **`strict` on your projects.** Run a real job under the new default and tell me what it could not reach that it needed.
2. **Private forges and mirrors.** If a container could not reach your forge, tell me where it lives and what `kinhin doctor` said.
3. **Sandboxed tasks.** Run `sandbox setup` on a clean Mac and tell me whether the tools and users were found. If you
   turn on own-user sandboxes or `inspect_tls`, tell me what the prompt looked like and which programs stopped working.
4. **Several strict runners.** Try `runners_per_vm: 2` with macOS VMs on a project you trust and tell me what broke.
5. **Upgrades.** Going from beta 9, tell me whether anything was lost or the daemon failed to start.

One real report is valuable, including when it fails. Open a
[forge or runtime report](https://github.com/RabinApps/kinhin/issues/new/choose) and attach the output of
`kinhin doctor --bundle` after a glance through it, since it is redacted but not perfect.

## Hostile test verification

The attack suite was built with Claude agents, which I directed. The first hostile-job suite landed on 9 December (`372af7c8`, Claude Sonnet 5.5). Attacks were added and fixed through 11 December. On 16 and 17 December, Claude Fable 5.2 and Claude Opus 4.8 agents wrote the guest-agent, VM-network, kernel and hypervisor probes (`7466f0cb`, `560dd8af`, `07a67f3c`, `db32c326`, `0eba94d6`). The commit trailers name the model that co-wrote each change; they do not show who ran which attack.

I ran `scripts/hostile.sh` on December 16 with the fleet stopped. It fails if any attack skips. All 11 suites ran: 55 tests,
0 failures, 0 skipped, in about 20 minutes on one Mac. That run was on the 16 December tip. Commits after it, such as `95f96125`, `0ce29418` and `db32c326`, are not covered by it, and a final run is pending.

The guests were a macOS 26.6.2 VM, an Ubuntu VM, and `ubuntu:24.04` in Apple containers and in Docker. Docker ran in Docker
Desktop's Linux VM, not on a Linux host. The tests attack decoys they make themselves. They did not attack host routes, real
forges or agents, or other devices on the LAN.

An earlier run, with 48 tests, passed too. I then added more attacks, and they found a hole: in a macOS VM with several
runners, a job's user could connect to Tart's guest agent, which runs commands as `admin`. It is fixed in this release, by
[turning the agent off in those VMs](/guide/isolation/macOS-VM-runner-hardening#guest-agent), along with two smaller gaps
in what is cleaned up after a job or task. The run above includes those attacks and fixes.

On 19 December, Claude Fable 5.2 closed three of the sandbox attacks that still worked and put the own-user sandbox
behind an administrator switch (`db6c00e0`, `a5920799`). The sandbox suites ran again after that; the full
`scripts/hostile.sh` run on the release commit is still pending.

A pass means these attacks failed, not that no attack can work. What I know is open is under
[What has been run](#what-has-been-run) and in [what is verified](/guide/isolation#what-is-verified).

## Thank you

Thank you for installing the betas and reporting what you find, and to the contributors whose pull requests are in this release.
kinhin is free and Apache-2.0. If it saves you CI minutes, you can [support it](/guide/support).

_Alex_
