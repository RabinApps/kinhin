# CLI goldens

What the `kinhin` binary prints and how it exits, for every command and `--json` shape, so another implementation of
the CLI can be checked against the same files. It only runs the binary: no Swift test code, no dependencies beyond Node.

```bash
swift build --build-system swiftbuild --product kinhin
node --test scripts/golden/*.test.mjs                          # compare (check.sh and CI run this)
KINHIN_UPDATE_GOLDEN=1 node --test scripts/golden/*.test.mjs   # regenerate, then review the diff
```

`KINHIN_GOLDEN_BIN` picks another binary; like the contract suite's it must be a debug build (`/debug/` in its path).
`cli-help.txt` here is separate: `HelpRendererTests` writes it for docs-sync and skills-lint.

| File | Holds |
|---|---|
| `cases.mjs` | The scenarios: command lines run in order in one fresh sandbox |
| `expected/<scenario>.txt` | Each step's command, exit code, stdout and stderr |
| `expected/help/<command>.txt` | Every command's `--help` page |
| `exceptions.json` | Commands that cannot run safely or repeatably, and why: only help, refusals and usage errors |
| `sandbox.mjs`, `normalize.mjs`, `commands.mjs` | Isolation, normalization, and the command list |

## Coverage

The command list comes from the binary (`kinhin help`, then each page's `COMMANDS:`), plus the hidden commands read
from `CommandCatalog.swift`. The run fails when a command has no step, when a command whose help offers `--json` has no
`--json` step, or when a golden has no case.

## Nothing real is touched

On top of the contract suite's sandbox (temp `HOME` and support directory, environment token store, fake tart and
forge, `PATH` of fakes only), every process runs under `sandbox-exec`: no network but loopback and its own socket, no
Keychain or pasteboard service, writes only in its temp directory (plus Foundation's temp files in the per-user temp folder), no reading of the user's files, Homebrew,
`/usr/local` or `/Applications`, and no `launchctl`, `open`, `sudo` or `ssh`. The suite checks this first and refuses
to run without it, so it is macOS only.

## Normalized

Temp, repository and binary paths, the forge's port, the version, the host name, times, ages, random ids, and what
depends on the Mac (cores, memory, free disk, OS version, which of them limits capacity). `--json` output is
re-serialized with sorted keys, so key order, spacing and `\/` escapes are not pinned; `<NOT JSON>` marks a `--json`
run that printed something else. Scenarios configure one small VM so that capacity never depends on the host.
