# Plan: inject the host platform instead of reading it globally

Status: proposed, after beta 10. Not part of PR #280.

## The problem

Kinhin decides what the host can run in several places, and each one reads the machine directly:

- `RuntimeID.runsOnThisHost` and `HostPlatform.platformDefault` read a global check (`HostPlatform.hasMacRuntimes`).
- That check is the only seam, and it works only in Linux debug builds, through `KINHIN_HOST_PLATFORM=macos`.
- `ConfigLoader.parse` applies host rules by calling the global, so a fixture that describes a Mac fleet fails on Linux
  unless the environment variable is set.
- `HostRequirements`, `RuntimeInstaller` and the setup checklist take a `HostFacts` value, but config parsing, routing
  and the task slot planner do not.

The result is that the same test passes or fails depending on the machine and on an environment variable the test
does not show. It also means a Linux host cannot be tested as a Mac, or a Mac as a Linux host, without changing global
state.

## Target

One value describes the host everywhere, and it is passed in, not read:

- `HostFacts` (already exists) gains the OS and architecture: `os: .macOS | .linux`, `arch`, `memoryGB`,
  `osVersion`. `HostFacts.current()` reads the real machine. Tests build fixtures with `.macOS(26)` or `.linux`.
- `ConfigLoader.parse(_:host:)` takes the host (default `.current()`), and `applyHostRuntimes` uses it.
- `RuntimeID.isAvailable(on: HostFacts)` replaces `runsOnThisHost`. `platformDefault(on:)` replaces the static.
- The task planner, the healing playbook and `SetupStatusComputer` take the same host value.
- `KINHIN_HOST_PLATFORM` is removed. Its job moves into test fixtures, which name their host.

## Migration (each step is one commit, `scripts/check.sh` green on each)

1. Add `os` and `arch` to `HostFacts`, with `current()` filled from the real machine. No behaviour change.
2. Add `host:` parameters with a default of `.current()` to `ConfigLoader.parse`, `applyHostRuntimes`, `RuntimeID`
   availability and `platformDefault`. Callers keep the default.
3. Thread the host through the task planner, the healing playbook and the setup checklist.
4. Convert tests: each fixture passes an explicit host. Tests that describe a Mac fleet pass `.macOS`; Linux tests
   pass `.linux`. A test that reads the real machine is marked as such.
5. Delete `runsOnThisHost`, `platformDefault` (static) and `KINHIN_HOST_PLATFORM`, and update `CONTRIBUTING.md` and
   `.github/workflows/ci.yml`.

## Interim (before step 1)

The Linux suite runs with `KINHIN_HOST_PLATFORM=macos`, as `CONTRIBUTING.md` already documents. This turns the
Mac-fixture failures back into passes without test edits. `LinuxOnlyTests` asserts Linux-host behaviour and needs its
own run without the variable, or its Linux assertions move to a Linux-only class.

## Risks

- Many call sites read `runsOnThisHost`; step 2 keeps defaults so each commit compiles alone.
- A host value passed through every layer is more plumbing. The payoff is that every decision is testable on any
  machine, which is the reason for the change.
