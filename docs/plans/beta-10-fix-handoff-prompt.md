You are continuing work on kinhin's beta 10 release prep. Work in the git worktree
`/Users/alexrabin/Projects/kinhin/.claude/worktrees/beta-10-release-prep-000610` on branch
`claude/beta-10-release-prep-000610` (PR https://github.com/RabinApps/kinhin/pull/280 into `develop`). Read `CLAUDE.md` and
`CONTRIBUTING.md` first and follow them exactly. Do not tag, publish a release or touch `website/versions.json`. Do not
commit to `develop`. Do not edit between `docs-sync` markers by hand.

## Background
PR #280 is the beta 10 release prep (changelog promoted, `Version.swift` bumped, blog post, checklist). `scripts/check.sh` and
`scripts/website-check.sh` pass on it. A live hostile run of the `strict_runners_per_vm` suites then found problems. The
fail-closed behaviour held (no leak was proven), but the feature could not be verified on a real guest. Fix everything
below, using sub agents where the parts are independent, and prove each fix.

## Issues found

### A. macOS guest: the admin password lock fails (blocks every macOS attack)
`RunnerBootstrap.lockGuestAdminScript()` (`Sources/KinhinKit/Images/RunnerBootstrap/RunnerBootstrap+StrictGuest.swift`) failed on the
local Tart image `xcode` with `passwd: DS error: eDSAuthFailed`, from `dscl . -passwd` run under `sudo`. Suspected cause: macOS
refuses to let root reset a secure-token user's password without the old one. Also
`RunnerUsersHostileLiveTests.testTheStockImageLetsARunnerUserBecomeRootAndTheLockClosesIt` failed its positive control at
`RunnerUsersHostileLiveTests.swift:42` ("with the stock password a runner user reaches root"), so first establish
whether the image's admin password is still the stock `admin`, or `kinhin image prepare` changed it, and whether `expect`
works in the guest. Decide whether this is a test-environment problem or a product bug. If it is a product bug, fix the
lock (for example `sysadminctl -resetPasswordFor` with the known old password, or another supported route), keep it
fail-closed ("refusing to share this guest between runners"), and keep the post-lock `dscl -authonly` checks.

### B. Test script bug in `RunnerUsersHostileLiveTests`
The log shows `/bin/bash: -c: line 178: rm -f /tmp/kinhin-su.expif dscl . -authonly admin admin ...`: `Self.suAdmin + Self.dsclAuth`
are joined without a newline, so the `if` is glued to the `rm`. Fix the script strings (the heredoc around lines 105-110) and
add a unit test that the concatenated script parses (`bash -n`).

### C. Linux (Ubuntu) guest: positive controls missing
Image: `ghcr.io/cirruslabs/ubuntu:latest` (an OCI name, not a local clone). `testTheStockImageLetsARunnerUserBecomeRoot...`
passed, but in `RunnerUsersLinuxHostileLiveTests` `testARunnerUserCannotReachItsSiblingOrTheAdminUser` and
`testAFinishedRunnersUserLeavesNothingBesideItsSibling` failed: `sibling-files-exist`, `sibling-process-runs`, `sibling-ipc-exists`
and `sibling-cmdline-exists` positive controls were missing, `CONTROL:can-list-processes` asserted false, and three items
the docs list as open (`sibling-loopback-port`, `sibling-argv-in-proc-cmdline`, `sibling-ipc-listing`) were not seen open.
Most likely the sibling decoys were never seeded, so nothing was proven either way. Find out why (run one test with the
guest output printed). Then either fix the harness or fix a real isolation hole. Do not weaken an assertion to make it pass.

### D. Network suite (`RunnerUsersNetworkHostileLiveTests`): 0 of 3 passed
It failed first on the same `eDSAuthFailed` (issue A), so the pf rules never installed, and then `runner 1 still reaches runner 2
on 127.0.0.1; refusing to share this guest` (correct, fail-closed). Re-run after A is fixed. The pf `user` match and tags on
`lo0` are still only a belief until this passes.

### E. Two flaky tests under `scripts/tsan.sh` (full serial run only)
`ProcessHardeningTests.testMarkingErasesTheEnvironmentTheProcessStartedWith` and
`SandboxHostileServiceLiveTests.testAProcessThatKeepsForkingDoesNotOutliveItsRun` fail in the full TSan run but pass when run
alone (`scripts/tsan.sh -- --filter ...`). The first mutates process-wide state (`markRestricted` scrubs the initial
environment); the second is timing. Find the cause (test order, shared state, load) and make them deterministic. Never run
`swift test --parallel` under TSan.

### F. Docs, post and checklist after the results
- `docs/isolation.md` "What is verified" rows for `strict_runners_per_vm` (macOS and Ubuntu) must say what actually ran and
  what failed. Say "Not attacked yet" only while it is true. If the attacks pass, move them to verified with the OS version and
  image; if a real hole is found, record it as open.
- `website/blog/beta-10.md` "What has been run", `docs/plans/beta-10-launch-checklist.md` gate H1, and the roadmap row must match.
- If the other agent's PR (task UI, into `develop`) has merged: `git fetch`, merge `origin/develop` into this branch, resolve
  conflicts (likely `CHANGELOG.md`, `docs/tasks.md`, task screens), move any bullets that landed under a new `## Unreleased`
  into `## v0.0.1-beta-10` (or re-run `scripts/changelog.sh promote` logic by hand), and mention the task UI in the post.

## Running the live tests safely
- The Mac runs a production fleet (daemon `com.kinhin.daemon`). The live Tart attacks skip while any VM is running, and
  Apple allows only two macOS VMs. Do not kill VMs or processes you did not start. Let the queue drain first, watching
  `kinhin status` (queue 0) and `tart list | grep -c " running"` (0). `kinhin pause` auto-resumes when the queue is empty, so
  use `kinhin stop`. CI for PR #280 itself queues jobs on this fleet, so check `gh pr checks 280` first.
- After a stop, `kinhin daemon restart` leaves the fleet stopped (the stopped state is handed over once). Start it again with:
  `printf '{"id":1,"method":"start"}\n' | nc -U "$HOME/Library/Application Support/Kinhin/daemon.sock" -w 5`
  and confirm `kinhin status` says `engine: running`. Always restore the fleet when you finish, even on failure.
- Command (serial, only the three suites; the macOS image is the local `xcode` VM):
  `KINHIN_HOSTILE_TART_IMAGE=xcode KINHIN_HOSTILE_TART_LINUX_IMAGE=ghcr.io/cirruslabs/ubuntu:latest swift test --build-system swiftbuild --filter '^KinhinKitTests\.(RunnerUsersHostileLiveTests|RunnerUsersNetworkHostileLiveTests|RunnerUsersLinuxHostileLiveTests)/'`
  It clones an 82 GB VM per test, so it takes a long time. Run it in the background and read the log. Save logs under
  the session scratchpad, not `/tmp`.
- `scripts/hostile.sh` runs every live suite and fails if any skips; the full release gate needs all of them (srt, the sandbox
  users, Apple `container` with `KINHIN_HOSTILE_GUEST_IMAGE`, Docker with `KINHIN_HOSTILE_DOCKER_IMAGE`). Use it for the final
  gate only if you have those images local.

## Suggested sub-agent split
1. Issue A+B (macOS lock and the test script bug), then D. Needs the macOS image, so it owns the VM slots first.
2. Issue C (Linux). Run after agent 1 finishes, because both need an exclusive fleet stop. Do not run two live suites at once.
3. Issue E (TSan flakes). No VMs needed; can run in parallel with the others, but never while another agent is running the
   full TSan suite.
4. Issue F (docs, post, checklist, merge of `develop`). Waits for the results of 1 to 3.
Give each agent this document, its issue letter, the exact files above, and "report evidence, not conclusions".

## Verification before you say done
1. Each fix has a regression test that fails without the fix (stand-in based where no guest is needed).
2. The three live suites above run with no skips, and each is reported as passed, failed, or still open with the observed output.
   Any attack that succeeds is fixed in this branch (with a test) or recorded as open in `docs/isolation.md` and the post.
3. `scripts/check.sh` (full, with the parallel test run) green on the final commit.
4. `scripts/tsan.sh` clean on the final commit, plus the two flaky tests passing in the full serial run, not only alone.
5. `scripts/website-check.sh`, `bash scripts/docs-lint.sh`, `scripts/docs-sync.sh --check`, `scripts/skills-lint.sh`,
   `scripts/changelog.sh check`.
6. `kinhin status` shows the fleet running and `tart list` shows no `hostiletest-*` VM left behind.
7. Push to the existing branch, update the PR description (evidence and the remaining "Not yet" items), and report: what was
   fixed, what was verified live (OS and image versions), and what is still open. Commit messages end with the
   Co-Authored-By line from your session instructions.
