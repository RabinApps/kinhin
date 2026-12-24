# 07 Features: tasks, setup, telemetry and the long tail

> **Phase:** P3 · **Status:** Not started · **Blocked by:** 06 · **Blocks:** 12 · **Gate:** feeds G5
> **Primary sources:** `Sources/KinhinKit/Tasks/` (5.6k), `Setup/` (4.1k), `Benchmarks/` (3.2k), `Video/` (2.7k), `Telemetry/` (2.3k), `Mobile/` (2.3k), `Workflow/` (1.1k), `Cache/` (0.5k), `Alerting/` (0.4k), `Fleet/Healing/` advisors
> **Destination:** `kinhin-features` (one module per area)

## Goal
Port every remaining engine feature, in an order that unblocks cutover first.

**Non-goals:** new features; changing metric names or CLI output.

## Keep / replace
| Swift | Fate | Notes |
|---|---|---|
| `Tasks/` (cron, executors, secrets, analysis, checks) | Replace | Secrets via `CredentialStore`; sandbox executors call the helper on macOS |
| `Setup/` (doctor, status, reset, installers) | Replace | Platform-neutral wording lands with 13 and 14 |
| `Telemetry/` OTel | Replace | Metric and span names kept as documented in `docs/telemetry/` |
| `Alerting/`, `Cache/` | Replace | |
| `Benchmarks/`, `Workflow/` | Replace | Workflow test runs through the engine |
| `Mobile/` | Replace; `templates/` and embedded templates kept | `scripts/mobile-templates-embed.py` replaced with a build step |
| `Video/` | Replace; `video/` pipeline kept | |
| Healing advisors (Ollama, Foundation Models) | Replace Ollama; Foundation Models is Apple-only and stays, as a helper call ([parity](parity.md#3-work-that-no-package-had)) | Same decisions as Swift |

## Interfaces and contracts
RPC methods `bench_*`, `healing_*`, `telemetry_status`; task definitions in `config.yaml`; telemetry names; task run directories and logs.

## Work breakdown
1. Tasks: cron, definitions, host executor, run directory. Exit: schedule and run outputs equal Swift. Test: ported task tests.
2. Tasks: sandbox executors through the helper; secrets. Exit: sandboxed task runs on macOS. Test: sandbox e2e.
3. Setup: doctor and setup status. Exit: reports equal Swift on fixtures. Test: doctor golden reports.
4. Telemetry and alerting. Exit: emitted metric and span names equal Swift. Test: OTel capture test.
5. Cache and workflow test. Exit: parity on fixtures. Test: ported suites.
6. Healing advisors. Exit: decisions equal Swift on recorded prompts (Ollama); Foundation Models decision implemented. Test: advisor tests.
7. Benchmarks, mobile, video. Exit: each CLI entry produces the same artifacts. Test: `mobile-e2e.sh`, `video-check.sh`.

### What exists

The Rust daemon answers `doctor` over the RPC, see [rpc-protocol.md](../../rpc-protocol.md#4-methods). It checks the machine, the config, the
tokens, Docker with its image, the capacity and the free disk, and names in `notChecked` what it does not check. The code is in `kinhin-daemon`,
because this crate may not know the types of the wire. The text of a token's first characters, which Swift shows, is left out. `kinhin-rs doctor`
does not exist yet.

## Test migration
Matching `KinhinKitTests` groups per area; golden doctor and telemetry corpora are new.

## Shadow, cutover and rollback
Per feature behind the same engine flag; features not yet ported fall back to the Swift engine only while Swift is still default, so every feature must be done before G5. Rollback: flag.

## Risks
| Risk | Mitigation |
|---|---|
| Long tail delays cutover | Order by user impact; `Video` and `Mobile` last. Nothing is cut: the first release has [the same features](parity.md) |
| Telemetry drift breaks dashboards | Name-parity test is a gate |

## Definition of done
- [ ] Every module has parity tests green on the OSes it supports.
- [ ] Foundation Models healing works through the helper.
- [ ] No feature remains Swift-only except those on the helper list in [09](09-macos-helper.md).

**Open questions:** Whether `Video` and `Mobile` ship on Linux and Windows at G6 and G7 or stay macOS-only.
