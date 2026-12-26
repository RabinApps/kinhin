# Buildkite

How kinhin talks to Buildkite, and how that compares with Buildkite's current REST API docs.

[← Back to README](../../README.md) · [Forge reference index](README.md) · [Setup guide](../forges.md)

> **Supported.** Tested live on apple/container and Tart macOS and Linux VMs under `isolation: strict` (the default). Docker and `isolation: shared` have not been run live, nor has a hostile job that tries to take another job with its agent's token ([what has been tested](#what-has-been-tested)).

## Overview

| | |
|---|---|
| Forge id | `buildkite` |
| Hosting | Buildkite SaaS only. The base is fixed at `https://api.buildkite.com`; `instance` is unused. |
| Scope | `org/cluster` (organization slug and cluster name or UUID). |
| Source | `Sources/KinhinKit/Forges/Buildkit/BuildkiteClient.swift`, `BuildkiteForge.swift`, `BuildkiteModels.swift`; agent start-up in `Sources/KinhinKit/Images/RunnerBootstrap/RunnerBootstrap+Buildkite.swift` |
| Status | **Supported**; see [what has been tested](#what-has-been-tested). |

## Auth

`Authorization: Bearer <token>` (`ForgeTransport.swift:148`). The token is a REST API access token. `BuildkiteModels.swift:41` requires these scopes and `BuildkiteClient.swift:42` checks them against `GET /v2/access-token`:

`read_agents`, `write_agents`, `read_builds`, `read_clusters`, `write_clusters`

Buildkite's docs agree for each call kinhin makes: list agents `read_agents`, stop agent `write_agents`, clusters read `read_clusters`, cluster writes `write_clusters`, builds `read_builds`. Stopping an agent can also be done by a user token with the "Stop Agents" permission.

## API version and base URL

| | We send | Documented (verified 2026-10-01) |
|---|---|---|
| Base | `https://api.buildkite.com` + `/v2/...` | REST API v2 |
| Version header | None | None; the version is in the path. |

## Endpoints used

| Method | Path | Purpose | Code |
|---|---|---|---|
| GET | `/v2/access-token` | Verify the token's scopes | `BuildkiteClient.swift:32` |
| GET | `/v2/organizations` | Organization picker | `BuildkiteClient.swift:79` |
| GET | `/v2/organizations/{org}/clusters` | Resolve the cluster (UUID or case-insensitive name) | `BuildkiteClient.swift:50` |
| GET | `/v2/organizations/{org}/clusters/{id}/queues` | Check the agent queue exists (when the forge is built) | `BuildkiteClient.swift:72` |
| GET | `/v2/organizations/{org}/clusters/{id}/tokens` | List agent tokens | `BuildkiteClient.swift:96` |
| POST | `/v2/organizations/{org}/clusters/{id}/tokens` | Create the agent token (`{description}`) | `BuildkiteClient.swift:103` |
| DELETE | `/v2/organizations/{org}/clusters/{id}/tokens/{tid}` | Revoke a previous kinhin token | `BuildkiteClient.swift:112` |
| GET | `/v2/organizations/{org}/agents` | List connected agents | `BuildkiteClient.swift:119` |
| PUT | `/v2/organizations/{org}/agents/{id}/stop` | Stop an agent (`{force: true}`) | `BuildkiteClient.swift:127` |
| GET | `/v2/organizations/{org}/builds?state[]=scheduled&state[]=running&state[]=failing` | Demand and running jobs | `BuildkiteClient.swift:139` |
| GET | `/v2/organizations/{org}/builds?state=passed&finished_from={ISO8601}` | Finished-job history for `kinhin eta rebuild` (successful script jobs in this cluster) | `BuildkiteClient.finishedBuilds(since:)` |

## Pipeline view

`GET /organizations/{org}/builds?state[]=scheduled,running,failing` returns each build with its `jobs[]`. The build
whose running script job has this agent's name is shown, with every script job (waiter, block and trigger steps left
out) and the build's `web_url`. Buildkite exposes jobs, not steps within a job, so the view is job-level.

