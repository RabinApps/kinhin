# Beta roadmap to v0.1.0

What is supported today, and the milestones between the current beta and the **v0.1.0** release.

[← Back to README](../README.md) · [Forge support](forges.md#what-has-been-tested)

<!-- docs-sync:begin release-line -->
kinhin is in beta (`v0.0.1-beta-10`).
<!-- docs-sync:end release-line -->

The beta supports **GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps Services, Buildkite and Bitbucket Pipelines**. Milestones are ordered by what has to be true, not by date.

## Where we are

| Area | State |
| ---- | ----- |
| GitHub Actions | Supported; live-tested on Tart macOS VMs and apple/container |
| Gitea, Forgejo, GitLab CE | Supported; live-tested on every runtime by the [end-to-end suite](e2e-testing.md) |
| Azure Pipelines | Supported on Azure DevOps Services, also under `isolation: strict`. End-to-end tests on apple/container and Tart macOS and Linux VMs, not the whole suite ([what was tested](forges.md#azure-pipelines)) |
| Buildkite | Supported; live-tested on apple/container and Tart macOS and Linux VMs under `isolation: strict`. Docker, `isolation: shared` and a hostile job using its agent's token have not been run ([what was tested](forges.md#buildkite)) |
| Runtimes: Tart macOS and Linux VMs, apple/container, Docker, host mode | Live-tested |
| Bitbucket Pipelines | Supported. `isolation: strict` serves Tart macOS and Linux VMs and apple/container, live-tested; Docker and the host need `isolation: shared`, live-tested on Docker and apple/container. Tart under `shared` and the host runtime have not been run ([what was tested](forges.md#bitbucket-pipelines)) |
| Isolation | `strict` is the default. Hostile tests cover the tiers ([what is verified](isolation.md#what-is-verified)); several runners in one VM (`runners_per_vm`) were attacked live on macOS 26.6.2 and Ubuntu (open: process arguments, `launchctl kickstart`; macOS sibling TCP/UDP traffic refused by the pf `rdr` gatekeeper, Linux network stack shared). `scripts/hostile.sh` passed end to end with nothing skipped on December 21 |
| ThreadSanitizer | Clean on beta 4 and re-run for beta 10 (`scripts/tsan.sh`, 0 failures, 0 ThreadSanitizer reports) |
| Long-running soak test | Not done |
| In-app updater | Ships in beta-3; not yet exercised by a published release updating itself (needs the next release) |
| Outbound alerts | Opt-in webhook for fleet problems; unit-tested, not yet run against a real Slack, Discord or ntfy endpoint. See [Alerts](alerts.md) |
| Telemetry | Opt-in OpenTelemetry (off by default; exports only to a server you configure). See [Telemetry](telemetry.md) |

## Milestones

### beta-1: first public beta

- GitHub, Gitea, Forgejo and GitLab CE supported. Gitea, Forgejo and GitLab CE live-tested on every runtime; GitHub on
  Tart macOS VMs and apple/container.
- Menu bar app, CLI and LaunchAgent daemon released, signed and notarized.
- Docs, forge reference and the forge-report issue template published.

### beta-2: hardening the supported forges

- Fixes from beta testers' real projects.
- The GitHub lane of the end-to-end suite running against a throwaway repository.
- The e2e suite running nightly on a dedicated Mac.
- Exercise the in-app updater against a published release.

**Exit:** no open bugs that lose a job or leak a runner on a supported forge.

### beta-3: updater, restart safety and localization

- The in-app updater installs updates itself (Sparkle, EdDSA-signed feed).
- A restart no longer registers a VM again while its runner is still on the forge.
- Ollama as a healing advisor, camera and karaoke captions for videos, and the app in seven more languages.
- Azure Pipelines labeled experimental.

### beta-4: telemetry, macOS 27 images and reliability

- Opt-in OpenTelemetry: metrics, traces and logs over OTLP, a Prometheus endpoint, `kinhin telemetry status` and a menu bar card.
- The macOS 27 Golden Gate base images and digest-pinned base images.
- Install and reliability fixes: the daemon's LaunchAgent path, `vm.cpu` and `vm.memory_gb` on Tart, warm-pool counting, and
  every running job shown on multi-runner VMs.
- Linux runners (Apple container and Docker) no longer carry the `macos` label.

### beta-5: Apple container pools, Docker and amd64

- `container.pools:` splits Apple container into named pools with their own image, size, labels and idle floors, shown and edited in the app.
- `container.docker: true` runs Docker inside container runners, with a Docker Hub pull-through cache kinhin runs for them.
- `container.platform: linux/amd64` runs x86_64 Linux runners under Rosetta.
- `min_idle` keeps idle registered runners per pool and per Tart image.
- `kinhin image prepare --container` bakes as layers on the base image, so it needs far less disk.

### beta-6: alerts and reliability

- Opt-in outbound alerts: a webhook (generic JSON, Slack, Discord or ntfy) when a fleet problem is raised or clears.
- Tart hosts share one `tart list` for 10 seconds, which fixes a kernel panic on a Mac with eight VMs on macOS 27.2.
- One fleet engine per host, and a replaced engine stops its old listeners.
- GitHub jobs queued inside an in-progress run count as demand.

### beta-7: the redesigned app and storage control

- The desktop app is one sidebar (Fleet, Runtimes, Accounts, Toolchains, Diagnostics, Settings), rebuilt from the design.
- Pools have an on/off switch, several alert webhooks with event types, and every `min_idle` floor applies on reload.
- `tart_home`, `container_app_root` and the cache paths move storage to another volume, with a mount and ownership check.
- Opt-in Docker build cache for container runners, a configurable Docker Hub cache TTL and repair of broken entries.

### beta-8: image updates and a live queue

- Images follow their registry: `image_updates:` warns (`notify`, the default), queues the rebuild for approval (`approve`) or
  rebuilds when the queue is quiet (`auto`), `kinhin image update` and `kinhin image rollback` do it by hand, and the Linux images follow too.
- `kinhin jobs` and `kinhin queue` list running and waiting jobs first in, first out, and **Run next** pins one.
- A running job's output streams from inside its VM or container into the pipeline pane and `kinhin pipeline --log --follow`.
- `container.provision_script` and `docker.provision_script` bake your own script into the Linux images.

### beta-9: runner sizing, placement and toolchains in images

- `kinhin runtimes size` changes the CPUs and memory of VMs and containers, and `build_cache_gb` sizes the Docker build cache.
- Opt-in `placement:` general `runs-on:` names and `runtimes.borrow_idle`.
- `toolchains:` bakes into images, with a `provision_script` per container pool and runner image recipes.
- Live step output in every runner mode, and **View job** on the Current jobs card.

### beta-10: strict isolation by default, sandbox users and tasks (current)

- `isolation:` is `strict` unless you say otherwise: one job per VM or container by default, Softnet for Tart, a firewalled network
  per Apple or Docker container, ephemeral Gitea and Forgejo runners, and Bitbucket in fresh Tart VMs and Apple containers.
- `runners_per_vm` works under `strict`: a macOS Tart VM hosts several runners as separate guest users.
- `kinhin sandbox setup` installs the hidden macOS users that run strict sandboxed tasks, and the tools they need.
- Tasks can run in Docker (`runtime: docker`), on a Mac and on a Linux host. Sandboxed tasks run on a Linux host too.
- Tasks start from a file or folder (`kinhin task analyze`), run once to check their tools (`kinhin task check`), and
  take environment variables and secrets.
- `kinhin update`, new install channels (npm, Homebrew, `--cli-only`) and a Linux CLI.
- Azure Pipelines is supported on Azure DevOps Services, no longer experimental.
- Buildkite is supported, no longer experimental.
- Bitbucket Pipelines is supported, no longer experimental: macOS Tart VMs under `isolation: strict`, the rest with `shared`.
- The app works down to a 650 point window.

### beta-11: mixed fleets and nightly tests

- Multi-account and mixed-forge fleets on one shared pool.
- Register the dedicated `kinhin-e2e` Mac, run the GitHub lane, and turn on the nightly end-to-end run.
- The rest of the Azure DevOps lane of the end-to-end suite.
- The rest of the Buildkite lane: Docker, `isolation: shared`, and a hostile job that tries to take another job
  with its agent's token.
- The rest of the Bitbucket lane: Tart (macOS and Linux VMs) under `isolation: shared` and the host runtime, and concurrent
  `strict` steps.

**Exit:** every forge the docs call supported is live-tested; the rest are clearly labeled experimental.

### rc: hardening

- ThreadSanitizer still clean (`scripts/tsan.sh`).
- Long-running soak test: scaling up and down, crash and restart recovery, no leaked VMs, containers or registered runners.
- Troubleshooting and security [known limits](security.md#known-limits) reviewed against what beta testers hit.
- Docs read-through against the shipped CLI and app.

**Exit:** no open data-loss, leaked-credential or leaked-runner bugs.

### v0.1.0: full release

- All the exit criteria above are met.
- Signed, notarized release with a working updater path from the last beta.
- Docs snapshot published under the version picker.

## How to help

Run kinhin on your own projects with a supported forge, then open a
[forge report](https://github.com/RabinApps/kinhin/issues/new/choose) saying whether it worked.
