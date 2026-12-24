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
prints the same without a daemon.

[Alerts](../../alerts.md) work: `alerts` in this crate finds what is new and posts it, and `kinhin-daemon` runs it for the daemon and for a fleet in the
terminal. What differs from Swift:

- A fleet that cannot start is told again after the cooldown, and so is its end. Swift tells it once.
- A token is read for every message, so a new one needs no restart. The same reason for a failure is logged once.
- Without an engine that was built once, such as with no token at all, no webhook is told.
- `kinhin-rs alerts test` tries the webhooks, and `kinhin-rs alerts set-token` or `credential_set` over the RPC stores a token.

### Healing in Rust

The decisions are in `kinhin-plan`, the loop and the repairs in `kinhin-fleet`, Ollama in `kinhin-features`, and the setup checks in
`kinhin-daemon`. `healing_status`, `healing_approve` and `healing_dismiss` work, and both engines read each other's `healing.json`.

| Repair | In Rust |
|---|---|
| Re-attach an account, reclaim idle instances, install the agent of host mode | Works. The last one needs a yes |
| Recycle an instance that is gone | The sweep does it, healing records it |
| Tokens, Docker images, stuck instances | Shown to the user, as in Swift |
| Remove unused Docker images | Not available as a repair. `kinhin image prune` does it |
| A newer version of what the Docker image is made from | Makes the image again once the user agrees, with `image_updates.mode: approve` |
| Install Docker, everything for Tart and Apple container, the toolchain cache | Not available. An event says so when it would have been the repair |

- The pressure on CPU and memory is not measured, so it is no signal.
- Apple's on-device model needs the Swift helper. Until then `healing.ai: auto` means the rules alone.
- `kinhin-rs heal`, `heal approve` and `heal dismiss` show the events and decide about them.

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
- [x] Decision recorded for Foundation Models healing: a call to the helper, and the rules alone until it exists.
- [ ] Foundation Models healing works through the helper.
- [ ] No feature remains Swift-only except those on the helper list in [09](09-macos-helper.md).

**Open questions:** Whether `Video` and `Mobile` ship on Linux and Windows at G6 and G7 or stay macOS-only.
