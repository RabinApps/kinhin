# R4 YAML: comments, ordering and the config editors

> Decision record for [R4](README.md). **Decided 2026-12-19.** Feeds [03](../03-core-config-state.md) steps 4 and 5.

## Question
Can a Rust YAML library preserve comments and ordering the way the Swift config editors do today?

## Finding that reframes it
Swift does not preserve comments through its YAML library. The editors in `Sources/KinhinKit/Config/ConfigEditors/`, `AccountsConfigEditor` and
`ConfigMigrator` edit the text **line by line**. Yams is used to check that the top level is a mapping, to decode values, to find one key's line and
column (`ToolchainsConfigEditor`), and to validate the result through `ConfigLoader.parse` before the write. Comments and order survive because
untouched lines are never re-serialized.

So the preservation is partial, and it is behavior to reproduce, not a library feature. On a commented test file, the Swift editors:

| Edit | What Swift does to the file |
|---|---|
| Scalar (`max_runners`, `vm.cpu`, `container.cpus`, `alerts.enabled`) | One line changes. The trailing comment stays; its column alignment is lost |
| `labels` | Flow list becomes a block list; the comment moves to the last item |
| Add account | The whole `accounts:` block is rewritten: comments inside it, the blank line and the comment above the next key are lost, quotes become double |
| Docker base image | The whole `docker:` section is rewritten: comments inside it are lost and `max_slots` is written out |
| Add webhook | The whole `webhooks:` list is rewritten with normalized quoting and an explicit `format` |

## Options
| Option | What it is |
|---|---|
| A | Port the text surgery to Rust; use a YAML library only to read, locate and validate |
| B | Edit through a lossless (CST) library: `yaml-edit`, `yaml-rt`, `noyalib`, `yamlpath` + `yamlpatch` |
| C | Deserialize to typed structs and re-serialize (loses every comment; not spiked) |
| D | Bind `libfyaml` through `fyaml` (a C dependency on three OSes; not spiked) |

`rust-yaml` advertises comment round-trips. It was not spiked: its documentation describes a commented value tree, not in-place editing, and option A
made another candidate unnecessary.

## Method
Throwaway spikes on macOS 27, not committed.

- Versions: `yaml-edit` 0.3.6, `yaml-rt` 0.3.4, `noyalib` 0.0.65, `yamlpath`/`yamlpatch` 1.33.1, `serde-saphyr` 3.1.0, `yaml_serde` 0.10, Yams from
  `Package.resolved`.
- Corpus: the 40 `.yml`/`.yaml` files under `Tests/`, `examples/` and `templates/`, parsed and written back unchanged, then one scalar changed per file.
- Reference: a harness linked to `KinhinKit` ran the real Swift editors on a hand-written commented `config.yaml` and on `ConfigLoader.template()`.
  Each library made the same edit and the outputs were compared byte for byte.
- Parser parity: 24 scalar and document edge cases decoded as bool, int, float and string by Yams and by the Rust readers.

**The corpus is weak for this question.** None of the 40 files is a kinhin `config.yaml`; they are workflows, project files and pipeline fragments.
Config fixtures live as string literals inside the Swift tests.

## Evidence

### Round-trip and single-value edits
| Library | Unchanged round-trip | One scalar edit, one line changed | Note |
|---|---|---|---|
| `yaml-edit` | 38 / 40 | 19 / 19 | Fails on two template files that hold a `__PREBUILD__` placeholder |
| `yaml-rt` | 36 / 40 | 18 / 19 | Also rejects two indented job fragments |
| `noyalib` | 38 / 40 | 19 / 19 | Same two placeholder files |
| `yamlpath` / `yamlpatch` | 38 / 40 | 19 / 19 | Same two placeholder files |

The two placeholder files fail every parser tried. Only 19 files have a scalar reachable by mapping keys alone. All four keep CRLF unchanged.

