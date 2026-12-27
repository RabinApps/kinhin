# Rust core + Flutter UI: master plan

> **Status:** in progress; no gate is passed yet. The Rust engine, daemon and CLI and the Flutter app are built and run real jobs. What is left is mostly tries on real
> machines and servers, a trace of a live fleet, signing and the cutover: [open work](rust-open-work.md), [test plan](macos-windows-test-plan.md). Status checked on 2026-12-27.
> **Scope decision:** move kinhin from a Swift engine, CLI and SwiftUI app to a Rust core and daemon, a Rust CLI, and one Flutter app for macOS,
> Linux and Windows. A thin Swift helper stays on macOS for Apple-only APIs. Strangler migration: Swift remains the default until cutover.
> **This README is the only document that sets order and gates.** The numbered sub-plans carry the detail and must follow the template in
> [Document rules](#10-document-rules).

## 1. Status and scope

| Decision | Value | Date |
|---|---|---|
| Core language | Rust, with no unsafe code ([rules](rust-core.md#4-rules-for-every-crate)) | 2026-12-24 |
| UI | Flutter, one design system, adaptive shell ([`design/kinhin-flutter.fig`](../../../design/kinhin-flutter.fig)) | 2026-12-18 |
| Swift after cutover | A thin macOS helper only: sandbox checks, service registration | 2026-12-18 |
| Migration style | Strangler: Rust and Swift share the RPC and on-disk state; no big-bang rewrite | 2026-12-18 |
| Hosts | macOS, Linux and Windows | 2026-12-18 |
| Windows runtimes | Docker and host mode now, then Windows containers with Hyper-V isolation through Docker; then Hyper-V VMs, started and not needed for G7 | 2026-12-23, 2026-12-26 |
| Tests | 100% coverage of the new code; e2e for happy and unhappy paths ([test strategy](test-strategy.md)) | 2026-12-23 |
| History | A goal of its own: everything done is recorded for the release and its blog post ([history](history.md)) | 2026-12-25 |

**Out of scope for this plan:**

- Windows guests on Apple Silicon ([windows-vms-apple-silicon.md](../windows-vms-apple-silicon.md)). It becomes a Rust runtime provider after
  gate G5. Nothing is built for it in Swift, and the Rust `Runtime` trait must not make it hard.
- A WSL2 provider on a Windows host. Windows ships with Docker and host mode; [Hyper-V VMs](14-windows-host.md#hyper-v-vms) follow behind the same `Runtime`
  trait, and no gate waits for them.
- New product features. Behavior is frozen during a port; features land in Rust once the slice that owns them has cut over.
- Changes to the shell bootstrap scripts, the Go guest firewall, skills, templates, examples and the launch video pipeline, other than rebuilding
  against the new binaries.

## 2. Principles

1. **Contracts before code.** No slice starts before the RPC, config schema, on-disk state and CLI outputs it touches are frozen ([01](01-contracts.md)).
2. **No behavior change during a port.** A port reproduces the Swift behavior, including its bugs, unless a sub-plan lists the deviation.
3. **State is compatible both ways** until cutover: a fleet started by Swift can be adopted by Rust and the reverse, with no migration step.
4. **The helper API stays tiny.** Only sandbox probes and service registration cross it ([09](09-macos-helper.md)).
5. **A slice ships with its tests.** Code is not ported without the Swift tests for it, or a recorded equivalent ([appendix-test-migration.md](appendix-test-migration.md)).
   New Rust and Dart code has 100% coverage from its first PR, and each slice adds its happy and unhappy e2e cases ([test-strategy.md](test-strategy.md)).
6. **Swift is bug-fix-only** for a slice once that slice reaches shadow mode.
7. **Every step is one PR** and has an exit criterion a reviewer can run.
8. **Docs move with code.** A slice is not done until its docs, `docs-sync` source and skills are updated.
9. **The port keeps its history.** Everything done is recorded in [history.md](history.md) as it happens, for the release notes and the blog post.

## 3. Keep vs replace

Detail per directory: [appendix-inventory.md](appendix-inventory.md). What is still missing compared with the Swift product: [parity.md](parity.md).

| Area | Fate | Destination | Owner |
|---|---|---|---|
| `KinhinKit/Core`, `Config` (YAML + schema) | Replace; **config.yaml schema and on-disk formats kept byte-compatible** | `kinhin-core`, `kinhin-config` | [03](03-core-config-state.md) |
| `KinhinKit/Forges` | Replace | `kinhin-forges` | [04](04-forges.md) |
| `KinhinKit/Runtimes`, `Images` | Replace logic; shell bootstrap scripts and image specs kept as assets | `kinhin-runtimes`, `kinhin-images` | [05](05-runtimes-images.md) |
| `KinhinKit/Fleet` (+ RPC, daemon) | Replace; **wire protocol kept** | `kinhin-fleet`, `kinhin-daemon` | [06](06-fleet-engine.md) |
| `KinhinKit` Tasks, Setup, Telemetry, Alerting, Cache, Benchmarks, Workflow, Mobile, Video | Replace, after the engine | feature crates | [07](07-features.md) |
| `kinhin` CLI | Replace; **commands, flags, output, exit codes kept** | `kinhin-cli` (clap) | [08](08-cli.md) |
| Keychain (`Core/TokenStore*`) | Replace; same entries | `kinhin-core` | [09](09-macos-helper.md#who-may-ask-for-a-token) |
| `Sandbox/`, `CKinhinSandbox`, LaunchAgent | **Keep, as the Swift helper** | `kinhin-macos-helper` | [09](09-macos-helper.md) |
| App Intents (`kinhin-app/Intents/`) | **Keep in Swift, thin**; Dart does the work | `app/macos/Runner/Intents/` | [09](09-macos-helper.md) |
| `kinhin-app` (SwiftUI/AppKit) | Replace | Flutter app | [10](10-flutter-app.md) |
| Signing, notarization, appcast, npm, Homebrew | Keep the process, swap the binaries; add MSI, winget, deb, rpm | release scripts | [11](11-packaging-release.md) |
| `firewall/` (Go), `skills/`, `templates`, `examples/`, `video/`, `website/`, `docs/` | **Keep** | unchanged | [12](12-cutover-removal.md) |
| Swift tests | Port per slice; contract and fixture suites carry over | cargo, Dart, contract, e2e | [appendix-test-migration.md](appendix-test-migration.md) |

## 4. Target architecture

```
 Flutter app (macOS, Linux, Windows)         kinhin CLI (Rust, clap)
            \                                   /
             `--------- versioned RPC ---------'   Unix socket | named pipe | authenticated TCP (remote)
                              |
                     kinhin-daemon (Rust)
   core . config . forges . fleet . runtimes . images . features
                              |
        .--------------------+---------------------.
   CLIs: tart, docker,   OS service managers:   kinhin-macos-helper (Swift, macOS only):
   container, host exec  launchd/systemd/SCM    sandbox probes, service registration
```

Which crate takes what from Swift, and which may depend on which, is in [rust-core.md](rust-core.md#2-crates).

| Crate or package | Responsibility |
|---|---|
| `kinhin-schema` | single source for config and RPC types; generates Rust and Dart |
| `kinhin-domain` | shared types and the `Runtime` and `Forge` traits; no I/O |
| `kinhin-plan` | pure decisions: scaling, routing, placement, backoff |
| `kinhin-core` | paths, state files, locks, logging, redaction, SSH, self-update |
| `kinhin-config` | config.yaml loader, migrator, editors, validation |
| `kinhin-bootstrap` | text of the runner and toolchain scripts |
| `kinhin-forges` | forge adapters and caches |
| `kinhin-runtimes`, `kinhin-images` | runtime providers; image preparation |
| `kinhin-outside` | runners that stay outside the guest, and step environments |
| `kinhin-fleet` | reconcile, lifecycle, healing, adoption |
| `kinhin-features` | tasks, sandbox, doctor, telemetry, alerting, cache, benchmarks, workflow, mobile, video |
| `kinhin-daemon` | RPC server, service lifecycle |
| `kinhin-cli` | command tree; the one binary, which also hosts the daemon |
| `app/` (Flutter) | UI, RPC client only, no in-process engine |
| `kinhin-macos-helper` | Swift; credential, sandbox and service registration calls |

## 5. Sub-plan index

| # | Sub-plan | Phase | Blocked by | Blocks | Gate | Status |
|---|---|---|---|---|---|---|
| 01 | [Contracts](01-contracts.md) | P0 | none | 02 to 14 | G0 | In progress: step 3 in part |
| 02 | [Workspace and harness](02-workspace-harness.md) | P1 | 01 | 03 to 11 | G1 | In progress: the workspace is done, steps 3 and 8 are open |
| 03 | [Core, config, state](03-core-config-state.md) | P2 | 02 | 04, 05, 06, 08 | feeds G2 | In progress: ported, comparison with Swift open |
| 04 | [Forges](04-forges.md) | P2 | 03 | 06 | feeds G2 | In progress: all ported, tries on real servers open |
| 05 | [Runtimes and images](05-runtimes-images.md) | P2 | 03, 09 | 06 | feeds G2 | In progress: all ported, tries on real machines open |
| 06 | [Fleet engine](06-fleet-engine.md) | P3 | 03, 04, 05 | 07, 08, 12 | G2 | In progress: built, shadow and acting mode open |
| 07 | [Features](07-features.md) | P3 | 06 | 12 | feeds G5 | In progress: all but `video record` |
| 08 | [CLI](08-cli.md) | P4 | 06 | 12 | G3 | In progress: all commands but `video record` |
| 09 | [macOS helper](09-macos-helper.md) | P2 | 02 | 05, 12 | feeds G2 | In progress: made, not signed |
| 10 | [Flutter app](10-flutter-app.md) | P5 | 02 (starts against the Swift daemon) | 12 | G4 | In progress: all pages, with the Rust daemon |
| 11 | [Packaging and release](11-packaging-release.md) | P6 | 08, 10 | 12, 13, 14 | feeds G5 | Started: packages, not signed and not released |
| 12 | [Cutover and removal](12-cutover-removal.md) | P6 | 06, 07, 08, 10, 11 | 13, 14 | G5 | Not started |
| 13 | [Linux host](13-linux-host.md) | P7 | 12 | none | G6 | Started: jobs, service and packages, ahead of 12 |
| 14 | [Windows host](14-windows-host.md) | P8 | 12 | none | G7 | Started: Docker, host mode, service and MSI, ahead of 12 |

## 6. Dependency graph and critical path

```
01 -> 02 -> 03 -> 04 -> 06 -> 07 -> 12 -> 13
            |  \-> 05 -/     \-> 08 -/  \-> 14
            \-> 09 -/
      02 -> 10 (parallel from here) -> 11 (also needs 08) -> 12
```

Critical path: 01, 02, 03, 04 or 05, 06, 08, 12. The Flutter app (10) and the helper (09) are off the critical path but gate cutover.

## 7. Gates

| Gate | Owner doc | Exit criteria (all measurable) |
|---|---|---|
| G0 Contracts frozen | [01](01-contracts.md) | RPC wire spec, config JSON Schema and on-disk formats are in `docs/` and versioned; `scripts/golden` covers every CLI command; the app has zero in-process `FleetEngine` uses; contract tests run against the Swift daemon |
| G1 Harness ready | [02](02-workspace-harness.md) | Cargo workspace builds and tests on macOS, Linux and Windows CI; codegen emits Rust and Dart from `kinhin-schema`; the 100% coverage gate fails a PR that misses a line, on all three OSes; the contract runner passes against the Swift daemon; the trace recorder produces traces from a live fleet; core language confirmed |
| G2 Engine parity | [06](06-fleet-engine.md) | Rust engine in shadow mode shows zero decision diffs over 7 days of traces; fixture suites for forges and runtimes green on three OSes; a Swift-started fleet is adopted by Rust and the reverse with no state migration; acting mode runs a real fleet for 7 days with no regressions in the e2e suite; the macOS e2e matrix passes, happy and unhappy |
| G3 CLI parity | [08](08-cli.md) | `scripts/golden` diff is empty; every command in `kinhin --help` exists with the same flags and exit codes; `scripts/e2e.sh` green with the Rust CLI |
| G4 App parity | [10](10-flutter-app.md) | Every page and dialog in `design/kinhin-flutter.fig` is implemented; golden screenshot tests match `design/exports/flutter/` within tolerance; l10n and RTL checks pass; app e2e passes on macOS, happy and unhappy; macOS beta runs beside SwiftUI |
| G5 Cutover | [12](12-cutover-removal.md) | Rust daemon, Rust CLI and Flutter app are the default on macOS; features sub-plan complete; packaging produces signed, notarized artifacts; Swift engine, CLI and SwiftUI deleted in a separate commit after one full release cycle on the new default |
| G6 Linux host | [13](13-linux-host.md) | Linux fleet runs jobs on at least one non-Apple provider; the Linux e2e matrix passes, happy and unhappy; deb and rpm install, upgrade and uninstall cleanly; Flutter runs on Linux |
| G7 Windows host | [14](14-windows-host.md) | Windows fleet runs jobs in Docker and in host mode; the Windows e2e matrix passes, happy and unhappy; MSI installs and upgrades cleanly; Flutter runs on Windows |

G1 to G7 also need the 100% coverage gate green on every OS the gate covers ([test-strategy.md](test-strategy.md#coverage-100)).

A gate is passed when its owner doc's Definition of done is fully checked and its criteria above are shown in CI or a recorded run, not by assertion.

## 8. Cutover and rollback policy

- Engine switch: `KINHIN_ENGINE=swift|rust` (and the matching `config.yaml` key once it exists) selects which daemon starts. Default stays `swift` until G5.
- State round-trip rule: after any Rust run, the Swift daemon must still start from the same state directory, and the reverse. A slice that breaks this does
  not ship.
- Rollback is the flag. No slice may require deleting state to roll back.
- Swift source is deleted only after G5 plus one full release cycle on the new default, in a commit that contains no behavior change.

## 9. Risks and open questions

| Risk | Mitigation | Owner |
|---|---|---|
| Dual maintenance for several phases | Swift is bug-fix-only once a slice is in shadow; features wait for Rust | [06](06-fleet-engine.md) |
| Behavior hidden in 116k lines of tests | Port tests with each slice; recorded traces for the engine | [appendix-test-migration.md](appendix-test-migration.md) |
| Rust port diverges silently | Shadow mode decision diffs and golden outputs gate every slice | [06](06-fleet-engine.md), [08](08-cli.md) |
| Helper boundary grows | Fixed method list, versioned, reviewed in each PR that touches it | [09](09-macos-helper.md) |
| Flutter menu bar and native feel on macOS | Prototype the tray in 10 step 1; keep a small native status item if it falls short | [10](10-flutter-app.md) |
| Signing, notarization and updater assume Swift binaries | Budgeted as its own sub-plan, run in parallel from G1 | [11](11-packaging-release.md) |
| 100% coverage is met with tests that assert nothing | Error paths assert message and state; reviewers reject coverage-only tests; the exclusion list is reviewed | [test strategy](test-strategy.md) |
| Windows e2e needs a machine that runs Linux containers | Settled in 14 step 1; a self-hosted Windows machine if hosted runners cannot | [14](14-windows-host.md) |
| Credential storage differs per OS | `CredentialStore` trait with per-OS backends and a shared conformance suite | [03](03-core-config-state.md) |
| Schedule risk from the size (121k lines) | Critical path is explicit; non-engine features follow cutover order | this README |

Open questions: whether the tray is Flutter or a small native
shim ([10](10-flutter-app.md)).

## 10. Document rules

1. Every `NN-*.md` follows this template, in this order: **Header** (Phase, Status, Blocked-by, Blocks, Gate, Primary sources with line counts,
   Destination); **Goal** and **Non-goals**; **Keep / replace**; **Interfaces and contracts**; **Work breakdown**; **Test migration**; **Shadow, cutover
   and rollback**; **Risks**; **Definition of done** and **Open questions**.
2. A work-breakdown step names its deliverable, its exit criterion and the test that proves it, and is small enough to be one PR. The coverage and
   e2e rules in [test-strategy.md](test-strategy.md) apply to every step without being repeated in it.
3. Only this README defines order, dependencies and gates. A sub-plan may state its own header values but must match the index in section 5.
4. A sub-plan changes through a PR that also updates its Status here.
5. Line counts and paths in headers come from the repository at the time of writing; refresh them when a sub-plan starts.
6. Finished work adds an entry to [history.md](history.md) in the same push.
7. Run `scripts/docs-lint.sh` after editing anything here.

Supporting docs: [Rust core design](rust-core.md), [open work on the Rust core](rust-open-work.md), [bugs found in the Swift product](swift-bugs.md), [Flutter app design](flutter-design.md), [Flutter app architecture](flutter-architecture.md), [glossary](glossary.md), [decision log](decision-log.md), [history of the port](history.md), [user migration](user-migration.md), [test strategy](test-strategy.md), [test plan for macOS and Windows](macos-windows-test-plan.md), [research index](research/README.md).

Sub-plans: [01](01-contracts.md), [02](02-workspace-harness.md), [03](03-core-config-state.md), [04](04-forges.md), [05](05-runtimes-images.md),
[06](06-fleet-engine.md), [07](07-features.md), [08](08-cli.md), [09](09-macos-helper.md), [10](10-flutter-app.md), [11](11-packaging-release.md),
[12](12-cutover-removal.md), [13](13-linux-host.md), [14](14-windows-host.md). Appendices: [inventory](appendix-inventory.md),
[test migration](appendix-test-migration.md).