Output is `GET /organizations/{org}/pipelines/{slug}/builds/{n}/jobs/{id}/log`, which needs the token's `read_build_logs` scope.

Finished-job history for `kinhin eta rebuild` reads passed builds finished since the lookback cutoff (`state=passed&finished_from=…`), keeps successful script jobs in this cluster with start and finish times, and maps each job to a finished-job record. Buildkite exposes jobs, not steps within a job, so these records carry no steps.

## Registration flow

- Registration mode `sharedLongLived`, exit semantics `deregisters` (`BuildkiteForge.swift:35-36`).
- `BuildkiteForge.make` verifies scopes, resolves the cluster, checks that the `queue=` tag names a queue of the cluster (`default` when there is none; the error lists the queues that exist), revokes tokens left by dead processes of this account on this host, and creates a fresh agent token. The token value is shown only once. Listing queues is a clusters read, so it needs the `read_clusters` scope kinhin already requires.
- The token description is `kinhin: <account> @ <host>/<pid>`, so a second engine or host never revokes another's token. Tokens in the older `kinhin: <account>` form are left alone: **revoke them once by hand** in the cluster's agent tokens.
- The agent start script waits 5 s and, when an agent has already exited non-zero (bad token, unknown queue), fails registration with the tail of that agent's `agent.log` and stops the others.
- Pool runtime markers travel as a `kinhin-runtime=<x>` tag: `kinhin-docker`, `kinhin-container` and `kinhin-host` become `kinhin-runtime=docker`, `=container` and `=host`, the only form an agent query rule can target. A job's `kinhin-runtime=docker` rule is translated back to the `kinhin-docker` marker for routing.
- The agent archive is extracted whole and the script asserts `./buildkite-agent` exists, whichever member name the tarball uses; the SHA256SUMS lookup strips `*` and `./` prefixes.
- Agents register at `https://agent.buildkite.com/v3` and run `buildkite-agent start --name --tags --disconnect-after-job` (`RunnerBootstrap+Buildkite.swift:93`).

## One job per agent under `strict`

