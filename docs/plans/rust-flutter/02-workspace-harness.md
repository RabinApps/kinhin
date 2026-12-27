# 02 Workspace and harness

> **Phase:** P1 · **Status:** In progress: the workspace is done (2026-12-24), step 8 is open · **Blocked by:** 01 · **Blocks:** 03 to 11 · **Gate:** G1
> **Primary sources:** `Package.swift`, `scripts/check.sh`, `scripts/build-linux.sh`, `.github/` workflows, `Sources/KinhinKit/Core/Log.swift`
> **Destination:** `Cargo.toml` workspace, `crates/*`, `app/` (Flutter skeleton), `.github/` CI, `kinhin-schema`, `kinhin-testkit`

## Goal
Stand up the Rust workspace, schema codegen, three-OS CI and the harnesses (contract runner, trace recorder) every later slice depends on.

**Non-goals:** porting any engine logic.

## Keep / replace
| Item | Fate |
|---|---|
| `scripts/check.sh` | Kept; gains cargo and flutter stages, Swift stages stay until cutover |
| Swift CI jobs | Kept until [12](12-cutover-removal.md) |
| `Package.swift` | Kept |

## Interfaces and contracts
`kinhin-schema` is the single source for config and RPC types, emitting Rust (serde) and Dart. It is validated against the JSON Schema from [01](01-contracts.md).

## Work breakdown
1. **Done** (2026-12-24, 15 crates). Create the workspace and empty crates from [rust-core.md](rust-core.md#2-crates), with the check on allowed crate dependencies. Exit: `cargo build` on macOS, Linux and Windows CI; an edge outside the table fails. Test: CI matrix.
2. **Done.** Add `kinhin-schema` and codegen for Rust and Dart. Exit: generated types compile; a config fixture round-trips. Test: schema round-trip test.
3. **Done** (2026-12-27), but not as a crate. Add the contract runner as a crate that targets a daemon by socket path. Exit: passes against the Swift daemon. Test: the suite from 01 step 4. The suite is `Tests/Contract` in Node, [for either daemon](../../../Tests/Contract/README.md): a crate would be a second copy of the same tests, and one suite is what shows that both daemons do the same. All 81 tests pass against both on Linux. The `Rust` workflow runs it against the Rust daemon.
4. Add the trace recorder to the Swift engine (opt-in `KINHIN_TRACE_DIR`), recording the input and output of each decision listed in [rust-core.md](rust-core.md#5-traces-and-shadow-mode). Exit: a live fleet writes replayable traces. Test: replay on the Swift side reproduces decisions. **Built:** [how it works](rust-core.md#recording-and-replaying). No live fleet has written one yet.
5. **Done.** Add `kinhin-testkit` fakes mirroring `Tests/KinhinTestSupport/`. Exit: fakes cover the `Runtime` and forge transports. Test: unit tests.
6. **Done.** Wire `scripts/check.sh --rust` and `--flutter`; add `cargo clippy -D warnings`, `cargo fmt --check`, `flutter analyze`. Exit: CI green. Test: CI.
7. **Done.** Add the coverage gate from [test-strategy.md](test-strategy.md#coverage-100): `cargo llvm-cov` and the Dart lcov check at 100%, with the reviewed exclusion list. Exit: a PR with an untested line fails on each OS. Test: a script test with a covered and an uncovered fixture.
8. Point `Tests/E2E` at any engine and host: the binary under test, the OS and the runtime are inputs, and the unhappy cases are one shared list. Exit: the suite runs against the Swift daemon and reports each missing cell. Test: quick tier on three OSes. Not started.
9. **Done.** The core language is Rust ([decision log](decision-log.md)).

## Found while building the crates
Settle these before the crate named last in each line starts.
- `kinhin-schema` and `kinhin-domain` each have a secret type and enums for the same values. The schema ones are for the wire only: convert them where a request comes in, so that nothing else uses them: `kinhin-daemon`.
- `existing_instance_ids` leaves out names that are not kinhin's, so images need their own listing: `kinhin-images`.
- The generated types neither check that a payload is an object nor answer an unknown method, and require `LogEntry.seq`, which Swift reads as 0 when missing: `kinhin-daemon`.
- The Flutter app is in `app/`. `scripts/app-check.sh` checks it and the Dart schema package, with 100% line coverage of the app; CI runs it on three systems (`app.yml`).

## Test migration
The fakes of `KinhinTestSupport` that the crates need are in `crates/kinhin-testkit`.

## Shadow, cutover and rollback
CI only. Rollback is deleting the workspace.

## Risks
| Risk | Mitigation |
|---|---|
| Windows CI flakiness | Pin toolchain versions; tests and the coverage gate run on Windows from the first crate, so gaps show at once |
| Codegen friction between serde and Dart | Prove a round trip in step 2 before more types are added |

## Definition of done
- [x] Workspace builds and tests on all three OSes ([run of 2026-12-27](https://github.com/RabinApps/kinhin/actions/runs/52121427276)).
- [x] Codegen, contract suite, trace recorder and testkit exist.
- [ ] The 100% coverage gate and the engine-neutral e2e suite run in CI.
- [x] Language decision recorded.
- [ ] G1 criteria shown in CI.

**Open questions:** Cargo workspace at repo root or in a subfolder; monorepo versus separate Flutter repo (default: monorepo).
