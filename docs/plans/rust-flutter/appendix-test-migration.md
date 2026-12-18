# Appendix: test migration

> **Status:** planned. Counts are files and `*.swift` lines at 2026-12-18. Master: [README.md](README.md).
> Rule: code is not ported without its tests ([principle 5](README.md#2-principles)). Swift tests stay running until the slice they cover is deleted.

## Groups

| Swift test group | Files / lines | What it proves | Destination |
|---|---|---|---|
| `Tests/KinhinKitTests/` | 524 / 83.5k | Engine behavior: scale planning, reconcile, forges, config, images, runtimes, tasks, telemetry | Per-slice `cargo test`; pure logic (ScalePlan, config validation, cron) ports as unit tests; forge tests replay recorded HTTP fixtures; fakes replace `TartControlling` and friends |
| `Tests/KinhinCLITests/` | 61 / 7.9k | Command parsing, output, exit codes | `kinhin-cli` tests plus the `scripts/golden` diff ([08](08-cli.md)) |
| `Tests/KinhinAppTests/` | 87 / 15.3k | App state, presenters, formatters, alerts | Dart unit and widget tests for state and presenters; AppKit-specific tests are dropped with SwiftUI ([10](10-flutter-app.md)) |
| `Tests/E2E/` | 39 / 7.2k | Real forges, VMs and containers | Kept as the shared e2e layer; the harness targets either daemon through `KINHIN_ENGINE` ([02](02-workspace-harness.md)) |
| `Tests/KinhinTestSupport/` | 13 / 1.9k | Fakes and builders | Rust test-support crate (`kinhin-testkit`) with the same fakes |
| `Tests/Fixtures/` | 1 file | Workflow fixture | Reused as is |
| `Tests/CTestSandbox/`, `Tests/CLinuxTestWake/` | 2 files each (C shims) | Sandbox and wake test hooks | Stay with the helper (sandbox); `CLinuxTestWake` ported or dropped with the Linux engine ([13](13-linux-host.md)) |
| `scripts/golden/` | cli-help.txt and outputs | CLI surface | Acceptance suite for [08](08-cli.md) |
| `scripts/hostile.sh`, `scripts/e2e*.sh`, `scripts/mobile-e2e.sh`, `scripts/install-test.sh` | shell | Adversarial and end-to-end behavior | Kept; run against the Rust engine at G2 |

## New suites this migration adds

| Suite | Purpose | Owner |
|---|---|---|
| Contract tests | One suite, two backends: every RPC method against the Swift and the Rust daemon | [01](01-contracts.md), [02](02-workspace-harness.md) |
| Shadow decision diff | Rust `ScalePlan` and reconcile decisions versus Swift on recorded traces | [06](06-fleet-engine.md) |
| State round-trip | Swift to Rust to Swift on the same state directory | [03](03-core-config-state.md), [06](06-fleet-engine.md) |
| Credential-store conformance | One test list run against Keychain (helper), Credential Manager, Secret Service and sealed file | [03](03-core-config-state.md) |
| Flutter golden screenshots | App versus `design/exports/flutter/` | [10](10-flutter-app.md) |
| Packaging smoke tests | Install, upgrade and uninstall per OS | [11](11-packaging-release.md) |

## Procedure per slice

1. List the Swift test files that cover the slice (`grep` the type names; record them in the sub-plan's Test migration section).
2. Port each as a Rust or Dart test; record the file mapping in the PR description.
3. Run both test sets until cutover; a failing port is a bug in the port unless the sub-plan lists a deviation.
4. When the Swift slice is deleted, delete its tests in the same commit.
