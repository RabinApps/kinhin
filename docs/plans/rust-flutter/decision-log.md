# Decision log

> Dated decisions for the [Rust + Flutter plan](README.md). A reversal adds a new row that supersedes an old one; rows are never edited away.

| Date | Decision | Alternatives rejected | Where it applies |
|---|---|---|---|
| 2026-12-18 | Move to a Rust core and Flutter UI as an incremental strangler migration | Stay Swift-only; big-bang rewrite | whole plan |
| 2026-12-18 | The product targets macOS, Linux and Windows hosts, so Swift's weak Windows story is the main driver | Keep macOS-only | [README](README.md#1-status-and-scope) |
| 2026-12-18 | One shared design system with an adaptive shell, not per-platform UIs | Native UI per platform; fully identical chrome | [10](10-flutter-app.md), `design/kinhin-flutter.fig` |
| 2026-12-18 | Design covers only pages that exist today | Inventing Hosts, Runners, Capacity pages | [10](10-flutter-app.md) |
| 2026-12-18 | A thin Swift macOS helper stays for Keychain, sandbox probes, service registration | Rust everywhere; two permanent engines | [09](09-macos-helper.md) |
| 2026-12-18 | Windows guests on Apple Silicon is out of scope, built later in Rust, nothing in Swift | Ship it in Swift first | [README](README.md#1-status-and-scope) |
| 2026-12-18 | Plan is a master README plus numbered sub-plans on one template | One long plan | [README](README.md#10-document-rules) |
| 2026-12-24 | Tray and menu bar through the `nativeapi` package, no shim of our own | A native shim per system; `system_tray` (last release 2023) | [10](10-flutter-app.md) |
| open | App Intents kept as a Swift target or dropped (settled on 2026-12-24, below) | n/a | [09](09-macos-helper.md) |
| 2026-12-23 | Windows hosts run jobs in Docker and in host mode; Windows VMs come later, so G7 no longer accepts "at least one provider" | Hyper-V or WSL2 provider in G7 | [14](14-windows-host.md), [README](README.md#7-gates) |
| 2026-12-23 | 100% coverage of new Rust and Dart code from the first PR, and e2e for happy and unhappy paths on every host and runtime | A lower threshold; a gate added at cutover; covering the Swift code that is being replaced | [test strategy](test-strategy.md), [02](02-workspace-harness.md) |
| 2026-12-24 | The Flutter window's minimum is 350 × 500 on every OS, with a responsive layout | The SwiftUI app's 650 × 480 | [Flutter app design](flutter-design.md#5-window-size), `design/kinhin-flutter.fig` |
| 2026-12-24 | Large desktop windows get two and three columns of cards | One centered column, as in SwiftUI | [Flutter app design](flutter-design.md#desktop-widths) |
| 2026-12-24 | The RPC methods the app still lacks are added to the Rust daemon only, so the app's macOS beta waits for it | Adding them to the Swift daemon too | [Flutter app design](flutter-design.md#what-the-rpc-lacks), [10](10-flutter-app.md) |
| 2026-12-24 | The Rust daemon serves a named pipe on Windows. Whether the app can use it, or needs a Unix socket, is still open | A Unix socket: on Windows nothing tells the daemon who the caller is | [Flutter app design](flutter-design.md#transport-per-os), [14](14-windows-host.md) |
| 2026-12-24 | Shared types and the `Runtime` and `Forge` traits live in one crate without I/O, and pure decisions in another | One crate per Swift folder, which cannot compile because the folders use each other | [rust-core.md](rust-core.md#2-crates) |
| 2026-12-24 | The Linux side of the task sandbox and the outside runner are ported to Rust | Keeping all of `Sandbox/` in the macOS helper | [05](05-runtimes-images.md), [09](09-macos-helper.md) |
| 2026-12-24 | The first slice that runs a real job is Docker with Gitea on Linux | Tart with GitHub on macOS, where every test run needs a Mac | [rust-core.md](rust-core.md#7-build-order) |
| 2026-12-24 | The core is Rust: Alex asked for the Rust work to start, so step 02.9 needs no spike and 02 starts before 01 is closed | Go; waiting for G0 | [02](02-workspace-harness.md) |
| 2026-12-24 | No unsafe code in any crate, with no exceptions so far | Unsafe allowed in per-OS modules | [rust-core.md](rust-core.md#no-unsafe-code) |
| 2026-12-24 | The Rust core includes the queue ETA of the open pull requests 283 and 284 (Alex asked for it) | Waiting until they merge | [rust-core.md](rust-core.md#queue-eta) |
| 2026-12-24 | State in the Flutter app: `ChangeNotifier` with provider | `ChangeNotifier` alone, as planned before; Riverpod or Bloc | [Flutter architecture](flutter-architecture.md#3-state-provider) |
| 2026-12-24 | Text in the Flutter app: slang, filled from the SwiftUI app's string catalog | ARB files with `gen_l10n`, as planned before | [Flutter architecture](flutter-architecture.md#4-text-slang) |
| 2026-12-24 | The Flutter app is started with Fleet, on a fleet in memory, before step 1 (tray) is done | The tray prototype first | [10](10-flutter-app.md) |
| 2026-12-24 | Tokens on Windows are in the Windows Credential Manager, through `windows-native-keyring-store` | A file sealed with DPAPI: the safe crates for it have few users, and the one that seals for a user is built on `winapi` | [03](03-core-config-state.md), [state-format.md](../../state-format.md#8-secrets) |
| 2026-12-24 | Notifications through the `flutter_local_notifications` package; the machine is kept awake with each system's own means | A native shim of our own per system; `wakelock_plus`, which keeps the screen on | [Flutter architecture](flutter-architecture.md#6-native-code) |
| 2026-12-24 | App Intents stay, in the Flutter app's Runner: Swift declares them and Dart does the work | Dropping them; a Swift target of their own that calls the RPC, which the app's menus and tray would not follow | [09](09-macos-helper.md), [Flutter architecture](flutter-architecture.md#6-native-code) |
| 2026-12-24 | The replacement has the same features as the Swift product; only the app's design differs (Alex asked for it). So Foundation Models healing, Video and Mobile stay in the first release | Leaving some for later, as 07 allowed | [parity.md](parity.md) |
| 2026-12-24 | The Flutter app's bundle contains the CLI, which installs and repairs the daemon and checks a machine without one | An installer written in Dart | [parity.md](parity.md#2-the-app-without-a-daemon) |
| 2026-12-24 | kinhin asks the macOS Keychain itself, from Rust; the helper gets no Keychain methods. Supersedes that part of the row of 2026-12-18 | A helper that checks who asks: its parent proves nothing; an XPC service, which Rust cannot call safely | [09](09-macos-helper.md#who-may-ask-for-a-token) |
| 2026-12-26 | Jobs on Windows get Windows containers with Hyper-V isolation, through the Docker provider; Hyper-V VMs come later | Hyper-V VMs first, which need images, a way in and a provider of their own | [14](14-windows-host.md#windows-containers) |
| 2026-12-26 | Alex's reading: CI counts as test and development use in the license of the Windows container images. The check of the full text stays open | Waiting for that check before writing any code | [14](14-windows-host.md#windows-containers) |
| 2026-12-26 | Hyper-V is driven through Windows PowerShell, and scripts reach a VM over PowerShell Direct (Alex asked to start Hyper-V VMs) | Hyper-V's own API (HCS), which needs unsafe code; SSH, which needs a network and a server in the guest | [14](14-windows-host.md#hyper-v-vms) |
| 2026-12-26 | Alex's reading, for Windows in general: CI counts as test and development use. The check of the full text stays open, for the containers and for the VMs | Waiting for that check before writing any code | [14](14-windows-host.md#hyper-v-vms) |
| 2026-12-26 | The rules that keep Hyper-V VMs off the network come before building images, and `strict` stays refused on Windows until an attack test passes on a real Windows 11 Pro PC (Alex asked for as much as possible) | Images first, as planned before | [14](14-windows-host.md#hyper-v-vms) |
| 2026-12-26 | All base disks of Hyper-V VMs share one stored password, and `hyperv.user` is `kinhin` unless the config says otherwise | One password for each image: a fleet would lose its VMs when a new disk is made; `Administrator`, which Windows 10 and 11 keep locked | [14](14-windows-host.md#hyper-v-vms) |
| 2026-12-26 | The rules for strict VMs are in the code, and only tests can turn them on | Leaving them out until a PC is there; a hidden setting in the config, which somebody would use | [14](14-windows-host.md#hyper-v-vms) |
