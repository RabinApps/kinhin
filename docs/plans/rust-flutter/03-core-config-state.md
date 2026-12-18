# 03 Core, config and state

> **Phase:** P2 · **Status:** Not started · **Blocked by:** 02 · **Blocks:** 04, 05, 06, 08 · **Gate:** feeds G2
> **Primary sources:** `Sources/KinhinKit/Core/` (5.5k), `Sources/KinhinKit/Config/` (8.7k), `Fleet/FleetStore.swift`, `Fleet/VMRecord*.swift`, `Core/TokenStore*`
> **Destination:** `kinhin-core`, `kinhin-config`

## Goal
Port paths, state files, locks, logging, redaction and the whole config model so Rust reads and writes exactly what Swift does.

**Non-goals:** forges, runtimes, engine logic; Keychain access itself ([09](09-macos-helper.md)).

## Keep / replace
| Swift | Fate | Destination |
|---|---|---|
| `Core/Paths`, `StorageLocations`, `StateFile`, `FileLock`, `Locked`, `TokenFile` | Replace | `kinhin-core` |
| `Core/Log`, `RotatingLogFile`, `LogRedactor`, `SecretMatcher`, `TerminalSanitizer` | Replace | `kinhin-core` |
| `Core/SSHExecutor`, `GuestHostKeyPinning`, `TCPProbe`, `Shell`, `PipeReader` | Replace (OpenSSH subprocess kept) | `kinhin-core` |
| `Core/SelfUpdate*`, `UpdateKey`, `ReleaseVersion` | Replace; key continuity in [11](11-packaging-release.md) | `kinhin-core` |
| `Core/TokenStore*`, `TokenKeySeal` | `CredentialStore` trait here; macOS backend is the helper; sealed-file logic ported | `kinhin-core` |
| `Config/*` model, DTO, loader, migrator, editors, templates, `ConfigSchema` | Replace | `kinhin-config` |
| `Core/Libc`, `CZlib` | Drop (std and a gzip crate) | none |

## Interfaces and contracts
config.yaml keys, token and state file formats from [01](01-contracts.md), byte-compatible. Compatibility rule: Rust writes only keys Swift understands and preserves unknown keys and comments where Swift does.

## Work breakdown
1. Port `Paths`/`StorageLocations` for all three OS conventions. Exit: macOS paths equal Swift's for a fixture home. Test: path parity test.
2. Port `StateFile`, `FileLock`, `TokenFile`. Exit: Rust and Swift lock one file and read each other's writes. Test: cross-process state round-trip.
3. Port logging and redaction. Exit: redaction output equals Swift on the fixture corpus. Test: golden redaction corpus.
4. Port the config model, loader, validation and migrator. Exit: every config in `Tests/` and `examples/` loads with identical normalized output and identical errors. Test: config parity suite.
5. Port config editors (comment- and order-preserving YAML edits). Exit: edit then diff equals Swift's. Test: edit golden files.
6. Define `CredentialStore` and implement backends: sealed file (Linux), Credential Manager (Windows), helper client (macOS). Exit: conformance suite green per OS. Test: shared conformance suite.
7. Port SSH and shell helpers and self-update verification. Exit: update verification accepts and rejects the same fixtures. Test: update fixtures.

## Test migration
`KinhinKitTests/Core*`, `Config*`, `Token*`, `StateFile*`, `LogRedactor*` ported as cargo tests; config fixtures reused verbatim.

## Shadow, cutover and rollback
`KINHIN_ENGINE=rust` is not yet functional; this slice ships as libraries used by 04 to 06. Rollback: nothing depends on it until 06.

## Risks
| Risk | Mitigation |
|---|---|
| YAML round-trip fidelity (comments, ordering) differs from Yams | Choose a comment-preserving library in step 5 or write a minimal editor; golden-file proof |
| Secret handling regressions | Conformance suite and redaction corpus are gating |

## Definition of done
- [ ] Parity suites for paths, state, redaction, config and editors green on three OSes.
- [ ] `CredentialStore` conformance green on every backend available in CI.
- [ ] No Swift file in the table removed yet.

**Open questions:** Which YAML crate preserves comments sufficiently; whether Windows paths need a new state-directory layout (default: `%LOCALAPPDATA%\Kinhin`).
