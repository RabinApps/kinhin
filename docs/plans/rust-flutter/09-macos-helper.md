# 09 macOS helper

> **Phase:** P2 · **Status:** Not started · **Blocked by:** 02 · **Blocks:** 05, 12 · **Gate:** feeds G2
> **Primary sources:** `Sources/KinhinKit/Core/TokenStore*.swift`, `TokenKeySeal.swift`, `Sources/KinhinKit/Sandbox/` (4.2k), `Sources/CKinhinSandbox/`, `Fleet/Daemon/Daemon+LaunchAgent.swift`, `Sources/kinhin-app/Intents/`
> **Destination:** `kinhin-macos-helper` (Swift, small `Package.swift` target), bundled in the app

## Goal
Keep, as a minimal Swift process, exactly the Apple-only calls Rust cannot or should not make: Keychain, sandbox probes and service registration.

**Non-goals:** any engine logic; growing the API without a README gate review.

## Keep / replace
| Swift | Fate |
|---|---|
| Keychain access (`TokenStore`, repair, timed SecItem) | Kept in the helper |
| `Sandbox/`: `sandbox_check`, `csops`, sandbox user, macOS reaper, and `CKinhinSandbox` | Kept in the helper |
| `Sandbox/`: policy, read rules, `SrtLauncher`, and the bubblewrap side that Linux uses | Moves to Rust ([rust-core.md](rust-core.md#2-crates)) |
| LaunchAgent and SMAppService registration | Kept in the helper |
| App Intents (`Intents/`) | Kept, but not in the helper: in the Flutter app's Runner (`app/macos/Runner/Intents/`), where they ask Dart ([Flutter architecture](flutter-architecture.md#6-native-code)) |
| Everything else in these files | Moves to Rust |

## Interfaces and contracts
JSON over stdio (XPC later if needed). Versioned. Methods (the entire allowed surface): `credential.get/set/delete/list`, `credential.repair`, `sandbox.check`, `sandbox.user.create/delete`, `service.register/unregister/status`, `ping`. Adding a method requires updating this file and the README risk table.

## Work breakdown
1. Define the protocol and the Rust client in `kinhin-core`. Exit: ping and version negotiation. Test: client-helper contract tests.
2. Extract Keychain code into the helper unchanged. Exit: `credential.*` passes the shared conformance suite from [03](03-core-config-state.md). Test: conformance suite on a Mac runner.
3. Extract sandbox probes and user management. Exit: sandboxed task e2e green. Test: sandbox e2e and `CTestSandbox` tests.
4. Extract service registration. Exit: login item or LaunchAgent installs and removes cleanly. Test: install-test script.
5. Package, sign and notarize with the app ([11](11-packaging-release.md)). Exit: helper passes Gatekeeper inside the bundle. Test: `packaging/verify-signature.sh`.
6. App Intents: built in the Flutter app's Runner (2026-12-24). Exit: Shortcuts actions work against the Rust daemon. Test: Dart tests and a manual checklist.

## Test migration
Keychain and sandbox tests in `KinhinKitTests` stay with the helper; `CTestSandbox` stays.

## Shadow, cutover and rollback
Helper ships first, used by the Swift engine too, so Keychain access is exercised long before cutover. Rollback: the Swift engine calls the same code in process.

## Risks
| Risk | Mitigation |
|---|---|
| Keychain "Always Allow" breaks when the helper's signature differs | Sign the helper with the same identity as the app; test upgrade path (see `scripts/dev-run.sh`) |
| API creep | Fixed method list reviewed in every PR touching the helper |

## Definition of done
- [ ] Protocol documented; method list closed.
- [ ] Swift and Rust engines both use the helper for Keychain.
- [ ] Signed and notarized in the app bundle.

**Open questions:** Stdio versus XPC.
