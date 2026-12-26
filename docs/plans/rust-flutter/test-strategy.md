# Test strategy

> One page tying the suites together. Detail per Swift test group: [appendix-test-migration.md](appendix-test-migration.md). Gates: [README](README.md#7-gates).

| Layer | Suite | Runs on | Proves | Gate |
|---|---|---|---|---|
| Unit | cargo tests per crate; Dart unit and widget tests | every PR, three OSes | ported logic equals Swift on shared fixtures | G2, G4 |
| Coverage | 100% of new Rust and Dart code, see below | every PR, three OSes | no line ships untested | G1 onward |
| Contract | One suite, Swift or Rust daemon | every PR | every RPC method behaves identically | G0, G1, G2 |
| Parity | Config, state, redaction, schema, CLI goldens | every PR | formats and output are byte-compatible | G0, G3 |
| Replay | Recorded HTTP fixtures (forges), CLI-output fixtures (runtimes) | every PR | external behavior is reproduced | G2 |
| Shadow | Rust decisions vs Swift decisions on traces | nightly | no decision diffs | G2 |
| Round-trip | Swift to Rust to Swift on one state dir | every PR touching state | rollback works | G2 |
| E2E | `Tests/E2E`, `hostile.sh`, `mobile-e2e.sh` with `KINHIN_ENGINE=rust` | nightly and release | real runtimes and forges, happy and unhappy | G2, G3, G5, G6, G7 |
| App e2e | Flutter `integration_test` against a real daemon | nightly and release, three OSes | the app works end to end, happy and unhappy | G4, G6, G7 |
| Golden UI | Flutter screenshots vs `design/exports/flutter/` | every PR to `app/` | UI matches the design | G4 |
| Packaging | install, upgrade, uninstall per OS | release | installers and updates work | G5, G6, G7 |

Cost control: unit, coverage, contract and golden run on every PR; shadow and e2e run nightly; packaging runs on release branches. macOS runners are the
scarce resource, so macOS-only tests are tagged and batched.

Rules: a slice's tests are ported with the slice; a flaky test is quarantined within a day with an owner, never retried silently; traces and fixtures are
versioned and live in the repo (large traces in release assets with a checksum).

## Coverage: 100%

The gate starts with the first crate and the first Dart file, so there is never a backlog to catch up on.

| Code | Measured with | CI fails below |
|---|---|---|
| Rust crates | `cargo llvm-cov` | 100% of lines, functions and regions |
| Flutter app (Dart) | `flutter test --coverage` and a check of the lcov file | 100% of lines, with files no test loads counted as 0% |
| `kinhin-macos-helper` (Swift) | `swift test --enable-code-coverage` | 100% of lines |

- Each OS must reach 100% of the code it compiles, so Windows-only and Linux-only paths are tested on their own OS.
- Only generated code may be left out (`kinhin-schema` output, `*.g.dart`, l10n output), by a checked-in list with a reason per entry. Adding to the list
  needs a review.
- Coverage counts unit, parity, replay and contract tests. E2E does not count towards it, so a line is never covered only by a nightly run.
- 100% shows that each line ran, not that it is right: every error path also asserts the error, its message and the state left behind.
- The Swift code that is being replaced has no coverage gate. It is bug-fix-only; its behavior is held by the contract, parity and replay suites.

## E2E: happy and unhappy paths

Cells that must pass. A forge is in a cell when that forge supports the runtime there.

| Host | Runtimes | Owner |
|---|---|---|
| macOS | Tart (macOS and Linux guests), Apple container, Docker, host mode | [05](05-runtimes-images.md), [06](06-fleet-engine.md) |
| Linux | Docker, then the VM provider | [13](13-linux-host.md) |
| Windows | Docker (Linux containers, and Windows containers for every forge but Bitbucket), host mode | [14](14-windows-host.md) |

**Happy path, every host × runtime × forge:** install, set up, add an account, start the daemon, run a job, see its status and log, scale back to zero, stop,
with nothing left behind.

**Unhappy paths, every host × runtime** (forge failures: once per forge):

| Area | Cases |
|---|---|
| Job | fails; is canceled; times out; leaves processes or files behind |
| Forge | bad or expired token; token without the needed scope; server down, slow or rate limiting; network lost mid-job |
| Runtime | not installed; stopped before start; stopped mid-job; image missing or pull fails; instance dies |
| Host | disk full; reserve reached; sleep and wake or reboot mid-job |
| Daemon | killed mid-job, then adopts the job; second daemon started; socket or pipe taken; corrupt state file |
| Config | invalid file; unknown key; a runtime this OS does not have; host route without consent; host route under `strict` |
| App | daemon stopped, unreachable or a different version; action refused; credential store locked |
| Install and update | wrong checksum or signature; interrupted upgrade rolls back; uninstall while running |

Each unhappy case checks three things: the message the user sees, that no other job is affected, and that the fleet recovers without deleting state.
A cell without a test is listed as missing in [docs/e2e-testing.md](../../e2e-testing.md), never as passing.