### Structural edits on the commented config
| Edit | `yaml-edit` | `yaml-rt` | `noyalib` | `yamlpatch` |
|---|---|---|---|---|
| Add a section | ok | error | ok, 4-space indent | ok |
| Add a nested key | ok | ok | ok | ok |
| Replace a flow list | ok | ok | ok | becomes block, unquoted |
| Append to a block list | ok | `-` on its own line | refused the YAML fragment; typed-value call ok | ok, but eats a blank line |
| Append at the end of the file | ok | `-` on its own line | typed-value call ok | **corrupts the value** |
| Remove a key | ok | also removes a blank line | ok | ok |

`yamlpatch` appended a webhook above a final comment and produced `format: generic# trailing comment …`. That is still valid YAML, so a
parse-based check does not catch it.

### Byte parity with the Swift editors
| Approach | Identical to Swift |
|---|---|
| Line surgery transcribed to Rust (scalar, nested, new section, labels, remove `base_image`) | **9 / 9** |
| `yaml-edit`, `noyalib`, `yamlpatch` | 1 / 7 (removing a key only) |
| `yaml-rt` | 0 / 7 |

### Parser parity with Yams
Yams reads YAML 1.1 scalars, so existing files may say `yes`, `off` or `012`.

| Reader | Cases differing from Yams | Differences |
|---|---|---|
| `serde-saphyr` | 4 / 24 | `012` as int, `0o12` as float, `1:30` base 60, `!!str 12` as int |
| `yaml_serde` | 8 / 24 | rejects `yes`, `on`, `off`; `012`, `1_000`, `1:30`, `0x1F` float; `<<` merge |
| `noyalib` | 16 / 24 | rejects `yes`, `on`, `off`; accepts duplicate keys; many scalars will not decode as string |

With `legacy_octal_numbers: true`, `serde-saphyr` reads `012` as the integer 10, like Yams. The remaining integer differences (`1:30`, `!!str 12`)
have no plausible use in a kinhin config.

### Swift bugs found on the way
The same harness ran the editors on a CRLF copy of the config:

- `GeneralConfigEditor.apply(.vmCPU)` fails with "not valid YAML": `vm:\r` is not recognized as the section header, so a second `vm:` is appended.
- `AlertsConfigEditor.apply(.enabled(false))` **succeeds and writes nothing**: alerts stay on.
- A rewritten `labels:` block has LF lines in a CRLF file.

These matter more once Windows is a host.

## Decision
**Option A.** Port the line surgery to Rust in `kinhin-config`. Use no comment-preserving library.

- Reader: `serde-saphyr` with `legacy_octal_numbers: true` and default (non-strict) booleans.
- Positions: `ToolchainsConfigEditor` needs a key's line and column. `saphyr-parser` 0.4.1 reports them (line 1-based, column 0-based, in characters;
  Yams columns are 1-based). Prefer `serde-saphyr`'s `Spanned` or its own `granit-parser`, to avoid two parsers; the spike did not test either.
- Keep the rule that nothing is written unless the whole result loads.

Why not B: no candidate reproduces Swift's output, so B changes what users see and breaks the "edit then diff equals Swift's" exit; the structural
edits still need kinhin-specific rules; and all four libraries are young or below 1.0, one of which silently corrupted a value here.

Revisit if Swift is gone and the editors should stop dropping comments inside rewritten sections. `yaml-edit` was the best-behaved candidate.

## Consequences
- 03 step 5 is a port of about 2,000 lines of editor code (plus `ConfigMigrator`), with golden files generated by the Swift editors. No new risk
  from a third-party editor.
- 03 step 4 cannot promise identical errors for invalid YAML: the syntax error text and position come from a different parser. Require the same
  accept or reject result and identical kinhin-authored messages.
- 03 step 4 needs a config corpus first: extract the YAML literals from the Swift tests and add YAML 1.1 cases.
- CRLF: fix it in Swift before generating golden files, or record it as the one intended difference. Rust treats CRLF as a line ending and keeps it.
- Not measured: Linux and Windows, resource limits on hostile input (anchors, deep nesting), and `granit-parser` positions.
