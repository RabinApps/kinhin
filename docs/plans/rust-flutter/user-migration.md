# User migration

> What an existing user experiences when kinhin moves from the Swift implementation to Rust and Flutter. Applies from the first beta with the Rust
> engine until the Swift code is deleted ([12](12-cutover-removal.md)). Master: [README](README.md).

## Promises
1. No manual migration: `config.yaml`, the state directory, tokens and installed images keep working ([principle 3](README.md#2-principles)).
2. The running fleet survives an upgrade: the new daemon adopts existing instances ([06](06-fleet-engine.md)).
3. Every step can be undone by one switch back to the Swift engine until deletion.
4. Commands, flags, output and exit codes of `kinhin` do not change; scripts keep working.

## Stages the user sees
| Stage | What changes | How to opt in or out |
|---|---|---|
| 0. Contracts release | Nothing visible; app talks to the daemon over RPC only ([01](01-contracts.md)) | automatic |
| 1. Rust engine beta | Opt-in `KINHIN_ENGINE=rust`; shadow mode runs silently and reports diffs only if telemetry is on | env var or config key |
| 2. Flutter app beta | A second app beside SwiftUI, same daemon | separate download or channel |
| 3. New default | Rust daemon and CLI and Flutter app are default on macOS; `KINHIN_ENGINE=swift` still works | channel setting |
| 4. Swift removed | The flag and Swift binaries are gone; the helper stays | none |

## Upgrade and rollback checklist (each stage's release notes carry it)
- Keychain: tokens stay readable; the first run after a signature change may prompt "Always Allow" once (see `scripts/local-signing-setup.sh` for why).
- Daemon: restart is automatic (`Daemon+Restart`); jobs in flight drain first.
- Config: unknown keys are preserved; a config the Rust loader rejects fails the same way and with the same message as Swift.
- Rollback: set the engine flag back, restart the daemon; state is unchanged. After stage 4 rollback means installing the last Swift release.
- Updates: the same signing key and feed format, so old clients can update ([11](11-packaging-release.md)).

## Communication plan
Changelog entry per stage (`CHANGELOG.md`), a docs page `docs/upgrading.md` section per stage, and a beta-channel announcement; the telemetry doc states exactly
what shadow-mode reporting sends.