The cluster agent token registers any number of agents, and a job can read the token of its own agent. So a `strict`
instance never gets it. kinhin acts as a [stack](https://buildkite.com/docs/apis/agent-api/stacks) and gives the agent a
[job acquisition token](https://buildkite.com/docs/agent/self-hosted/job-acquisition-tokens) (`bkjat_…`), which
registers one agent that can acquire one job. These calls go to `https://agent.buildkite.com/v3` with
`Authorization: Token <cluster agent token>`, from your Mac:

| Method | Path | Purpose |
|---|---|---|
| POST | `/stacks/register` | Register the stack `kinhin-<account>-<host>-<queue>`, type `custom` |
| GET | `/stacks/{key}/scheduled-jobs?queue_key=…` | Jobs nothing holds; the ones the agent's tags satisfy are candidates |
| PUT | `/stacks/{key}/scheduled-jobs/batch-reserve` | Reserve one job for 300 s |
| POST | `/stacks/{key}/job-acquisition-tokens` | Its token, lifetime 300 s |
| POST | `/stacks/{key}/jobs/get-states` | Whether the job has ended (a short one can run between two agent-list reads) |

The agent starts with `BUILDKITE_AGENT_TOKEN=bkjat_…` and `BUILDKITE_AGENT_ACQUIRE_JOB=<job id>`, runs that job and
exits. An instance with no job to take (a `min_runners` or `min_idle` floor, or a job cancelled while it booted) waits
booted and unregistered, counts as an idle runner and is scaled down when surplus. A `strict` instance therefore shows
no agent in Buildkite until a job arrives. Reserved jobs show as `reserved` there; one whose runner never acquires it
returns to the queue after 300 s, since the Stacks API has no way to release it. The cluster agent token kinhin creates
has every permission, which includes `operate_stacks`.

Built from Buildkite's docs and the agent's source (`v4.0.9`), and run against Buildkite on Apple container and Tart macOS
and Linux VMs ([what has been tested](#what-has-been-tested)). A hostile job that tries to take another job with its
agent's token has not been run.

## Demand and label matching

- Labels are agent tags in `key=value` form. Default: `["queue=kinhin"]`.
- `tags(_:satisfy:)` (`BuildkiteForge.swift:259`) requires every `agent_query_rule` to match a same-key tag, with `*` as a glob. A job with no `queue` rule, and an account whose labels name no `queue`, use the cluster's default queue (`default_queue_id`; `default` when the cluster names none).
- A `kinhin-runtime` rule is the pool's to satisfy (the router picks the pool), so it is ignored when matching the account's labels.
- Jobs from another cluster (`cluster_id`) are excluded. Only `script` jobs count.
- Queued and running jobs and the pipeline view share one cached builds read per interval.
- Queued means job state `scheduled`, or `reserved` when this kinhin reserved it for a `strict` runner that has not
  acquired it yet. Running means `assigned`, `accepted` or `running` with an agent name.

## Pagination, rate limits, retries

- `per_page=100` and the RFC 8288 `Link: rel="next"` header, up to 20 pages (`BuildkiteClient.swift:17,188,225`).
- A `next` link is followed only over https to the API host; anything else throws `untrustedPageLink` (`BuildkiteClient.swift:207`).
- `withTransientRetry` on network errors, 429 and 5xx. No rate-limit header handling.

## Self-hosted notes and minimum versions

Buildkite has no self-hosted API. The agents run on your machines but the control plane is Buildkite's. There is no instance version to pick.

## Version sensitivity

None for the server. The REST API is a single v2. The `buildkite-agent` binary version is separate (see `Images/RunnerVersions.swift`).

## What has been tested

2026-12-18, against Buildkite (free plan, one cluster with a self-hosted `kinhin` queue), Apple container,
`isolation: strict`, scaled from zero (`LifecycleTests`, [end-to-end testing](../e2e-testing.md)):

- A waiting job is reserved, gets its one-job token, runs in a fresh container, and the container and its agent are gone
  afterwards. A failing job is reported failed and the next job still runs.
- The job's result and run time reach telemetry, also for a job shorter than the poll interval.
- So the Stacks API accepts kinhin's stack key and `custom` type, the cluster token may reserve jobs and issue their
  tokens, and the queues endpoint lists the queue by its key with the documented scopes.

2026-12-20, the same tests on Tart, under `isolation: strict`: a macOS VM (macOS 26.6) and a Linux VM
(`ghcr.io/cirruslabs/ubuntu`) each ran a passing and a failing job, with their telemetry, and were gone afterwards.

**Not tested:**

- Docker.
- `isolation: shared`, where the agent registers with the cluster token and its `--tags`.
- A hostile job that tries to take another job with its agent's token. There is no live test for this yet.

**Not available:** the host runtime. An account covers a whole cluster, so any pipeline in it could run directly on your
Mac, and kinhin refuses the config ([why](../security.md)).

## Still to verify against a live service

- That host name and pid in a token description round-trip through the API, and that the one-time manual revoke of legacy `kinhin: <account>` tokens is enough.
- That an agent that fails to register exits non-zero within the 5 s settle window.
- That a job-token agent shows in the REST agent list under its `--name`, and that the builds list reports a reserved job
  as `reserved`.

## Verified

2026-10-01, against:
- <https://buildkite.com/docs/apis/rest-api/agents>
- <https://buildkite.com/docs/apis/rest-api/clusters>
- <https://buildkite.com/docs/apis/rest-api/builds>

The clusters page does not detail the queue and agent-token endpoints; those two rows were not checked against a dedicated page.
