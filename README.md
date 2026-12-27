<p align="center"><img src="assets/brand/AppIcon.iconset/icon_128x128@2x.png" alt="kinhin" width="96"></p>

# kinhin ○

**Every job on your Mac or Linux machine, in its own clean room.**

Run parallel, isolated CI jobs on your own Mac or Linux host, without paying for hosted runner minutes. kinhin is a
runner manager: ephemeral, autoscaling CI runners for GitHub, Gitea, Forgejo, GitLab, Azure DevOps, Buildkite and
Bitbucket, plus scheduled and ad-hoc tasks. Store screenshots and narrated launch videos are built from files in your
repo. No cloud bill, no watermark.

**[kinhin.dev](https://kinhin.dev)** · [Quick start](https://kinhin.dev/guide/quick-start) ·
[Why kinhin](docs/why.md) · [Compare](docs/compare.md) · [Beta 10](https://kinhin.dev/blog/beta-10)

<!-- docs-sync:begin release-banner -->
> **Beta (`v0.0.1-beta-10`).** Supported: GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps, Buildkite and Bitbucket. See
> [what has been tested](docs/forges.md#what-has-been-tested) and the [roadmap](docs/beta-roadmap.md), and
> [report what you find](https://github.com/RabinApps/kinhin/issues/new/choose). Telemetry is off unless you turn it on.
<!-- docs-sync:end release-banner -->

**Sponsored by [SupDesk](https://supdesk.app)**, the feedback and support console for solo founders, devs and small teams.
Want to become a sponsor? [See how](docs/support.md#become-a-sponsor).

[![kinhin launch video](docs/assets/launch-hero.gif)](https://kinhin.dev/launch.mp4)

*The kinhin launch video, built from files in this repo. [Watch it](https://kinhin.dev/launch.mp4).*

## What it does

- **CI that scales to your queue.** Self-hosted runners appear for one job and are gone when it ends, each in a fresh VM
  or container ([Isolation](docs/isolation.md)).
- **Scheduled and ad-hoc tasks.** Cron jobs and one-off commands on your machine. On a Mac, each gets its own fresh VM
  by default, or a sandbox or Docker container if you choose one; on Linux, it is Docker or the sandbox
  ([Tasks](docs/tasks.md)).
- **Isolation you can choose (unreleased).** A VM per job by default, a sandbox or a Docker container for tasks, or
  none, with the limits of each written down ([Isolation](docs/isolation.md)). Attacked live with hostile jobs: some
  attacks succeed, and the results and what was not attacked are written down.
- **Store screenshots in every locale.** One fastlane lane for iOS, Android, Flutter, React Native and KMP.
- **Videos that rebuild with your release.** A config in your repo becomes a narrated launch video.

## Mac and Linux

- **Mac (Apple Silicon).** Tart VMs, one per job by default, with several runners per VM if you choose
  (`runners_per_vm`). Apple allows two macOS VMs per Mac at a time, so kinhin also runs several jobs inside shared
  VMs, each as its own user ([How to run more jobs](https://kinhin.dev/how-many-macos-vms-can-run-at-once)).
- **Linux host.** The command line only, no app. Linux jobs run in Docker containers; Tart, apple/container and host
  mode are Mac-only. Scheduled and ad-hoc
  tasks run in Docker or in the sandbox, which uses bubblewrap. The install script sets up Docker on Ubuntu. See
  [Runtimes](docs/runtimes.md) and [Install](docs/install.md).

## Requirements

- **Mac:** Apple Silicon, macOS 26+ (on macOS 15, Linux jobs in Docker), ~60 GB free disk ([sizing](docs/hardware.md))
- **Linux:** arm64 or x86_64, glibc 2.35+, Docker ([Linux](docs/install.md#linux))
- An access token for your [forge](docs/forges.md), such as a GitHub PAT with `repo` scope

## Install

```bash
curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
```

Pinned versions, uninstall and updates: [Install](docs/install.md).

kinhin also installs with `npx` or Homebrew, or as the command line alone, and updates itself
with `kinhin update`. See [Ways to install](docs/install.md#ways-to-install).

## Quick start

```bash
kinhin setup repair tart                 # install tart; `kinhin doctor` checks the Mac
kinhin config init                       # starter config: set accounts: and labels
kinhin auth set                          # store your token in the Keychain
kinhin image prepare && kinhin start     # bake the runner image, then run the fleet
```

Point a workflow at it and watch with `kinhin watch`:

```yaml
jobs:
  build:
    runs-on: [self-hosted, macos, arm64]
```

Prefer a GUI? Launch **kinhin** from Applications. Full walkthrough: [Quick start](website/guide/quick-start.md).

## Documentation

| | |
| --- | --- |
| **Get started** | [Why kinhin](docs/why.md) · [Install](docs/install.md) · [Configuration](website/guide/config.md) · [The app](docs/app.md) |
| **Run your fleet** | [Runtimes](docs/runtimes.md) · [Isolation](docs/isolation.md) · [Tasks](docs/tasks.md) · [Scaling](docs/scaling.md) · [Toolchains](docs/toolchains.md) · [Runner image recipes](docs/runner-images.md) · [Healing](docs/healing.md) · [Telemetry](docs/telemetry.md) · [Monitoring](docs/monitoring.md) · [Hardware](docs/hardware.md) |
| **Mobile releases** | [fastlane](docs/mobile-fastlane.md) · [Store screenshots](docs/mobile-screenshots.md) · [Credentials](docs/mobile-credentials.md) |
| **Product videos** | [Add videos to your project](docs/videos-for-your-project.md) · [Video config](docs/video-config.md) · [Gallery](docs/video-gallery.md) |
| **Reference** | [CLI commands](https://kinhin.dev/cli/commands) · [Forges](docs/forges.md) · [Agents & MCP](docs/agents.md) · [Architecture](docs/architecture.md) |
| **Help** | [Troubleshooting](website/guide/troubleshooting.md) · [Security](docs/security.md) · [Roadmap](docs/beta-roadmap.md) |

Run `kinhin --help` for the command list.

## Contributing and support

See [CONTRIBUTING.md](CONTRIBUTING.md). kinhin is free; [support it](docs/support.md) or
[add your project to the list](docs/used-by.md). More from Rabin Apps: [SupDesk](https://supdesk.app/en).

## License

Copyright © 2026 Rabin Apps, LLC. Licensed under the [Apache License 2.0](LICENSE).
How releases are signed, and by whom: [Code signing policy](website/legal/code-signing-policy.md).
kinhin shells out to [Tart](https://tart.run) and links [Yams](https://github.com/jpsim/Yams) (both Apache-2.0); see [NOTICE](NOTICE).
