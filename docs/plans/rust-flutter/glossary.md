# Glossary

> Shared vocabulary for the [Rust + Flutter plan](README.md). Sub-plans use these terms exactly.

| Term | Meaning |
|---|---|
| Engine | The code that decides how many runners to run and provisions them (today `KinhinKit/Fleet`) |
| Daemon | The long-running process hosting the engine and serving the RPC; today Swift, later Rust (`kinhin-daemon`) |
| RPC | The versioned request and response protocol between daemon and clients (app, CLI), see [01](01-contracts.md) |
| Helper | `kinhin-macos-helper`, the small Swift process for Keychain, sandbox probes and service registration ([09](09-macos-helper.md)) |
| Forge | A CI system that hands out jobs: GitHub, GitLab, Gitea/Forgejo, Bitbucket, Azure DevOps, Buildkite |
| Runtime / provider | Where a job runs (Tart, Apple container, Docker, host); a provider implements the `Runtime` trait |
| Instance | One provisioned VM or container managed by a runtime |
| Slice | One sub-plan's worth of ported behavior that can ship and roll back on its own |
| Contract | An interface a second implementation must match: RPC, config schema, on-disk state, CLI output |
| Shadow mode | Rust computes decisions from the same inputs as the Swift engine but does not act; decisions are diffed |
| Acting mode | Rust performs the actions, behind `KINHIN_ENGINE=rust` |
| Trace | A recorded sequence of engine inputs (forge demand, runtime states, config, time) and decisions, replayable on either engine |
| Golden | A checked-in expected output (CLI text, or a screenshot for Flutter) compared byte for byte or within tolerance |
| Gate | A measurable milestone G0 to G7 defined only in the [README](README.md#7-gates) |
| Cutover | Making the Rust daemon, Rust CLI and Flutter app the default ([12](12-cutover-removal.md)) |
| Dual period | The time between shadow mode and the deletion of the Swift code, when both exist |
