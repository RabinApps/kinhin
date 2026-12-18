# Rust core + Flutter UI for a universal (Mac, Linux, Windows) CI machine manager

## Context
kinhin is ~121k lines of Swift: `KinhinKit` engine (~85k), `kinhin` CLI (~10k), SwiftUI/AppKit menu bar app (~26k). It orchestrates Tart/Apple VMs on
Apple Silicon. The product direction is now a universal CI machine: Mac, Linux and Windows hosts. This changes the answer from "don't" to
"yes, but incrementally".

## Recommendation: yes, move to a Rust core + Flutter UI, as a strangler migration, not a rewrite-and-freeze

### Why it is now worth it
- Swift on Windows is the blocker: Foundation, swift-nio, grpc-swift, OTel-swift and Yams are all second-class there, and the toolchain/CI story is thin.
  Rust is first-class on all three OSes (tokio, `windows` crate for Hyper-V/HCS/WSL, KVM/libvirt/Firecracker on Linux, `objc2` where macOS needs it).
- One engine, one binary per OS, no runtime/GC, easy static packaging (MSI, deb/rpm, brew), good FFI if embedding is ever needed.
- Flutter desktop covers all three with one UI codebase; a SwiftUI app can never ship on Linux/Windows.

### What does not change
- macOS VMs run only on Apple hardware (licence + Virtualization.framework). Mac runners still need Mac hosts. So the model is a controller
  plus per-OS host agents, each with that OS's runtime providers: macOS (Tart, Apple VZ, `container`), Linux (KVM/QEMU, Firecracker, Docker),
  Windows (Hyper-V, WSL2, Docker). The runtime protocol in `docs/runtimes.md` is already the right seam.
- The provider work (new Linux/Windows runtimes) is the larger effort; the language port is the smaller one. Do not conflate them.

### Target architecture
1. `kinhin-core` (Rust): fleet engine, reconcile loop, capacity, autoscale, forge adapters, scale-set listener, healing, config, telemetry.
2. `kinhin-daemon` (Rust): hosts core, exposes a versioned RPC (Unix socket / named pipe locally, authenticated TCP/WebSocket remote).
   Schema-first (protobuf or JSON-schema) so Rust and Dart bindings are generated.
3. Runtime providers as plugins behind the runtime protocol. The macOS ones that need Apple frameworks may stay a thin Swift helper
   (XPC/stdio) until Rust bindings are proven; this avoids rewriting Virtualization.framework glue early.
4. `kinhin` CLI (Rust, thin RPC client).
5. Flutter app (macOS, Linux, Windows): RPC client only, no engine in-process. Tray/menu bar via `tray_manager`/`window_manager`;
   native bits (Keychain, login item, notifications) via small platform channels.

### Migration order (each step ships and keeps the Swift product working)
0. Freeze the contract: document today's daemon Unix-socket RPC (`docs/architecture.md`); make the SwiftUI app RPC-only
   (audit `FleetEngine` use in `Sources/kinhin-app`). This is valuable even if the plan stops here.
1. Define the RPC schema from that contract; generate Rust and Dart types. Golden-test fixtures from the Swift daemon.
2. Rust daemon skeleton speaking the same RPC. Run it against the existing Swift CLI/app via a flag (dual-stack, contract tests prove parity).
3. Port in vertical slices, lowest-risk first: config + state store -> capacity -> one forge adapter (GitHub) -> reconcile/autoscale ->
   scale-set listener -> remaining forges -> healing -> telemetry. Swift engine remains the default until a slice reaches parity.
4. Linux host first (Docker then KVM provider): cheapest new OS, validates the cross-platform engine.
5. Flutter app in parallel from step 1 against the Swift daemon; reach parity with the SwiftUI screens, then retire SwiftUI.
   Keep `design/kinhin-app.fig` as the source of truth (design-first rule in CONTRIBUTING.md).
6. Windows host: Hyper-V/WSL2 provider, named-pipe RPC, MSI, service install.
7. Retire Swift engine once Rust passes the same contract/e2e suite; keep the Swift macOS helper only if still needed.

### UI decision: one design system, adaptive shell (proposal C)
- Same information architecture, components, tokens, copy and brand on every OS (one Flutter component library, one `.fig` source of truth).
- Adapt only the OS contract: window chrome and control side, menu bar item vs tray icon, Cmd vs Ctrl shortcuts, system font, corner radius/density,
  light/dark and accent following the OS, native file dialogs, notifications and credential store.
- Rejected: A (pixel-identical everywhere) feels foreign on Mac and Windows; B (three native UIs) triples cost and lets features drift.
- Design work, once approved: add a "Cross-platform" page to `design/kinhin-app.fig` via the `openpencil` CLI (design-first rule in
  CONTRIBUTING.md): shared token set, component library, Fleet/Runners/Tasks screens, then macOS, Windows and Linux shell variants and a tray/menu popover for each.

### DONE: `design/kinhin-flutter.fig` (existing pages only)
Built at the user's request, then reworked to mirror only pages that exist in the app today (compared against `design/kinhin-app.fig` and
`Sources/kinhin-app`): Fleet (running, paused, needs setup, not responding, compact 650), Tasks (list, empty, daemon stopped, detail, running),
Runtimes, Accounts, Toolchains, Isolation, Diagnostics (Health, Logs, Benchmarks, Containers, Tools, Isolation), Settings, the 3-step setup
wizard, every sheet and dialog (Add Route, Container pool, Edit config, Add webhook, Install tart, Homebrew missing, Choose a Linux runtime, six
confirmations, job detail and steps, Test a workflow, Make a video, Run a Command, New Task empty/filled/error), config-problem, idle, pinned-queue
and isolation states, German and right-to-left variants (layout mirrored; the CLI bundles only Inter, so Arabic copy is not drawn), the menu
bar/tray in five states on macOS, Windows and Linux, and a tokens and components sheet. Light and dark, `openpencil lint` 0 errors. No new pages
(no Hosts, Capacity or standalone Logs): per-OS runtime providers and host management get designed when scoped. Copy follows the existing pages;
platform-neutral wording (Keychain, Tart, Apple container) is a follow-up once the Linux and Windows providers exist. Not built: compact 650 for
pages other than Fleet, and 390/768 remote variants (not existing pages).

### Risks and mitigations
- Long dual maintenance: contract tests are the gate; no slice is cut over without them; feature work lands on the Swift side only until its slice moves.
- Flutter menu-bar polish on macOS is below SwiftUI: accept, or keep a tiny native macOS status item that opens the Flutter window.
- Team Rust ramp-up and 85k lines of behaviour encoded in tests: port the tests with the code (`Tests/` is the spec).
- Go is a legitimate alternative core (the guest `firewall/` is already Go, faster to port); Rust is preferred here for FFI, no GC and
  Windows/OS-API bindings. Decide before step 2.
- Docs/scripts/CI (`scripts/check.sh`, docs-sync from Swift source, website pipeline, release packaging) assume Swift; each needs a Rust equivalent.

## Critical files to inspect first
- `Package.swift`, `docs/architecture.md`, `docs/runtimes.md`, `docs/security.md`
- Runtime protocol and daemon RPC under `Sources/KinhinKit`
- `Sources/kinhin-app/AppState`, `AppDelegate` (in-process engine coupling)
- `scripts/check.sh`, `scripts/docs-sync.sh`, `packaging/`

## Verification (step 0)
- `scripts/check.sh`; `grep -rn "FleetEngine" Sources/kinhin-app` shows no in-process uses; app runs against the daemon only.
