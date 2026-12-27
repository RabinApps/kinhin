# 01 Contracts: freeze the interfaces before porting

> **Phase:** P0 · **Status:** In progress (step 3 partly open) · **Blocked by:** none · **Blocks:** 02 to 14 · **Gate:** G0
> **Primary sources:** `Sources/KinhinKit/Fleet/RPC/` (~0.8k lines), `Fleet/Daemon/Daemon+Requests.swift`, `Config/ConfigModel.swift`, `Config/ConfigSchema.swift`,
> `Fleet/FleetStore.swift`, `Fleet/VMRecord.swift`, `Core/StateFile.swift`, `scripts/golden/`, `Sources/kinhin-app/AppState/`
> **Destination:** `docs/` (wire spec, schema, state formats), `Tests/` contract suite. Swift-only; shippable on its own.

## Goal
Make every interface a second implementation must match explicit, versioned and testable, and make the SwiftUI app talk to the engine only over the RPC.

**Non-goals:** changing any behavior; writing Rust.

## Keep / replace
| Item | Fate |
|---|---|
| `RPCMethod` set (status, start, stop, pause, resume, drain, undrain, cancel_tasks, delete_vm, pipeline_detail, pipeline_log, requeue/skip/pin/unpin queued jobs, replace_*_token, reload_config, logs, ping, bench_*, healing_*, telemetry_status) | Kept as the wire contract; documented |
| `PingReply.currentProtocol` (1) | Kept; becomes the version negotiation field |
| In-process `FleetEngine` use in the app (`IsolationView`, `FleetController*`, `RelaunchGate`, `ConfigPush`) | Replaced by RPC calls |
| Hand-written config validation | Kept; its rules are exported as JSON Schema plus a rule list |

## Interfaces and contracts
- **Wire:** newline-framed JSON over the Unix socket (`RPCRequest`, `RPCResponse`, `RPCError`). Compatibility rule: additive changes only; a removed or
  changed field bumps the protocol number.
- **Config:** `config.yaml` keys from `ConfigModel`/`ConfigDTO`; JSON Schema generated from Swift; migration rules from `ConfigMigrator` listed.
- **State:** `FleetStore`, `VMRecord`, `InstanceLedger`, scale-set session store, token files: path, encoding, atomicity and lock rules written down.
- **CLI:** every command and its `--json` output captured under `scripts/golden`.

## Work breakdown
1. **Done.** Inventory RPC methods and payload types into [docs/rpc-protocol.md](../../rpc-protocol.md), with [docs/schema/rpc.schema.json](../../schema/README.md#rpc-json-schema): the envelope, every request and response payload and the method table, generated from the Swift types. Exit: a reviewer can implement a client from the doc. Test: `RPCSchemaTests` (stale file, samples validate, mutations fail) and the contract suite (step 4) validating every call it makes.
2. **Done.** Export JSON Schema for `config.yaml` from Swift (`ConfigSchema`), check it in. Exit: schema validates every fixture config in `Tests/` and `examples/`. Test: schema-vs-loader parity test.
   [docs/schema/](../../schema/README.md) has the schema, the YAML-to-JSON rules and the rules it cannot express; `ConfigSchemaParityTests` covers `Tests/`, `templates/`, the test sources' inline configs and mutations of them (`examples/` holds no kinhin config yet).
3. **Done except token files, scale-set sessions, markers and `outside-runners/`** ([why it matters](rust-core.md#contracts-it-must-satisfy)) (`Tests/Fixtures/state`). Document on-disk state formats in [docs/state-format.md](../../state-format.md) (first draft written), with sample files. Exit: samples round-trip through the Swift loader. Test: round-trip test.
4. **Done** (`Tests/Contract`; the CI step has not run yet). Build the contract suite: a runner that exercises every RPC method against a daemon started from a temp state directory. Exit: green on the Swift daemon. Test: the suite itself, in `scripts/check.sh`.
5. **Done** (the CI step has not run yet). Extend `scripts/golden` to every CLI command and every `--json` shape. Exit: `golden` check lists no uncovered command. Test: golden diff in CI.
   [scripts/golden](../../../scripts/golden/README.md) runs the binary; `exceptions.json` lists the commands pinned only by help and refusals.
6. **Done.** Replace the in-process `FleetEngine` uses in `Sources/kinhin-app` with `FleetBackend`/RPC calls. Exit: `grep FleetEngine Sources/kinhin-app` is empty. Test: existing `KinhinAppTests` plus a launch smoke test.
7. **Done.** Add the protocol version and a capability list to `ping`. Exit: old clients still work. Test: contract suite with a pinned old client fixture.

## Test migration
Existing RPC and CLI tests in `KinhinKitTests` and `KinhinCLITests` stay. New: contract suite, schema parity, state round-trip.

## Shadow, cutover and rollback
No cutover: pure additive Swift work. Rollback is reverting a PR.

## Risks
| Risk | Mitigation |
|---|---|
| The app depends on engine internals more than 5 files suggest | Step 6 starts with a full usage audit and lists each capability the RPC lacks |
| Specs drift from code | The contract suite and schema parity test run in `scripts/check.sh` |

## Definition of done
- [ ] `docs/rpc-protocol.md`, `docs/state-format.md` and the config JSON Schema exist and are linked from `docs/architecture.md`.
- [ ] Contract suite green against the Swift daemon in CI. It is green on Linux by hand (2026-12-27).
- [x] `scripts/golden` covers every command.
- [x] No `FleetEngine` reference in `Sources/kinhin-app`.
- [ ] G0 criteria in [README.md](README.md#7-gates) shown in CI.

**Open questions:** Does the app need new RPC methods (config push, diagnostics) that the engine only exposes in-process today?
