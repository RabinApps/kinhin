# Beta 10 launch checklist (v0.0.1-beta-10)

Release checklist for [the beta 10 post](../../website/blog/beta-10.md). Same shape and rules as the
[beta 9 checklist](beta-9-launch-checklist.md), including its "Before launch day" and "Launch day" steps with beta 10 in
place of beta 9 and beta 9 in place of beta 8. The post records several strict runners in one VM (`runners_per_vm`) as Run on macOS 26.6.2 and Ubuntu (results in the post and in `docs/isolation.md`), the full hostile suite as Run, and the remaining live checks as Not yet.
Scope: `isolation:` and its `strict` default, `runners_per_vm` under `strict`, the sandbox users (`kinhin sandbox setup`), tasks
(`analyze`, `check`, secrets), `kinhin update` and the new install channels. Multi-account and mixed-forge fleets and the
nightly end-to-end run moved to a later beta; do not claim them.

## Gates

| Id | Evidence needed | On pass | On fail |
| -- | --------------- | ------- | ------- |
| T1 | `scripts/check.sh` (full) green on the release commit, and CI green on `develop`. | Keep the "Run" line. | Do not ship. |
| T4 | `scripts/tsan.sh` clean on the release commit. | Keep the "Run" line. | A real race blocks the release. |
| T6 | Upgrade beta 9 to beta 10 on a Mac with real state and `runners_per_vm: 2`: nothing lost, daemon running after reboot, jobs still get runners under the new `strict` default (Softnet installed), two to a macOS VM as separate users, and `kinhin doctor` says so. | Move to Run. | A state-losing upgrade blocks the release. |
| H1 | `scripts/hostile.sh` on the release commit with the fleet stopped (no other VM may run): every suite runs and none skips, including `RunnerUsersHostileLiveTests`, `RunnerUsersNetworkHostileLiveTests` and `RunnerUsersLinuxHostileLiveTests`. Needs a local macOS and Linux Tart image, the sandbox users, `srt`, Apple `container` and Docker. | **Passed 2026-12-21** on 0b0cf548: 18 suites, 90 tests, 0 failures, 0 skipped (images `ubuntu:24.04` for Apple container and Docker, `xcode`, `hostile-linux`). `TartHostileLiveTests` passed on a second pass: on the first, a runner container left by the stopped fleet kept its clean-up waiting, so one test failed and nine skipped. Run it again if `Sources`, `Tests` or `scripts` change before the tag. Earlier runs on 29b01a1c (2026-12-16, 55 tests) and 147ee4e6 (48 tests) also passed; the attacks added after it found the holes listed in `docs/isolation.md`, all fixed before this run. Keep the test counts here and in the post in step. Keep the "what is verified" section in `docs/isolation.md` and the Isolation pages in step, and fix anything an attack finds before tagging. | An attack that succeeds is a bug: fix it with a regression test, or record it as open in `docs/isolation.md` and the post. Keep "Not yet" if it was not run. |
| T40 | `sudo kinhin sandbox setup` on a Mac with no sandbox users and no system-wide Node, ripgrep or `srt`: tools copied, users created, `kinhin sandbox status` clean, a `strict` sandboxed task runs. | Move to Run. | Record it as **Failed**. |
| T41 | A real job under the default `strict` with `runners_per_vm: 2` on Tart (two jobs at once), Apple container and one of Gitea or Forgejo: starts, runs, and the runner is gone afterwards. | Move to Run. | Record it as **Failed**. |
| G6 | Signed, notarized release published as latest, install URL answers 200, install works on a clean Mac. | Publish. | Mark prerelease, do not publish the site. |

T1, T4, T6, H1 and G6 block the release.

## Also before launch

- If the app screens in the launch video changed since beta 9 (the Isolation page, the sandbox notice, narrower windows),
  rebuild it and copy `launch.mp4`, `launch.webm` and `launch-poster.png` into `website/public/` ([Making a video](../making-a-video.md)).
- After the tag exists on GitHub, add `v0.0.1-beta-10` to `website/versions.json`.
