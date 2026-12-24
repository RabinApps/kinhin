# Appendix: keep vs replace inventory

> **Status:** planned. Line counts are `*.swift` lines at 2026-12-18; refresh when the owning sub-plan starts.
> Fates: **Replace** (port to Rust or Dart), **Keep** (unchanged), **Helper** (stays Swift, in `kinhin-macos-helper`), **Drop** (removed at cutover),
> **Convert** (same content, new format). Master: [README.md](README.md).

## Swift sources

| Path | Lines | Fate | Destination | Owner |
|---|---|---|---|---|
| `Sources/KinhinKit/Fleet/` (ScalePlan*, Autoscaler, FleetReconcile*, FleetLifecycle*, placement, spawn backoff, adoption, store) | 15.3k | Replace | `kinhin-fleet` | [06](06-fleet-engine.md) |
| `Sources/KinhinKit/Fleet/RPC/`, `Fleet/Daemon/` (except LaunchAgent) | ~0.8k + daemon | Replace; wire format kept | `kinhin-daemon` | [06](06-fleet-engine.md) |
| `Sources/KinhinKit/Fleet/Daemon/Daemon+LaunchAgent.swift` | small | Helper | `kinhin-macos-helper` (service registration) | [09](09-macos-helper.md) |
| `Sources/KinhinKit/Fleet/Daemon/Daemon+Systemd.swift` | small | Replace | per-OS service installers in `kinhin-daemon` | [13](13-linux-host.md) |
| `Sources/KinhinKit/Fleet/GitHubScaleSet/` | ~1.5k | Replace | `kinhin-forges` | [04](04-forges.md) |
| `Sources/KinhinKit/Fleet/Healing/` | in Fleet | Replace; `FoundationModelsHealingAdvisor` is Apple-only: Helper or Drop (decide in [07](07-features.md)) | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Forges/` (GitHub, GitLab, Gitea, Bitbucket, AzureDevOps, Buildkit, Forge/, Pipeline/, caches) | 11.8k | Replace | `kinhin-forges` | [04](04-forges.md) |
| `Sources/KinhinKit/Runtimes/OutsideRunner/`, `Runtimes/StepEnvironment/` | 5.1k | Replace | `kinhin-outside` | [05](05-runtimes-images.md) |
| `Sources/KinhinKit/Runtimes/` (Tart, AppleContainer, Docker, Host, pools, ledger; the row above is part of the count) | 13.1k | Replace | `kinhin-runtimes` | [05](05-runtimes-images.md) |
| `Sources/KinhinKit/Runtimes/GuestFirewall/` | in Runtimes | Replace the Swift wrapper; Go `firewall/` binary kept | `kinhin-runtimes` | [05](05-runtimes-images.md) |
| `Sources/KinhinKit/Images/` (preparers, baked images, bootstrap, project detection) | 12k | Replace logic; bootstrap scripts and image specs kept as assets | `kinhin-images` | [05](05-runtimes-images.md) |
| `Sources/KinhinKit/Config/` (model, loader, migrator, editors, schema) | 8.7k | Replace; schema kept | `kinhin-config` | [03](03-core-config-state.md) |
| `Sources/KinhinKit/Core/` (Paths, StateFile, FileLock, Log, redaction, SSH, SelfUpdate, probes) | 5.5k | Replace | `kinhin-core` | [03](03-core-config-state.md) |
| `Sources/KinhinKit/Core/TokenStore*`, `TokenKeySeal`, Keychain repair | in Core | Helper on macOS; trait plus backends elsewhere | `kinhin-macos-helper`, `kinhin-core` | [09](09-macos-helper.md), [03](03-core-config-state.md) |
| `Sources/KinhinKit/Sandbox/`, `Sources/CKinhinSandbox/` | 4.2k | Apple calls: Helper. Policy, launcher and the Linux side: Replace | `kinhin-macos-helper`, `kinhin-features` | [09](09-macos-helper.md), [07](07-features.md) |
| `Sources/KinhinKit/Tasks/` | 5.6k | Replace; `KeychainTaskSecrets` goes through the credential trait | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Setup/` (doctor, setup status, reset, installers) | 4.1k | Replace | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Benchmarks/` | 3.2k | Replace | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Video/` | 2.7k | Replace | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Telemetry/` | 2.3k | Replace; metric and span names kept | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Mobile/` | 2.3k | Replace; embedded templates kept | `kinhin-features` | [07](07-features.md) |
| `Sources/KinhinKit/Workflow/`, `Cache/`, `Alerting/` | 2.0k | Replace | `kinhin-features` | [07](07-features.md) |
| `Sources/kinhin/` (swift-argument-parser, `Commands/`, MCP, Spec) | 10.2k | Replace; surface kept | `kinhin-cli` | [08](08-cli.md) |
| `Sources/kinhin-app/AppState/`, `UI/`, `AppDelegate/`, `Demo/` | ~25k | Replace | Flutter app | [10](10-flutter-app.md) |
| `Sources/kinhin-app/Intents/` | small | Helper or Drop (decide in [09](09-macos-helper.md)) | helper | [09](09-macos-helper.md) |
| `Sources/kinhin-app/Resources/Localizable.xcstrings`, `ForgeIcons` | n/a | Convert to slang files; icons reused | Flutter assets | [10](10-flutter-app.md) |
| `Sources/CZlib/` | n/a | Drop (Rust uses a gzip crate) | none | [03](03-core-config-state.md) |
| `Package.swift`, `Package.resolved`, `Plugins/` | n/a | Replace with `Cargo.toml` and `pubspec.yaml`; a smaller `Package.swift` remains for the helper | root | [12](12-cutover-removal.md) |

## Non-Swift assets

| Path | Fate | Notes | Owner |
|---|---|---|---|
| `firewall/` (Go) | Keep | Built and embedded as today | [05](05-runtimes-images.md) |
| `skills/` | Keep | Update commands only if CLI text changes; `scripts/skills-lint.sh` stays | [12](12-cutover-removal.md) |
| `templates/`, `examples/` | Keep | Mobile templates still embedded by `scripts/mobile-templates-embed.py` until ported | [07](07-features.md) |
| `video/`, `assets/`, `shots/` | Keep | Rebuild the launch video when the app UI changes | [12](12-cutover-removal.md) |
| `website/`, `docs/` | Keep | `docs-sync` markers regenerate from the schema instead of Swift source | [12](12-cutover-removal.md) |
| `design/` | Keep | `kinhin-app.fig` is the legacy SwiftUI design; `kinhin-flutter.fig` is the source for the new app | [10](10-flutter-app.md) |
| `npm/` | Keep structure | Wrappers ship the new binaries; add win32 packages | [11](11-packaging-release.md) |
| `packaging/homebrew` | Keep | Formula and cask point at the new artifacts | [11](11-packaging-release.md) |
| `scripts/` | Replace or keep per script | `check.sh`, `tsan.sh`, `build-*.sh`, `docs-sync.sh`, `l10n-lint.sh` change; signing, notarize, dmg, appcast, install, e2e kept | [12](12-cutover-removal.md) |
| `.github/` workflows | Replace the build and test jobs; keep release and docs jobs | CI matrix on three OSes | [02](02-workspace-harness.md) |
| `CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md` | Rewrite for Rust and Dart at cutover | Rules about design-first, docs and commits stay | [12](12-cutover-removal.md) |
