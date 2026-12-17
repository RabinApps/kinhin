# Working on kinhin as an AI agent

This file is the entry point for coding agents that do not read `CLAUDE.md`
(Codex, Cursor, Gemini, Copilot, Aider, …). Claude Code reads `CLAUDE.md`,
which points at the same two sources. **Nothing is maintained only here**: the
contributor guide is `CONTRIBUTING.md` — read it before changing code and
follow it exactly. This file only tells you how to verify and where to look.

## The gate: `scripts/check.sh`

Before saying any change is done, run:

```bash
scripts/check.sh          # build + test (--parallel) + format lint + docs lint + docs sync + skills lint
scripts/check.sh --fast   # same, skips the ~5 min test run (iterate with this, finish with the full run)
scripts/check.sh --serial # tests serially (rules out a parallel-only failure)
scripts/check.sh --changed # path-aware: skip Swift gates for doc/website/skills/video/design-only changes;
                          # narrow the test filter for CLI-only or app-only changes (uses scripts/ci-changes.sh)
scripts/check.sh --stdin  # read changed paths (one per line) from stdin and gate on those
```

It runs exactly what CI runs (`.github/workflows/ci.yml`), failing fast with
file/line annotations. Additional gates, run when they apply:

- `scripts/tsan.sh` — required when you touch shared state, actors, locks, or
  anything `nonisolated(unsafe)` (serial ThreadSanitizer run, ~5–10 min; never
  `swift test --parallel` under TSan).
- `scripts/website-check.sh` — required when you edit `docs/` or `website/`: the
  content pipeline (fails on dead links), typecheck, tests and a Next.js build. After
  changing how pages render, route, or negotiate markdown, also run
  `scripts/website-check.sh --e2e` (the Playwright suite in `website/e2e`).

- Clean up after use: delete the temporary files, VMs, containers and logs you
  created, and nothing you did not. The rule is "Clean up after use" in
  `CONTRIBUTING.md`.

Single-suite iteration during development:

```bash
swift test --filter StatusDocumentTests
swift format lint --strict -r Sources Tests   # or: swift format format -i -r Sources Tests
```

## Map

- `Sources/KinhinKit/` — engine library, grouped by domain (`Core`, `Config`,
  `Fleet`, `Forges`, `Runtimes`, `Images`, `Setup`, `Update`, `Cache`). No
  AppKit here; UI lives only in `kinhin-app`.
- `Sources/kinhin/` — CLI. Routing table in `Commands/CLICommand.swift`,
  command bodies in `Commands/`, help screen in `Commands/HelpText.swift`.
- `Sources/kinhin-app/` — menu bar app; `AppState/` holds the `@Observable`
  controllers, UI under `UI/SwiftUI/`.
- `Tests/` — `KinhinKitTests` mirrors source folders; shared doubles live in
  `KinhinTestSupport` and every double has a `*ContractTests` in
  `Tests/KinhinKitTests/TestSupport/`.
- `docs/` — the single source for guides and the website (the Next.js site in
  `website/` reads `docs/` in place). Never copy a guide into `website/`.
- `skills/` — shipped product surface (agent skills for *using* kinhin), not
  contributor docs. Linted by `scripts/skills-lint.sh`.

## Rules that bite if you miss them

- Layout, style, concurrency, error handling, and commit conventions are in
  `CONTRIBUTING.md`. One primary type per file, named after the file; files
  over ~400 lines are a smell; access control defaults to `internal`.
- Never edit between `<!-- docs-sync:begin … -->` markers — those blocks are
  generated from Swift source by `scripts/docs-sync.sh`.
- Never run `scripts/dev-run.sh` under launchd or a process supervisor (the
  script refuses without a TTY); never `swift test --parallel` under TSan.
- Check which host you are on (`uname -s`) before running a script or command made for one system. Run Linux-only
  ones, such as `scripts/linux-test.sh`, in the container shown under "Linux (preview)" in `CONTRIBUTING.md`, never
  directly on a Mac. macOS-only ones, such as `scripts/dev-run.sh` or anything that needs Tart, Apple `container` or
  `codesign`, need a Mac.
- On a Mac with a release of kinhin installed (`kinhin --version` says `0.0.1-beta-10` or newer), you can use it for a
  small ad hoc Linux job instead of writing a `docker run` command:
  - **One-off:** put the commands in a script file and run `kinhin task check ./script.sh --json`. It runs the script once
    in a fresh container, deletes the container, and leaves the config alone. The output is in `logTail`, and the run
    stops after 10 minutes unless you pass `--timeout`. First run `kinhin task analyze ./script.sh` and check that it
    says `runtime: container`: without a container pool in the config, or for a script that uses Swift or Xcode, the
    task goes to a macOS VM.
  - **To run again by name:** `kinhin task add NAME --runtime container --run '…'`, then `kinhin task run NAME`. This
    edits the user's own `config.yaml`, and no command removes a task, so ask first and delete the entry when done.
  - The container sees no folder on the Mac, so a script has to fetch what it needs, such as with `git clone`, and
    uncommitted changes are not there. Run kinhin's own Linux tests with the `docker run` command above.
- `swift build` and `swift test` must pass on **every** commit; keep
  mechanical changes (moves, renames, formatting) in separate commits from
  behavior changes.
- Adding a forge: follow `docs/adding-a-forge.md` step by step — it is written
  for agents.
- Do not commit or push unless explicitly asked.
