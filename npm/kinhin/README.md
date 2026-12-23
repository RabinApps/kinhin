<p align="center"><img src="https://raw.githubusercontent.com/RabinApps/kinhin/main/assets/brand/AppIcon.iconset/icon_128x128@2x.png" alt="kinhin" width="96"></p>

# kinhin

**Every job on your Mac or Linux machine, in its own clean room.**

**Sponsored by [SupDesk](https://supdesk.app)**, the feedback and support console for solo founders, devs and small teams.

kinhin runs parallel, isolated CI jobs on your own Mac or Linux machine, without paying for hosted runner minutes. It
is a runner manager: ephemeral, autoscaling self-hosted runners for GitHub, Gitea, Forgejo, GitLab, Azure DevOps,
Buildkite and Bitbucket, each job in a fresh VM or container, plus scheduled and ad-hoc tasks. No cloud bill.

- **CI that scales to your queue.** A runner appears for one job and is gone when it ends.
- **Mac and Linux.** Tart VMs on Apple Silicon; Docker containers on Linux hosts.
- **Scheduled and ad-hoc tasks.** Cron jobs and one-off commands, each in its own clean room.
- **Store screenshots and launch videos**, built from files in your repo.

## Install

This package is an installer. It downloads the signed kinhin release for your machine (the app and CLI on a Mac, the
CLI on Linux) and installs it outside npm:

```bash
npx kinhin               # app and CLI
npx kinhin --cli-only    # the command line alone
```

Nothing stays installed through npm. To have npm own the CLI instead, use
[`@kinhin/cli`](https://www.npmjs.com/package/@kinhin/cli). Requires Apple Silicon with macOS 15 or later, or Linux
(arm64 or x86_64, glibc 2.35+).

## Quick start

```bash
kinhin config init                       # starter config: set accounts: and labels
kinhin auth set                          # store your forge token
kinhin image prepare && kinhin start     # bake the runner image, then run the fleet
```

Then point a workflow at it with `runs-on: [self-hosted, macos, arm64]`. Full walkthrough:
[Quick start](https://kinhin.dev/guide/quick-start).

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
