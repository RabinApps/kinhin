---
date: "2026-12-04"
title: "Beta 9: size your runners, run a job wherever there is room, and bake tools into images"
description: The ninth public beta of kinhin, the mindful CI for your Mac. What is new in beta 9, what changes when you upgrade, what has been run, what has not, and where I need your help.
sidebar: false
aside: false
---

# Beta 9: size your runners, run a job wherever there is room, and bake tools into images

_Friday, December 4, 2026 · Alex Rabin_

**kinhin** watches your CI queue and, for each queued job, starts a fresh VM or container on your Apple Silicon Mac,
registers a one-job runner, lets it run, then deletes it. By default nothing idles and nothing is left over; the
exceptions are runners you keep with `min_idle` and the Docker caches. It is free, open source (Apache-2.0), and sends
no telemetry unless you point it at your own OpenTelemetry server.

Beta 9 is about getting more out of one Mac: how big each runner is, where a job may run, and what is already installed
when it starts. There is one change to check before you upgrade, in [Upgrading](#upgrading). This post covers what is
new, what has been run, and what has not.

## What is new

### Change the size of a runner

Until now you edited `config.yaml` by hand. Now:

```bash
kinhin runtimes size
```

```bash
kinhin runtimes size docker --cpu 4 --memory 8
```

```bash
kinhin runtimes size appleContainer --pool big --cpu 8 --memory 16
```

It covers Tart VMs, Apple containers (including a named pool) and Docker. Running instances keep the size they started
with, kinhin counts each one at that size, and an idle warm VM of the old size is replaced. This changes CPUs and
memory only: **it does not change disk size**, and the app has no new size controls yet. See
[Instance size](/guide/runtimes#instance-size).

Apple container's Docker build cache volumes were fixed at 64 GB. `build_cache_gb` now sets the size of new ones; an
existing volume keeps its size. See [Build cache size](/guide/runtimes#build-cache-size).

### Run a job wherever there is room

With `placement:` turned on, a job can ask for `kinhin`, `kinhin-linux`, `kinhin-macos` or a size such as
`kinhin-large`, and any container or VM with room may take it. It covers GitHub classic runners, Gitea, Forgejo and
GitLab. GitHub scale sets, Azure Pipelines, Buildkite and Bitbucket are not covered. It is off by default; see
[General names](/guide/scaling#general-names-run-a-job-wherever-there-is-room).

### Borrow the share another runtime is not using

In a mixed fleet each runtime has a share of the Mac, even while another share sits idle. `runtimes.borrow_idle` lets
Apple container and Docker runners use what is left over. Nothing is stopped to give the room back, so a job that
arrives late waits for a runner to finish. It is off by default; see [Borrow idle share](/guide/runtimes#borrow-idle-share).

### Tools baked into images

`toolchains:` now works on images, not only on projects: the default image, `images:`, `docker:`, `container:` and
`container.pools:`. `kinhin image prepare` bakes the tools in, and a `tool@version` gives Tart images and container
pools labels a job can ask for. A pool can also have its own `provision_script`. See
[Toolchains in images](/guide/toolchains#toolchains-in-images) and the
[runner image recipes](/guide/runner-images).

### Smaller changes and fixes

- Live step output now works for non-ephemeral runners and for VMs with `runners_per_vm` above 1.
- The Current jobs card has a **View job** button on each row.
- Editing in the app no longer drops `provision_script`, no longer turns a disabled container pool back on, and no
  longer adds a second section under a commented `container:` or `docker:` line.
- `kinhin image update` reports a local or private Linux image as `not tracked`. This closes the known gap from beta 8.
- Azure Pipelines, Buildkite and Bitbucket Pipelines are [experimental](/guide/forges#experimental-forges) until
  further notice, with no release date.

## Upgrading

- **Check for a top-level `toolchains:` block.** If your config still has one left over from an old version, it used to
  be an error. It now bakes into the default image at the next `kinhin image prepare`.
- Everything else new is opt-in. No config change is needed.
- Update from beta 8 in the app, or install over it when no jobs are running. Updating restarts the daemon onto the new
  build and **interrupts its running jobs**, so update when the fleet is idle.

## What has been run

**Run** means it was executed for this release. **Not yet** means it has not been, and I am not claiming it.

- **Run:** the unit suite and the repository's release checks (`scripts/check.sh`), the website checks, and
  ThreadSanitizer (no reports), before the version change.
- **Run:** `kinhin runtimes size` against a scratch config file: listing, changing Docker's size, and refusing bad values.
- **Not yet:** a resized VM or container on a live fleet, including replacing a warm VM of the old size.
- **Not yet:** `build_cache_gb` creating a real Apple container volume.
- **Not yet:** `placement:`, `borrow_idle` and image toolchains on a live fleet for this release.
- **Not yet:** an upgrade from beta 8 with real state, or the in-app update from beta 8.
- **Not yet:** the full end-to-end suite on this release. It runs only in CI.
- **Not yet:** a long-running soak test.

Multi-account fleets and the nightly end-to-end run, which the roadmap had under beta 9, move to beta 10.

## Try it

The release is published on [GitHub](https://github.com/RabinApps/kinhin/releases/tag/v0.0.1-beta-9). Install it with:

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
```

You need an Apple Silicon Mac on macOS 15 or newer with about 60 GB of free disk and an access token for your forge. The
[Quick start](/guide/quick-start) goes from install to a running fleet.

## Where I need help

1. **Resizing.** Change a size while jobs are running and tell me whether `kinhin status` and the next runners matched.
2. **Placement.** Use `runs-on: kinhin` for a job that can run anywhere and tell me where it landed.
3. **Borrowing.** Turn on `borrow_idle` and tell me whether any job waited longer than you expected.
4. **Image toolchains.** Bake a tool into a pool and tell me whether the first job found it.
5. **Upgrades.** Going from beta 8, tell me whether anything was lost or the daemon failed to start.

One real report is valuable, including when it fails. Open a
[forge or runtime report](https://github.com/RabinApps/kinhin/issues/new/choose) and attach the output of
`kinhin doctor --bundle` after a glance through it, since it is redacted but not perfect.

## Thank you

Thank you for installing the betas and reporting what you find, and to the contributors whose pull requests are in this release.
kinhin is free and Apache-2.0. If it saves you CI minutes, you can [support it](/guide/support).

_Alex_
