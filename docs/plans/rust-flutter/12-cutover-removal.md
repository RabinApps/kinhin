# 12 Cutover and removal

> **Phase:** P6 · **Status:** Not started · **Blocked by:** 06, 07, 08, 10, 11 · **Blocks:** 13, 14 · **Gate:** G5
> **Primary sources:** `Package.swift`, `scripts/check.sh`, `scripts/docs-sync.sh`, `scripts/l10n-lint.sh`, `CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md`, `.github/`
> **Destination:** repo root, CI, docs

## Goal
Make Rust and Flutter the default on macOS, then delete the Swift engine, CLI and SwiftUI app with no behavior change.

**Non-goals:** new features; removing the helper.

## Keep / replace
| Item | Fate |
|---|---|
| Swift engine, CLI, SwiftUI app and their tests | Deleted in a separate commit after one full release cycle |
| `Package.swift` | Reduced to the helper target |
| `scripts/check.sh` | Reworked: cargo build, test, clippy, fmt; flutter analyze and test; docs, skills and website checks; helper build |
| `scripts/docs-sync.sh` and its markers | Regenerate from `kinhin-schema` instead of Swift source |
| `docs/forges/*.md` `File.swift:line` citations, `scripts/docs-refs.sh` | Converted to Rust paths |
| `CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md` | Rewritten for Rust and Dart; keep design-first, docs and commit rules |
| `skills/`, `website/`, `docs/` | Updated for any changed text |

## Interfaces and contracts
No contract changes. Defaults flip: `KINHIN_ENGINE` default `rust`, app default Flutter.

## Work breakdown
1. Flip defaults behind a release channel (beta). Exit: one beta release with the new default. Test: beta soak and telemetry opt-in checks.
2. Move `docs-sync` to schema sources and convert doc citations. Exit: `docs-sync --check` and `docs-lint` pass. Test: scripts.
3. Rework `scripts/check.sh`, CI and TSan equivalents (loom, miri where relevant). Exit: CI green on three OSes. Test: CI.
4. Rewrite CLAUDE.md, AGENTS.md and CONTRIBUTING.md. Exit: a new contributor can build and test from the docs. Test: fresh-clone walkthrough.
5. After one full release on the new default: delete Swift engine, CLI, SwiftUI and tests. Exit: only helper Swift remains. Test: full CI and release dry run.
6. Rebuild the launch video and site assets if the UI changed ([docs/making-a-video.md](../../making-a-video.md)). Exit: `website/public` assets current. Test: `scripts/website-check.sh`.

## Test migration
Swift tests deleted with the code they cover; gates move to cargo, Dart, contract, golden and e2e suites.

## Shadow, cutover and rollback
Rollback until step 5: flip the defaults back; Swift still exists. Step 5 is irreversible except through git revert and is its own commit.

## Risks
| Risk | Mitigation |
|---|---|
| A feature gap discovered after deletion | Deletion only after a full release cycle and a feature checklist signed against [07](07-features.md) |
| CI time and tooling changes | Parallelize per crate; cache cargo and flutter artifacts |

## Definition of done
- [ ] All G0 to G4 passed; defaults flipped for one release; Swift deleted in its own commit.
- [ ] Contributor docs and CI describe Rust and Flutter only (plus the helper).
- [ ] G5 criteria shown in CI or a recorded run.

**Open questions:** Length of the dual-default period (default: one release).
