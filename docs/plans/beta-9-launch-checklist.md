# Beta 9 launch checklist (v0.0.1-beta-9)

Release checklist for [the beta 9 post](../../website/blog/beta-9.md). Same shape and rules as the
[beta 8 checklist](beta-8-launch-checklist.md), including its "Before launch day" and "Launch day" steps with beta 9 in
place of beta 8 and beta 8 in place of beta 7. The post is written with every live check under "Not yet".
Scope: `kinhin runtimes size`, `build_cache_gb`, `placement:`, `runtimes.borrow_idle`, image toolchains and live step
output. Disk sizing, app size controls and Docker or VM pools are not in this release; do not claim them.

## Gates

| Id | Evidence needed | On pass | On fail |
| -- | --------------- | ------- | ------- |
| T1 | `scripts/check.sh` (full) green on the release commit, and CI green on `develop`. | Keep the "Run" line. | Do not ship. |
| T4 | `scripts/tsan.sh` clean on the release commit. | Keep the "Run" line. | A real race blocks the release. |
| T6 | Upgrade beta 8 to beta 9 on a Mac with real state: nothing lost, daemon running after reboot. | Move to Run. | A state-losing upgrade blocks the release. |
| T30 | Resize each runtime on a live fleet: running instances keep their size, new ones get the new one, an idle warm VM of the old size is replaced. | Move to Run. | Record it as **Failed**. |
| T31 | `build_cache_gb` creates a volume of that size (`container volume inspect`). | Move to Run. | Record it as **Failed**. |
| T32 | `placement:`, `borrow_idle` and a pool toolchain on a live fleet. | Move to Run. | Record it as **Failed**. |
| G6 | Signed, notarized release published as latest, install URL answers 200, install works on a clean Mac. | Publish. | Mark prerelease, do not publish the site. |

T1, T4, T6 and G6 block the release.

## Also before launch

- If the app screens in the launch video changed since beta 8, rebuild it ([Making a video](../making-a-video.md)).
- After the tag exists on GitHub, add it to `website/versions.json`.
