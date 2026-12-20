# Bitbucket Cloud

How kinhin talks to Bitbucket Pipelines runners, and how that compares with Atlassian's published API spec.

[← Back to README](../../README.md) · [Forge reference index](README.md) · [Setup guide](../forges.md)

> **Supported with `isolation: shared`.** The default, `strict`, starts no Bitbucket runner ([why](../isolation.md#forges-strict-refuses)). It has run on Docker and apple/container; see [what has been tested](#what-has-been-tested).

## Overview

| | |
|---|---|
| Forge id | `bitbucket` |
| Hosting | Bitbucket Cloud only. The base is fixed at `https://api.bitbucket.org`; `instance` is unused. Bitbucket Data Center is not supported (not researched). |
| Scope | A workspace, or `workspace/repo`. |
| Source | `Sources/KinhinKit/Forges/Bitbucket/BitbucketClient.swift`, `BitbucketForge.swift`, `BitbucketModels.swift`, `BitbucketPipelinesFile.swift`; runner start-up in `Sources/KinhinKit/Images/RunnerBootstrap/RunnerBootstrap+Bitbucket.swift` |
| Status | Supported with `isolation: shared`; live-tested on Docker and apple/container. |

## Auth

`Authorization: Bearer <token>` with a workspace or repository access token (`BitbucketClient.swift:248`). App passwords lack the runner scopes (`TokenRequirements.bitbucket`).

The published spec marks runner reads with the OAuth scope `runner`, runner writes (create, update, delete) with `runner:write`, and pipeline steps with `pipeline`. These match the scopes the token guidance asks for.

## API version and base URL

| | We send | Documented (verified 2026-10-01) |
|---|---|---|
| Base | `https://api.bitbucket.org/2.0/...` | REST API 2.0 |
| Version header | None | None; the version is in the path. |

## Endpoints used

| Method | Path | Purpose | Code |
|---|---|---|---|
| GET | `/2.0/workspaces/{w}` | Validate workspace, get its UUID | `BitbucketClient.swift:58,149` |
| GET | `/2.0/repositories/{w}/{slug}` | Validate repository, get its UUID | `BitbucketClient.swift:61` |
| GET | `/2.0/workspaces/{w}/pipelines-config/runners` or `/2.0/repositories/{w}/{slug}/pipelines-config/runners` | List runners | `scope.runnerPath` |
| POST | same path | Create a runner (`{name, labels}`); returns OAuth `client_id` and `secret` | `BitbucketClient.swift:83` |
| DELETE | same path + `/{uuid}` | Remove a runner (a 404 is treated as already gone) | `BitbucketClient.swift:95` |
| GET | `/2.0/repositories/{repo}/pipelines/?sort=-created_on` | Recent pipelines (one page per repository) | `BitbucketClient.swift:112,114` |
| GET | `/2.0/repositories/{repo}/pipelines/{uuid}/steps` | Steps of a pipeline | `BitbucketClient.swift:122` |
| GET | `/2.0/repositories/{repo}/src/{commit}/bitbucket-pipelines.yml` | The pipeline file at the pipeline's commit, to learn each step's `runs-on` (a 404 means no file) | `BitbucketClient.sourceFile` |
| GET | `/2.0/repositories/{w}?sort=-updated_on` | Active repositories for a workspace scope | `BitbucketClient.swift` |
| GET | `/2.0/repositories/{w}?role=contributor` | Repository picker | `BitbucketClient.swift` |

All six runner operations (list, create, get, update, delete, at workspace and repository level) are in the published spec with the paths above.

## Pipeline view

The active pipeline (`PENDING` or `IN_PROGRESS`, from `/pipelines/?sort=-created_on`) and its `/steps` are shown, each
Bitbucket step as one job with its state and result. Which runner took a step is not public, so every running step is
marked as this VM's, and the API has no list of commands within a step (job-level).

Output is `GET /2.0/repositories/{repo}/pipelines/{uuid}/steps/{step}/log`.

## Registration flow

- Registration mode `perRunner`, exit semantics `idleGrace` (`BitbucketForge.swift:47-48`): the Bitbucket runner has no single-job mode, so its instance is replaced once it has been idle for 30 s after a job.
- Bitbucket never says which runner ran a step, so before replacing an idle instance kinhin reads the runner's own log in the guest (`BitbucketForge+GuestJobs.swift`). A runner that never had a step stays online while `min_runners` or `min_idle` needs it; the log also gives the step's times and result for telemetry. A log that cannot be read counts as a finished job.
- Each runner is created with labels `["self.hosted", "linux.shell" | "macos"] + account labels + pool labels`, de-duplicated case-insensitively; every other platform label is dropped, the default `linux` included, because Bitbucket refuses a runner with two ("Only one platform label must be provided", seen 2026-12-19) (`BitbucketForge.runnerLabels`). A step therefore asks for `linux.shell`, not `linux`.
- Every other label is spelled with lowercase letters, digits and dots only, which Bitbucket requires: `kinhin-docker` becomes `kinhin.docker` and `xcode=16` becomes `xcode.16` (`BitbucketForge.labelName`). Use that spelling in `runs-on`; kinhin turns it back into the pool's own label to route the step (`routingLabels`).
- The platform label is `linux.shell` when the pool's or account's labels carry `kinhin-container`, `kinhin-docker`, `linux` or `linux.shell`, otherwise `macos`. The guest OS is not known when the runners are created, so a **Tart Linux VM needs a `linux` label on its pool or image**: the registration script compares the guest with the label the runners were created with and, on a mismatch, fails with a message naming that label instead of idling under labels no step matches.
- If a create call returns no OAuth secret, or a later runner of the same call fails, the half-created runner records are deleted again; records left under the same name by an earlier crashed run are deleted first.
- The credential bundle `workspaceUUID|repoUUID|runnerUUID|clientId|secret` is stored as the runner token (`BitbucketForge.swift:172`). The agent starts with `--accountUuid --runnerUuid ...` (`RunnerBootstrap+Bitbucket.swift`), plus `--repositoryUuid` when the bundle carries one. The registration script waits 5 s and fails, with each dead runner's log tail, when a runner process has already exited.

- `isolation: strict` starts no Bitbucket runner: the OAuth secret is in the runner's arguments, the runner takes further
  steps, and the runner API has no ephemeral or one-step option ([Isolation](../isolation.md#forges-strict-refuses)); set `isolation: shared` on the account to run it anyway.
  Holding a step until its runner is disabled, as considered for Azure DevOps, does not work here today. The only known way
  to disable a runner is the undocumented call Atlassian's autoscaler makes, which
  [BCLOUD-24144](https://jira.atlassian.com/browse/BCLOUD-24144) reports broken. The runner's own credential writes the
  same `state`, so a job might undo it. Deleting the runner instead does not work either (tried on 2026-12-19). Deleted while
  the step was being set up, the step ended with an error. Deleted while the script ran, Bitbucket refused the runner's
  credential from then on (401), got none of the step's output and still showed the step as running 8 minutes later.

  A way that looks workable for macOS jobs is to keep the runner outside the guest. Atlassian's runner 6.0.8 has a
  `macos-tart` mode, which Atlassian does not document: the runner stays on the Mac and runs each step in a Tart VM. In one
  test (2026-12-19, [`BitbucketTartRunnerTests`](../e2e-testing.md)), two steps of one runner each got a fresh VM, and the
  runner's secret was in no file shared with them. kinhin does not use this mode yet. Still open: caches shared between
  jobs, what a job can do through the folders it shares with the Mac, network rules as strict as kinhin's own, and Linux.

## Keep a runner online

Bitbucket fails a step at once when no online runner has all its labels; it only waits when a matching runner is online
but busy ([Atlassian's guide](https://support.atlassian.com/bitbucket-cloud/docs/configure-your-runner-in-bitbucket-pipelines-yml/)).
So kinhin cannot start from zero here: set `min_runners: 1` or more.

A runner that has worked stays online until its replacement is, then goes (`FleetEngine.awaitsReplacement`). That needs
room for one more instance for a moment: `max_runners` at least one above `min_runners`, and free capacity. Without room
the old one goes first and the gap returns (about 7 s with Docker on 2026-12-19, longer for a VM); Apple allows two macOS
VMs per Mac, so two busy ones leave none. If no replacement comes online within `vm_boot_timeout` plus two minutes, the
old runner goes anyway. Until it goes it can take another step, which `isolation: shared` allows.

Prefer `min_runners` over `min_idle`: a running step marks every runner busy, so a `min_idle` floor would keep starting
more.

## Demand and label matching

- The public API has no queued-steps endpoint, so demand is derived from steps of `PENDING` or `IN_PROGRESS` pipelines.
- The step payload carries no `runs_on`, so kinhin reads `bitbucket-pipelines.yml` at the pipeline's commit (cached per commit) and takes each step's `runs-on` from it. Only steps whose `runs-on` includes `self.hosted` (and not `windows`) count; cloud steps do not. When the file cannot be read, the step is counted as self-hosted, which errs towards one idle runner.
- A `PENDING` step counts as queued only when no earlier step of its pipeline has started and its stage is not `PAUSED` or `HALTED` (a future step behind a running one needs no runner yet).
- A workspace scope polls at most 20 recently active repositories; that list is cached for 30 s.
- A running self-hosted step marks every runner busy, because steps do not name their runner. A failed read counts as busy.
- A token that cannot list runners (403 or 404) is remembered; the engine then watches running steps instead.

## Pagination, rate limits, retries

`pagelen=100` and the `next` URL in the response body, up to 20 pages (`BitbucketClient.swift:18,173,177`); some calls take one page only. Next links are checked against a trusted host. `withTransientRetry` on network errors, 429 and 5xx.

## Self-hosted notes and minimum versions

Bitbucket Cloud has no instance version. Bitbucket Data Center is a different API and is out of scope; it was not researched.

## Version sensitivity

None. There is a single 2.0 API.

## What has been tested

On 2026-12-19, against Bitbucket Cloud with one repository and a repository access token, on Docker and on
apple/container, under
`isolation: shared` ([end-to-end suite](../e2e-testing.md)):

- A step ran in a fresh container, and the container and its runner were gone afterwards.
- A failing step was reported failed, and the next one still ran.
- With `min_runners: 1` and `max_runners: 2`, some runner was online the whole time while one was replaced.
- Pickup, completion and phase times reached [telemetry](../telemetry.md), read from the runner's own log, because the API
  does not say which runner ran a step.

Not run: Tart (macOS and Linux VMs) and the host runtime, and a workspace-wide account or token.

## Still to verify against a live service

- That an unnamed step is matched to its entry in the YAML (named steps are compared with `name:`, unnamed ones by a heuristic).
- That `state.stage.name` carries `PAUSED` and `HALTED` as assumed.
- That the runner works on Tart (macOS and Linux VMs) and the host runtime.
- That a 5 s start-up liveness window catches a bad credential without failing slow starts.
- That a workspace access token can list runners (otherwise the 403 fallback path applies).

## Verified

2026-10-01, against Atlassian's OpenAPI document (<https://dac-static.atlassian.com/cloud/bitbucket/swagger.v3.json>, runners, pipeline steps and their OAuth scopes). The runner HTML reference page could not be read, so field-level request and response bodies (`name`, `labels`, the returned OAuth credentials) were not re-checked.
