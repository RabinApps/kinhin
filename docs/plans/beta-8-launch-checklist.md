# Beta 8 launch checklist (v0.0.1-beta-8)

Release checklist for [the beta 8 post](../../website/blog/beta-8.md). Same shape as the
[beta 7 checklist](beta-7-launch-checklist.md). The post is already written with every live check under "Not yet"; for each
gate you run, move its line to **Run** and say what you saw. Scope: images that follow their registry (`image_updates`,
`kinhin image update`, `kinhin image rollback`), `kinhin jobs`/`queue` and Run next, live job output, and Linux
`provision_script`. The Buildkite, Azure and Bitbucket forge lanes, multi-account fleets and the e2e runner moved to
beta 9; do not claim them. Launch date: Tuesday, December 1, 2026; move the post's dateline if the gates slip.

## Gates

| Id | Evidence needed | On pass | On fail |
| -- | --------------- | ------- | ------- |
| T1 | `scripts/check.sh` (full) green on the release commit, and CI green on `develop`. | Keep the "Run" line. | Do not ship. |
| T4 | `scripts/tsan.sh` clean on the release commit (the image swap gate, the update checker and the engine's update state are shared state). Never `swift test --parallel` under TSan. | Move to Run. | A real race blocks the release. |
| T6 | Upgrade beta 7 to beta 8 on a Mac with real state: nothing lost, no `.corrupt-` copy, daemon running after reboot, and the first `image-update` check takes a baseline for images baked before this release without flagging them. Record in `beta-test-log.md`. | Move to Run. | A state-losing upgrade blocks the release. |
| T8 | Signed local rehearsal only (before publishing): a build installs an update from a local `dist/appcast.xml`, and `bundle-version.sh` orders beta 8 above beta 7. The real in-app update from the published release is G8. | Move to Run. | Record it as **Failed** in the post, with what you saw; file the updater log. |
| T23 | `kinhin image update` on a real macOS image: first run takes a baseline, a newer tag is reported, `--apply` rebuilds and clones from the recorded digest, `kinhin image rollback --image NAME` goes back, and a digest-pinned `base_image` is never touched. | Move to Run. | Record it as **Failed** with what you saw. |
| T24 | `approve` queues an `update_image` healing fix that `kinhin heal approve` carries out; `auto` waits for `quiet_minutes` and rebuilds one image at a time; spawns wait only for the final swap. | Move to Run. | Record it as **Failed** with what you saw. |
| T25 | Linux images (Docker and Apple container) update from Docker Hub or their registry: dispatch `e2e.yml` in CI for the image-update tests (never `scripts/e2e.sh` locally). | Move to Run. | Keep "Not yet" if it has not run; if it ran and failed, record **Failed**. |
| T26 | Live job output and Run next on a live fleet: `kinhin pipeline --log --follow` shows a running job's output as it is written on GitHub and one of Gitea, Forgejo or GitLab CE; Run next starts an instance for the pinned job's runtime. | Move to Run. | Record it as **Failed** with what you saw. |
| G6 | Signed, notarized release published as latest (not prerelease), install URL answers 200, install works on a clean Mac. | Publish. | Mark prerelease, do not publish the site. |

"Not yet" means not executed; a check that ran and failed is **Failed** in the post, with the observed result. T1, T4, T6
and G6 block the release. The end-to-end suite stays "Not yet" until the `kinhin-e2e` Mac exists or `e2e.yml` has run on this commit.

## Before launch day

1. Merge the release PR into `develop`, confirm CI green, freeze scope.
2. Changelog audit: every user-visible commit since `v0.0.1-beta-7` has a bullet (`git log v0.0.1-beta-7..HEAD --no-merges`).
3. Confirm the `release` environment has `SPARKLE_ED_PRIVATE_KEY` and `KINHIN_SPARKLE_PUBLIC_KEY`, and export both locally.
4. Install beta 7 on the test Mac with real state, then run T1, T4 and T6, then T23 to T26 as time allows (T8 only as a
   local appcast rehearsal). Update "What has been run" in `website/blog/beta-8.md` to match the evidence, line by line.
5. `scripts/website-check.sh`, `bash scripts/docs-lint.sh`, `scripts/docs-sync.sh --check`, `scripts/skills-lint.sh`.
6. After the last edit to the post, run T1 and T4 again on the exact commit you will tag. Record the results and that commit's SHA in the release notes or the release PR, not in the post: editing the post makes a new commit, so the tagged commit would no longer be the tested one. Move the post's "What has been run" lines after tagging.
7. Start notarization as early as possible; Apple's queue can take hours.

## Launch day

0. Check out the `develop` commit that passed T1 (the one from step 6 above).
1. `NOTARY_KEYCHAIN_PROFILE=kinhin SPARKLE_ED_PRIVATE_KEY=… KINHIN_SPARKLE_PUBLIC_KEY=… SPARKLE_TOOLS=~/sparkle scripts/release.sh 0.0.1-beta-8`.
   `[ -s dist/appcast.xml ]` must hold.
2. Confirm `git rev-parse HEAD` equals the `develop` commit that passed T1, then publish with `gh release create` as in `docs/releasing.md` ("Local publish"), **five** files including `appcast.xml`.
3. G6 on a clean Mac. `docs.yml` also runs on a successful `Release` run and copies the latest `appcast.xml` to kinhin.dev, so
   the update feed can go live as soon as the release is published. Before step 2, add a required reviewer to the
   `github-pages` environment and approve the deploy only after G6 passes (keep the `workflow_run` trigger). If G6 fails,
   reject the deploy and mark the release prerelease.
4. Do not release the website until the tag is live: `website/versions.json` already lists `v0.0.1-beta-8` and the docs build
   snapshots it from the tag, so it fails before the tag exists. Once the tag and GitHub release are live, fast-forward `main`
   to `develop` and push (the site deploys from `main`). Check `https://kinhin.dev/blog/beta-8`, the blog index, and that
   `https://kinhin.dev/appcast.xml` lists beta 8.
5. Announce wherever beta 7 was announced.

## Post-publish

| Id | What to run | On pass | On fail |
| -- | ----------- | ------- | ------- |
| G8 | Beta 6 installed from the published release; update to beta 8 in app (with the fleet idle). | Edit the post and roadmap. | Record it as **Failed** in the post, with what you saw; file the updater log. |
| Nightly | e2e nightly on the `kinhin-e2e` Mac. | "Running nightly since <date>". | Keep "Not yet" if it has not run; if it ran and failed, record **Failed** with what you saw. |
