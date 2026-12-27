# 10 Flutter app

> **Phase:** P5 · **Status:** In progress: all pages, the wizard and the sheets are built and work with the Rust daemon, tried on Linux ([what is missing](flutter-architecture.md#9-not-there-yet)) · **Blocked by:** 02 (builds against the Swift daemon first) · **Blocks:** 12 · **Gate:** G4
> **Primary sources:** `design/kinhin-flutter.fig`, `design/exports/flutter/` (light and dark), `Sources/kinhin-app/` (25.9k), `Resources/Localizable.xcstrings`
> **Destination:** `app/` (Flutter, macOS, Linux, Windows)

## Goal
One Flutter app that is a pure RPC client and matches every page and dialog in the shared design, in any window from 350 × 500 up.
Screens, breakpoints, window size and the RPC methods the app still lacks: [flutter-design.md](flutter-design.md).
Layers, state, text, packages and tests: [flutter-architecture.md](flutter-architecture.md).

**Non-goals:** invented pages (Hosts, Capacity and a standalone Logs page do not exist today); features beyond the current SwiftUI app.

## Keep / replace
| Swift | Fate | Destination |
|---|---|---|
| `AppState/` (`FleetController`, poller, alerts, presenters) | Replace | Dart state layer over the RPC client |
| `UI/SwiftUI/*`, `MainTabsWindowController`, `AlertKit` | Replace | Flutter widgets per `kinhin-flutter.fig` |
| `AppDelegate/`, menu bar item | Replace; native shim only if the tray prototype fails | Flutter tray plugin |
| `AppPreferences`, `UpdatePreferences` | Replace | Dart settings over config RPC |
| `Localizable.xcstrings` | Convert | slang files, filled by `app/tool/import_translations.dart` |
| `Demo/` | Replace | Fake RPC backend for screenshots and demos |
| `design/kinhin-app.fig` | Kept as legacy reference until cutover | n/a |

## Interfaces and contracts
RPC client generated from `kinhin-schema`; the app never links the engine. UI follows `design/kinhin-flutter.fig` (tokens, components, adaptive shell per OS). UI changes start in the `.fig` (CONTRIBUTING.md, "Design first").

## Work breakdown
1. Prototype the tray or menu bar item on macOS, Windows and Linux. Exit: show, hide and click-through work on each. Test: manual matrix. Decides the native-shim question.
2. RPC client, polling and state layer with a fake backend. Exit: Fleet screen renders from the fake; the window stops at 350 × 500 on each OS. Test: state unit tests.
3. Shared tokens and components from the `.fig`. Exit: tokens sheet reproduced. Test: golden widget screenshots.
4. Pages: Fleet (all modes), Tasks (list, empty, daemon stopped, detail, running). Exit: match exports. Test: golden screenshots light and dark.
5. Pages: Runtimes, Accounts, Toolchains, Isolation, Diagnostics (six tabs), Settings. Exit: match exports. Test: goldens.
6. Setup wizard, every sheet and dialog, alerts, menu states. Exit: match exports. Test: goldens.
7. Localization (slang, German), RTL mirroring, accessibility (labels, focus order, contrast). Exit: l10n lint and a11y checks pass. Test: golden RTL and German frames, `flutter test`.
8. macOS beta beside SwiftUI, then Linux and Windows builds. Exit: G4 criteria. Test: `integration_test` on each OS against a real daemon, with the app cases in [test-strategy.md](test-strategy.md).

## Test migration
`KinhinAppTests` state and presenter tests ported to Dart; AppKit-specific tests dropped. Goldens and app e2e are new. Dart code is at 100% line coverage from the first page.

## Shadow, cutover and rollback
Starts against the Swift daemon, whose RPC serves only Fleet and part of Diagnostics; the other pages need methods that only the Rust daemon will have ([flutter-design.md](flutter-design.md#what-the-rpc-lacks)), so the macOS beta (step 8) waits for it. SwiftUI remains the default until G5. Rollback: keep shipping SwiftUI.

## Risks
| Risk | Mitigation |
|---|---|
| Flutter tray quality on macOS | Step 1 prototype; keep a small native status item if needed |
| Most pages need RPC methods that do not exist | [flutter-design.md](flutter-design.md#what-the-rpc-lacks) lists them per page; the fake backend unblocks the UI |
| Design drift from `.fig` | Golden tests compare against exports; design changes go through the `.fig` first |
| Accessibility regressions vs SwiftUI | Checklist per page in step 7 |

## Definition of done
- [ ] Every frame in `kinhin-flutter.fig` has an implemented screen with a passing golden.
- [ ] English, German and RTL checks pass.
- [ ] Runs on macOS, Linux and Windows.
- [ ] App e2e passes on each OS, happy and unhappy.

**Open questions:** none. The tray uses `nativeapi`; try it by hand on macOS and Windows before the beta.
