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
| open | Rust versus Go for the core (default Rust) | Go | decided at G1, [02](02-workspace-harness.md) |
| open | Tray or menu bar in Flutter versus a small native shim | n/a | [10](10-flutter-app.md) |
| open | App Intents kept as a Swift target or dropped | n/a | [09](09-macos-helper.md) |
