# "Mac Only" labels, and macOS + Linux marketing

Status: planned, not started. Linux support is not shipped or verified.

## The label
- One markdown form that reads on GitHub and on the site: `> **Mac Only.** Needs macOS (Tart).` under the page lead
  or the section heading. In tables, lists and FAQ group names, append `**Mac Only**`. Never in heading text (it
  changes anchors).
- Site: a `rehypeMacOnly` plugin in `website/scripts/content/render.ts` turns it into a badge (style in
  `globals.css`, test in `render.test.ts`). `macOnly` on sidebar items in `website/site.config.ts`, checked by
  `build.ts`.
- A "Platform support" section in `docs/install.md`, so unlabeled does not read as "works on Linux".

## Where it goes
**Whole page:** `docs/app.md`, `mobile-screenshots.md`, `architecture-screenshots.md`, `rented-mac.md`, `hardware.md`,
`upgrading-xcode-macos-images.md`, `releasing.md`, and the ten Mac how-to pages in `website/search/` (Mac runners,
macOS VM limits, hosted-macOS and Orchard alternatives, screenshots).

**Sections or rows:** `docs/runtimes.md`, `install.md`, `scaling.md`, `healing.md`, `security.md`, `alerts.md`,
`queue.md`, `requeue-skip.md`, `telemetry.md`, `monitoring.md`, `benchmarks.md`, `toolchains.md`, `runner-images.md`,
the `mobile-*` and `video-*` pages, `ci-video.md`, `making-a-video.md`, `forges.md`, `compare.md`, `why.md`,
`architecture.md`, `e2e-testing.md`, `website/guide/{quick-start,config,troubleshooting}.md`,
`website/cli/commands.md`, `README.md`.

**Generated text:** CLI help comes from the Swift `CommandCatalog` and `scripts/golden/cli-help.txt`; the README
release banner from `scripts/docs-sync.sh`. Change the source, then run `scripts/docs-sync.sh`.

Blog posts and `docs/plans/` stay unlabeled.

## Marketing, in two PRs
`develop` is the default branch, so README and docs are public on GitHub as soon as they merge there.

| Place | PR A (any time) | PR B (after Linux is verified) |
|---|---|---|
| Hero pill (`Home.tsx`) | `macOS · Linux coming soon · beta` | `macOS + Linux CI · 4 forges · beta` |
| Tagline (`website/index.md`) | add "headless Linux coming soon" | "runners on macOS or Linux"; Mac extras named |
| `siteDescription`, README, `compare.md` | "Linux hosts coming soon" | "macOS or Linux (Docker)" |
| Feature cards, Mac CI and screenshot FAQ, fleet diagram | Mac Only badges | add "Linux · Docker" |
| JSON-LD `operatingSystem` | unchanged | add Linux |
| Launch video | no rebuild | rebuild (`trust`, `forges` scenes) |

Linux claims in PR B are limited to CLI, daemon, MCP, Docker runtime, registration, autoscaling, healing, alerting and
telemetry.

## Order and checks
1. Design first: badge, pill, cards and diagram in `design/kinhin-site.fig` (`openpencil` CLI).
2. Labels and site code, then `scripts/website-check.sh --e2e-all` and `scripts/check.sh`.

## Open questions
- Does "Your Mac is your CI" change in PR B?
- Are host mode, video builds and Android lanes part of Linux support?
