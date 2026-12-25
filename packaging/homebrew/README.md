<p align="center"><img src="https://raw.githubusercontent.com/RabinApps/kinhin/main/assets/brand/AppIcon.iconset/icon_128x128@2x.png" alt="kinhin" width="96"></p>

# Rabin Apps Homebrew tap

Homebrew packages for [kinhin](https://kinhin.dev): every job on your Mac or Linux machine, in its own clean room.

**Sponsored by [SupDesk](https://supdesk.app)**, the feedback and support console for solo founders, devs and small teams.

kinhin runs parallel, isolated CI jobs on your own Mac or Linux machine, without paying for hosted runner minutes. It
is a runner manager: ephemeral, autoscaling self-hosted runners for GitHub, Gitea, Forgejo, GitLab, Azure DevOps,
Buildkite and Bitbucket, each job in a fresh VM or container, plus scheduled and ad-hoc tasks. No cloud bill.

- **CI that scales to your queue.** A runner appears for one job and is gone when it ends.
- **Mac and Linux.** Tart VMs on Apple Silicon; Docker containers on Linux hosts.
- **Scheduled and ad-hoc tasks.** Cron jobs and one-off commands, each in its own clean room.
- **Store screenshots and launch videos**, built from files in your repo.

## Install

```bash
brew trust rabinapps/tap                      # Homebrew 5 and later, once
brew install --cask rabinapps/tap/kinhin      # app and CLI (Apple Silicon, macOS 15+)
brew install rabinapps/tap/kinhin-cli         # or the CLI alone, on macOS or Linux
```

`kinhin update` updates either one through brew; the cask also updates itself in the app. More options:
[Ways to install](https://github.com/RabinApps/kinhin/blob/main/docs/install.md#ways-to-install).

## About this tap

Everything here is generated. The cask, formula and this README are rendered from
[`packaging/homebrew/`](https://github.com/RabinApps/kinhin/tree/main/packaging/homebrew) in RabinApps/kinhin and pushed
by each release. Edit them there, not here. Report problems at
[RabinApps/kinhin issues](https://github.com/RabinApps/kinhin/issues).

## Links

- Website: [kinhin.dev](https://kinhin.dev)
- Quick start: [kinhin.dev/guide/quick-start](https://kinhin.dev/guide/quick-start)
- Install options: [docs/install.md](https://github.com/RabinApps/kinhin/blob/main/docs/install.md)
- CLI reference: [kinhin.dev/cli/commands](https://kinhin.dev/cli/commands)
- Source and issues: [github.com/RabinApps/kinhin](https://github.com/RabinApps/kinhin)
- Support kinhin: [GitHub Sponsors](https://github.com/sponsors/RabinApps) or
  [other ways](https://github.com/RabinApps/kinhin/blob/main/docs/support.md)

## License

Copyright © 2026 Rabin Apps, LLC. Licensed under the
[Apache License 2.0](https://github.com/RabinApps/kinhin/blob/main/LICENSE).
