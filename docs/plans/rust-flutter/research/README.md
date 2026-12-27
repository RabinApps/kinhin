# Research index

> Time-boxed research that can change the [plan](../README.md). Each item produces one decision record in this folder (question, options, method,
> evidence, decision, consequences). No production code; spikes are throwaway and their measurements are committed.

| # | Question | Resolves | Status |
|---|---|---|---|
| R1 | Rust or Go for the core (fake `Runtime`, Windows named pipe, Hyper-V/WSL2 call in each) | [README open question](../README.md#9-risks-and-open-questions), gate G1 | Not started |
| R2 | Is Flutter desktop good enough: tray on three OSes, Wayland, multi-window, login item, a11y, RTL, memory and startup versus SwiftUI | [10](../10-flutter-app.md) step 1 | Not started |
| R3 | Helper transport (stdio versus XPC). The Keychain is [settled](../09-macos-helper.md#who-may-ask-for-a-token), apart from "Always Allow" with the real signature | [09](../09-macos-helper.md) | Not started |
| R4 | Rust YAML crate that preserves comments and order like Yams, against the 40 YAML fixtures in `Tests/`, `examples/`, `templates/` | [03](../03-core-config-state.md) step 5 | **Done:** [port the line edits, no round-trip library](R4-yaml.md) |
| R5 | Can Swift record deterministic traces for shadow diffs | [02](../02-workspace-harness.md) step 4, [06](../06-fleet-engine.md) | **Partial, see below** |
| R6 | Remote and Windows RPC security model | [14](../14-windows-host.md), [06](../06-fleet-engine.md) | Not started; see the note below |
| R7 | Linux and Windows provider matrix | [13](../13-linux-host.md), [14](../14-windows-host.md) | Not started |
| R8 | Packaging and signing logistics and lead times | [11](../11-packaging-release.md) | Not started |
| R9 | Which forges, runtimes and OS versions users actually run (opt-in telemetry, beta feedback) | porting order in [04](../04-forges.md), [05](../05-runtimes-images.md) | Not started |
| R10 | Drop Rust and write the daemon in Dart too | [R10](R10-all-dart.md), core language | **Measured on macOS and Linux arm64**; Windows untested |
| R11 | How fast is the Swift CLI, daemon and Gitea client today | the reference for every later speed or size comparison | **Measured on Linux x86_64 with Gitea 1.26**: [baseline](R11-swift-baseline.md); macOS not measured |

## R6 input: Unix sockets on Windows (from reading, 2026-12-24)
The [Dart changelog](https://github.com/dart-lang/sdk/blob/main/CHANGELOG.md) adds `AF_UNIX` sockets on Windows to `dart:io` in 3.11, without datagram sockets, ancillary data or abstract addresses.
[R10](R10-all-dart.md) says there are none. **Unverified:** nobody has run it on Windows. If it works, the app needs no named-pipe code. R6 then has to show how the daemon checks
that the caller is the same user, since the Unix uid check has no direct match there.

Not needed since 2026-12-27: the CLI in the app's bundle [carries the calls](../../../rpc-protocol.md#the-relay-of-the-app) to the named pipe.

## R5 partial finding (from reading the code, 2026-12-18)
`Sources/KinhinKit/Fleet` has about 132 direct uses of `Date()`, `ContinuousClock`, `Task.sleep`, random or `UUID()`, and only about 5 injected clock
parameters. `ScalePlan.swift` calls `Date()` directly. Consequence: a trace must record the "now" value (and any random or UUID) with every decision, and
the Rust port must take time as an explicit input, not read the clock. Shadow diffs compare decisions given recorded time, never wall-clock behavior.
Remaining work for R5: list every nondeterministic input per reconcile tick and prototype the recorder.
