# Test a GitHub Actions workflow locally

`kinhin workflow test` runs a repository's GitHub Actions workflow scripts on your Mac before you push. It is a host-only convenience tool: it does not start the fleet, a VM, the daemon, or read kinhin's config or forge credentials. The Fleet tab also has **Test Workflow…**, which opens the same runner in a sheet after you choose a workflow file in Finder.

## CLI

Run from a checkout:

```sh
kinhin workflow test
kinhin workflow test --list
kinhin workflow test .github/workflows/ci.yml --job unit-tests
kinhin workflow test --json
```

With no file argument, kinhin uses the only `.yml` or `.yaml` file in `.github/workflows/`. If none exists, or more than one exists, it reports the problem and asks you to provide a file. `--list` shows each job's key, name, step count, and whether it has a matrix. `--job NAME` runs just that job, without its `needs:` jobs. `--json` suppresses progress output and emits the final report as JSON.

Exit codes follow the CLI convention: `0` all jobs succeeded, `1` a job failed or the result is only partial, `2` invalid command-line usage, `3` missing/invalid workflow YAML, and `130` cancellation with Ctrl-C.

### Partial results

Everything the runner cannot execute is skipped with a note: matrix jobs, `uses:` actions other than `actions/checkout`, and `if:` conditions outside the supported set. A run that skipped anything of that kind did not prove what a real runner would, so it is reported as `partial` (in the summary line and as `outcome` in `--json`, with the skipped items under `unsupportedSkips`) and exits `1`, even though every step that did run passed. `--lenient` accepts a partial result and exits `0`; a failed job still exits `1`. Deliberate skips (`if: false`, steps after an earlier failure) do not make a run partial.

Every run also prints a one-line note that steps run directly on this Mac, not isolated.

## Example

Save this as `.github/workflows/local-smoke.yml` in a checkout, then run `kinhin workflow test .github/workflows/local-smoke.yml`:

```yaml
name: Local smoke test

env:
  GREETING: Hello

jobs:
  smoke:
    name: Local smoke test
    steps:
      - name: Check the local runner environment
        run: |
          test -d "$GITHUB_WORKSPACE"
          echo "$GREETING, from $RUNNER_OS ($RUNNER_ARCH)"
```

The same complete workflow is checked in as [`Tests/Fixtures/workflow-local-smoke.yml`](../Tests/Fixtures/workflow-local-smoke.yml); the runner test executes that fixture and checks the output below.

On an Apple Silicon Mac, the step prints `Hello, from macOS (arm64)` and the run ends with a succeeded summary. This example uses only local environment variables; it needs no checkout action, secrets, or network access. To inspect the job before running it, use `kinhin workflow test .github/workflows/local-smoke.yml --list`.

## What runs

Jobs run sequentially in dependency order. Each `run:` step is sent to a local `bash --noprofile --norc -e -o pipefail -s` (the flags GitHub uses; or a supported `sh`/`zsh`) process, rooted at the repository directory. Workflow, job, and step `env:` values and `defaults.run.working-directory`/`shell` are applied. `GITHUB_ENV` and `GITHUB_PATH` are temporary files; simple `KEY=VALUE` environment updates and added path lines affect later steps. Each step's output is captured and included in the final report, bounded to its most recent 200,000 characters.

The runner provides a small local environment: `CI`, `GITHUB_ACTIONS`, `GITHUB_WORKSPACE`, `RUNNER_OS=macOS`, and `RUNNER_ARCH=arm64`. It expands <code v-pre>${{ github.workspace }}</code>, <code v-pre>${{ runner.os }}</code>, <code v-pre>${{ runner.arch }}</code>, <code v-pre>${{ env.NAME }}</code>, and <code v-pre>${{ secrets.NAME }}</code>. Secrets are not available locally and expand to empty strings with a warning. The supported simple conditions are `true`, `false`, `success()`, `failure()`, `always()`, and `cancelled()`; unknown expressions or conditions are noted and skipped rather than evaluated (and make the run partial).

## Deliberate v1 limits

- Matrix jobs are skipped; matrix values are not expanded. Job-level `if:`, `container:` and `services:` are not read.
- `actions/checkout` is a no-op because the working tree is already present. Other `uses:` actions are skipped; third-party actions are not downloaded or executed.
- `GITHUB_ENV` accepts plain `NAME=value` lines; the multiline delimiter form is not supported.
- This runs scripts directly on your Mac, without a VM or container. Only test repositories and scripts you trust. Do not expect the result to exactly match GitHub's hosted runner image or security boundary.
- This is a small subset of Actions syntax, not a general-purpose Actions interpreter. Recheck important behavior in your actual CI environment.

Per-step and per-job `timeout-minutes` are honored, with a 30-minute default per step. Cancelling the CLI with Ctrl-C or pressing **Cancel** in the app terminates the active child process.

## kinhin in Rust

The [early version in Rust](plans/rust-flutter/README.md) has the same command, options and exit codes, and reads the same files. It does not run the steps on your machine itself:

- **Each job runs in a Docker container of its own**, as closed as that of a `strict` runner, with a copy of the project's folder at `/kinhin-workspace`. The copy has all files of the folder, also `.git` and those
  that git ignores, such as `.env`, and the steps can reach the internet. Nothing of your machine is mounted. What a step writes does not come back, and the next job starts from a new copy.
- **The system is Linux:** `RUNNER_OS` is `Linux`, and `RUNNER_ARCH` is `X64` or `ARM64`. The tools are those of the image: `docker.image` of the config, or `kinhin-ci-linux` from `kinhin image prepare --docker`.
- **It reads the config**, if there is one, for the image, the size of a container and `isolation`. When the fleet or an account is `strict`, or nothing is said, the containers need a kernel that no other container
  shares. Docker on macOS and Windows cannot give one, so nothing runs there until all of them have `isolation: shared`.
- **More is skipped as unsupported:** jobs with `container:` or `services:`, those that call another workflow, and those with `runs-on` for macOS or Windows. The `if:` of a job is not read, which a note says.
- **A folder is refused** when it is your home folder, holds it, or has more than 1,000,000 files or 16 GB. The file has at most 1 MiB and 500 jobs.
- **The output is shown as it comes**, and expressions in `env:` are expanded too. A step may take at most 360 minutes.
- **Exit code `4`:** there is no container for a job, for example because Docker or the image is missing, or the config does not load.
