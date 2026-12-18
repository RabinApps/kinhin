# Test strategy

> One page tying the suites together. Detail per Swift test group: [appendix-test-migration.md](appendix-test-migration.md). Gates: [README](README.md#7-gates).

| Layer | Suite | Runs on | Proves | Gate |
|---|---|---|---|---|
| Unit | cargo tests per crate; Dart unit tests | every PR, three OSes | ported logic equals Swift on shared fixtures | G2, G4 |
| Contract | One suite, Swift or Rust daemon | every PR | every RPC method behaves identically | G0, G1, G2 |
| Parity | Config, state, redaction, schema, CLI goldens | every PR | formats and output are byte-compatible | G0, G3 |
| Replay | Recorded HTTP fixtures (forges), CLI-output fixtures (runtimes) | every PR | external behavior is reproduced | G2 |
| Shadow | Rust decisions vs Swift decisions on traces | nightly | no decision diffs | G2 |
| Round-trip | Swift to Rust to Swift on one state dir | every PR touching state | rollback works | G2 |
| E2E | `scripts/e2e*.sh`, `hostile.sh`, `mobile-e2e.sh` with `KINHIN_ENGINE=rust` | nightly and release | real VMs, containers, forges | G2, G3, G5 |
| Golden UI | Flutter screenshots vs `design/exports/flutter/` | every PR to `app/` | UI matches the design | G4 |
| Packaging | install, upgrade, uninstall per OS | release | installers and updates work | G5, G6, G7 |

Cost control: unit, contract and golden run on every PR; shadow and e2e run nightly; packaging runs on release branches. macOS runners are the scarce
resource, so macOS-only tests are tagged and batched.

Rules: a slice's tests are ported with the slice; a flaky test is quarantined within a day with an owner, never retried silently; traces and fixtures are
versioned and live in the repo (large traces in release assets with a checksum).
