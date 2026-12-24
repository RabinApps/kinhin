# Azure DevOps

How kinhin talks to Azure Pipelines agent pools, and how that compares with Microsoft's current REST API docs.

[← Back to README](../../README.md) · [Forge reference index](README.md) · [Setup guide](../forges.md)

> **Supported on Azure DevOps Services.** Under `isolation: strict` (the default) it has run on apple/container and on Tart macOS and Linux VMs ([how it works, and what it does not stop](#how-strict-serves-azure-devops)). To scale from zero, the pool needs an offline placeholder agent: set it up first, see [Empty pools](#empty-pools). Azure DevOps Server, several Macs on one pool and real application builds are untested ([what has been tested](#what-has-been-tested)).

## Overview

| | |
|---|---|
| Forge id | `azuredevops` |
| Hosting | Azure DevOps Services (`https://dev.azure.com/{org}`) or Azure DevOps Server (self-hosted). `instance` is required and is the organization (or collection) URL. |
| Scope | An agent pool name. |
| Source | `Sources/KinhinKit/Forges/AzureDevOps/AzureDevOpsClient.swift`, `AzureDevOpsForge.swift`, `AzureDevOpsModels.swift`; agent start-up in `Sources/KinhinKit/Images/RunnerBootstrap/RunnerBootstrap+AzureDevOps.swift` |
| Status | **Supported** on Azure DevOps Services; see [what has been tested](#what-has-been-tested). |

## What has been tested

On 2026-12-18 a real kinhin daemon served a pool on Azure DevOps Services (`AzureAgentCredentialTests`,
[end-to-end testing](../e2e-testing.md)), with Apple container and `min_runners: 0`; under `isolation: shared` unless it says otherwise:

- With an offline placeholder agent in the pool, kinhin scaled from zero and its runner took a pipeline job in under 30
  seconds. The job ran for over 4 minutes and succeeded, and the instance was deleted when the engine stopped.
- The job carried on when its agent was disabled while it ran.
- Under `isolation: strict`, two jobs ran one after the other, each on its own instance, and the first, a hostile one,
  could not take the second ([how `strict` works here](#how-strict-serves-azure-devops)).
- Without a placeholder agent, Azure failed the job at once and kinhin started nothing ([Empty pools](#empty-pools)).

On 2026-12-20, under `isolation: strict`, on a Tart macOS VM (macOS 26.6) and a Tart Linux VM (`ghcr.io/cirruslabs/ubuntu`),
with `min_runners: 0` and an offline placeholder agent the test adds for each job (`LifecycleTests`,
`TelemetryLifecycleTests`):

- A passing and a failing job each ran in a fresh VM, held until Azure confirmed the agent was disabled, and the VM and
  its agent were gone afterwards. The failing job did not stop the next one.
- Telemetry reported each job's result as Azure gave it (success or failure), with its run time. Before this run it
  reported every Azure job's result as unknown: the pool's request list shows no finished requests, so kinhin now reads
  the result from the agent's last completed request just before deleting the agent.

On 2026-12-21 the whole of `AzureAgentCredentialTests` ran again, on Azure DevOps Services:

- Under `isolation: strict`, on Apple container, a Tart Linux VM (`ghcr.io/cirruslabs/ubuntu`) and a Tart macOS VM, a
  hostile job started a second listener with its agent's credential while the next job was queued. The listener got no
  job, and the next job ran on a fresh instance.
- On Docker under `isolation: shared`, kinhin scaled from zero for a job, which carried on when its agent was disabled
  while it ran.
- Every check of what an agent's own credential can do gave the same result as on 2026-12-18
  ([the table below](#how-strict-serves-azure-devops)).

In beta 2 (2026-10), one user ran smoke jobs with two concurrent VMs; scale from zero and automatic cleanup worked.

**Not tested:**

- Azure DevOps Server (self-hosted).
- Several Macs on one pool.
- Real application builds.
- Tart VMs under `isolation: shared` since beta 2, and Docker on a Linux host.
- A job longer than a few minutes under `strict`.
- The rest of the project's end-to-end lane for Azure DevOps. The open questions are
  [listed below](#still-to-verify-against-a-live-service).

## Auth

HTTP Basic with an empty username and the PAT as the password: `Authorization: Basic base64(":" + PAT)` (`ForgeTransport.swift:153`). A rejected PAT can come back as a `203`, an HTML sign-in page, or a redirect to the sign-in host (which the session refuses to follow, so the 3xx itself arrives); the client treats all three as unauthorized (`AzureDevOpsClient.rejectSignInPage`). `TokenRequirements.azureDevOps` lists the permission (Agent Pools read and manage).

Microsoft's OAuth scopes line up: `vso.agentpools` for reading pools, agents and job state, `vso.agentpools_manage` for deleting agents.

## API version and base URL

| | We send | Documented (verified 2026-10-01) |
|---|---|---|
| Version | `api-version=7.0` on every URL (`AzureDevOpsClient.swift:15,175`) | The version **must** be sent on every request. |
| Current | n/a | 7.1 is the stable reference version in the docs; 7.2 reference pages also exist. |

Which products accept which version (Microsoft's REST API versioning page):

| Product | Highest REST version |
|---|---|
| Azure DevOps Services | 7.0+ (docs also cover 7.1 and 7.2) |
| Azure DevOps Server 2022 | 7.0 |
| Azure DevOps Server 2020 | **6.0** |
| Azure DevOps Server 2019 | 5.0 |

Per-operation reference pages for Azure DevOps Server exist for 6.0, 7.0 and 7.1 (`azure-devops-server-rest-7.1`), so a newer Server release than 2022 ships API 7.1. Which Server release that is was not stated on the pages fetched.

## Endpoints used

| Method | Path | Purpose | Code |
|---|---|---|---|
| GET | `/_apis/distributedtask/pools?poolName=X&actionFilter=manage` | Resolve the pool and check manage rights; falls back to no `actionFilter` to tell "not found" from "cannot manage" | `AzureDevOpsClient.swift:33,40` |
| GET | `/_apis/distributedtask/pools?actionFilter=manage` | Pool picker | `AzureDevOpsClient.swift:51` |
| GET | `/_apis/distributedtask/pools/{id}/agents?includeAssignedRequest=true` | List agents | `AzureDevOpsClient.swift:62` |
| DELETE | `/_apis/distributedtask/pools/{id}/agents/{aid}` | Remove an agent (a 404 is treated as already gone) | `AzureDevOpsClient.swift:73` |
| GET | `/_apis/distributedtask/pools/{id}/jobrequests?completedRequestCount=0` | Demand and running jobs | `AzureDevOpsClient.swift:85` |
| GET | `/_apis/distributedtask/pools/{id}/jobrequests?completedRequestCount=100..200` | Finished-job history for `kinhin eta rebuild` (bounded recent window; undocumented) | `AzureDevOpsClient.recentCompletedJobRequests(pool:limit:)` |

## Pipeline view

The running job request names its build (`owner.id`), project (`scopeId`) and timeline job (`jobId`). The view reads
`GET /{project}/_apis/build/builds/{id}/timeline` (Job records are the jobs, their Task children the steps) and
`/builds/{id}` for the title, branch and link. This request-to-build link is undocumented (like the job requests
endpoint itself); a request without it shows no detail.

Output is `GET /{project}/_apis/build/builds/{id}/logs/{logId}`, with the log id taken from the timeline record of the task (or job).

Finished-job history for `kinhin eta rebuild` reads the same job-requests endpoint with `completedRequestCount` between 100 and 200, keeps finished requests that match the fleet's labels and have a result and assign/finish times, and filters by finish time. The endpoint has no finish-time filter, so history is limited to that recent window; build timelines are not read, so these records carry no steps.

## Registration flow

- Registration mode `sharedLongLived`, exit semantics `deregisters` (`AzureDevOpsForge.swift:36-37`).
- The registration credential **is the PAT itself**: `mintRegistrationToken` returns `credentials.token`. The agent is configured **in the foreground** with `config.sh --unattended --url --auth pat --pool --agent`, the token passed through `VSTS_AGENT_INPUT_TOKEN` for that command only, so a failed registration fails the script with the tail of `agent.log`. Registration is sequential, one runner after another. The registered agent then runs in the background (`bin/Agent.Listener run --once` directly under `strict`; otherwise `run.sh --once` when the instance is ephemeral, plain `run.sh` when `vm.ephemeral` is false). The agent does **not** remove itself: an in-guest `config.sh remove` would need the PAT for the whole job, where job code could read it. The script unsets the PAT as soon as `config.sh` returns, and the host deletes the agent's record once it goes offline (below). The PAT still reaches every runner VM for registration, which `TokenRequirements` already warns about.

## Demand and label matching

- `demands(_:include:)` requires a request's demands to include every label. A bare `name` matches any demand with that name; `name=value` matches `name -equals value`, case-insensitive.
- Labels are exported to the agent as capabilities (`name=true` or `name=value`). The pool's labels join the account's (the account wins on a name clash), and every name is made a valid environment variable name, so `kinhin-docker` becomes `kinhin_docker=true`. A job on a docker pool must therefore demand both `kinhin` and `kinhin_docker`. A `kinhin_docker` demand is translated back to the `kinhin-docker` marker for routing.
- Queued means `assignTime == nil` with no result **and no reserved agent**: a request already reserved for an agent is not demand for another. A request demanding `Agent.OS -equals` something other than Darwin or Linux (Windows) is not demand either, since no guest could take it.
- Running means `assignTime != nil` with no result and a reserved agent.
- An agent seen online that then goes offline is reported gone and its record deleted by the host. This is how a finished agent leaves the pool, and the "finished" signal the instance's exit watch waits for. An idle offline agent (its one job done) is reaped after 15 s; one still holding a job (a heartbeat blip) gets 60 s.
- Azure can reserve a job for an agent before its agent list shows the agent as busy. For that moment the job is no
  demand and the agent looks idle, so kinhin scales an agent down by deleting its record first: Azure refuses while a job is on
  its way, and the instance is then kept.
- Under `isolation: strict`, the agent is disabled before its job runs, and deleted once it has no job
  ([how it works](#how-strict-serves-azure-devops)).
- Keep the placeholder agent enabled: with no enabled agent carrying the labels, Azure rejects jobs instead of queueing
  them.

## Pagination, rate limits, retries

No pagination: every list is a single `{value: [...]}` read. `withTransientRetry` on network errors, 429 and 5xx. No rate-limit header handling.

## Self-hosted notes and minimum versions

- For Azure DevOps Server, `instance` is the organization or collection URL the user supplies; the exact URL shape for Server was not verified here.
- `api-version=7.0` works on Services and Server 2022 only. Server 2020 and earlier reject it.

## Version sensitivity

| Item | Detail |
|---|---|
| `api-version` | 7.0 fits Services and Server 2022. Server 2020 tops out at 6.0; Server 2019 at 5.0. Newer Server releases offer 7.1. |
| Endpoints used | The pool and agent operations exist in the 5.1, 6.0, 6.1, 7.0 and 7.1 references, so lowering `api-version` for older Server is plausible. Not tested. |
| Preview versions | After a release, its `-preview` form is deprecated and can be removed after 12 weeks. kinhin uses only stable versions. |

## Empty pools

Azure queues a job only when some agent in the pool could run it. With no agent registered it fails the run at once, with `No agent found in pool … which satisfies the specified demands: kinhin, Agent.Version -gtVersion 2.144.0`. kinhin therefore never sees queued demand to scale from, and starts nothing: **scale from zero needs a placeholder agent in the pool.** (KEDA's Azure Pipelines scaler documents the same behaviour and uses a placeholder agent for it.) Both cases, with and without a placeholder, were confirmed on 2026-12-18 ([what has been tested](#what-has-been-tested)). From the beta 2 user's report:

- `min_runners: 1` does not avoid it: the pool is briefly empty while an ephemeral agent is replaced, and jobs queued then failed.
- A permanently **offline** placeholder agent record in the pool fixes it. The record must be enabled and carry what the job demands: the account's labels as capabilities (`kinhin` becomes `kinhin=true`; names are letters, digits and `_`) and an `Agent.Version` strictly higher than the YAML demand (`Agent.Version -gtVersion 2.144.0` is added by the pipeline, not by you, so advertise something above `2.144.0`). The user's record was named `azure-queue-anchor-do-not-run`; it never ran an agent process.
- With the placeholder present, jobs queued without a `reservedAgent`, so kinhin counted them as demand and scaled from zero. kinhin does not reap it: an agent is only reaped after it was seen online (`AgentPresence`), and the placeholder never is.

How the record was created is not recorded in the report. One approach, not verified by the project: register a real agent in the pool with `config.sh` under a name that is not a kinhin instance name, never start it, then add any missing user capabilities in **Project settings → Agent pools → the agent → Capabilities**. Keep these rules:

- Use it only in the pool kinhin serves, and never point kinhin at a pool with other self-hosted agents.
- Do not name it like a kinhin instance (`<prefix><digits>-<hex>`), which the orphan sweep removes.
- Re-test it after a kinhin or agent upgrade and after changing labels: a changed label needs a matching capability on the record.
- This is a workaround that worked in live runs, not something Azure guarantees. kinhin warns at start-up when no listed agent advertises the account's labels as capabilities (with the same value, for a `name=value` label), and never writes the record itself.

## Other setup notes from the live run

- A classic pipeline definition created through the REST API was rejected until the job authorization scope `project` was set on **both** the definition and its phase.
- The PAT needs Agent Pools (read and manage). Its scope is organization-wide; it is not restricted to one pool, so pool permissions also matter. Keep it in the Keychain via `kinhin auth set --account NAME`, never in `config.yaml`.
- Parallelism is bounded by the organization's self-hosted parallel-job purchase and by Apple's limit of two macOS guests per Mac, not only by hardware. Several Macs each run their own scaler and see the same queue, so they can overprovision; multi-Mac operation is untested.
- The jobs' guest needs its own toolchains: the host's Xcode, Node and Android SDK are not inherited by a VM.

## How `strict` serves Azure DevOps

`--once` is a promise of the agent, not the server, so a job that reads its agent's credential can start a second
listener with it. Under `strict`, kinhin therefore lets no job code run until Azure has closed the agent:

1. The agent receives its job. A wrapper around `Agent.Worker` in the guest holds it there before any of its code runs.
2. kinhin sees the agent busy, disables it, and reads it again to confirm that it is disabled.
3. kinhin releases the job, which runs as usual on the disabled agent. When it ends, kinhin deletes the agent and the instance.

A job that is not released within 270 seconds fails without running. When the agent holds no job at step 3, or has
already finished one, kinhin deletes the instance. Each instance runs one agent, so `runners_per_vm` must be 1, and the
agent does not update itself.

This was checked against Azure DevOps Services on 2026-12-18, and again on 2026-12-21, with `AzureAgentCredentialTests`
([end-to-end testing](../e2e-testing.md)). On 2026-12-21 Azure answered one control request with a server error (500);
that test passed when run again. What an agent's own credential can do:

| With an agent's own credential | Result |
|---|---|
| Enable itself again, add an agent, disable or delete another | Refused (401) |
| Get a job while disabled | No job in 90 seconds; the same job arrived once it was enabled |
| Take over an agent that is listening | Refused (409); that agent still got its job |
| Listen as an agent that is **not** listening, such as the [placeholder](#empty-pools) | **Accepted (200)**, and it is handed that agent's jobs |
| Read a job taken that way | It cannot: the job is encrypted with a key only the real agent can unlock |
| Sign in after its agent is deleted | Refused (404) |
| Use an access token issued before that | **Still accepted** after 5 minutes; Azure gives the token 24 hours |

On a `strict` Apple container, Tart Linux VM and Tart macOS VM, a hostile job started a second listener with its agent's
credential while another job was queued. The listener got no job, and the queued job ran on a new instance.

**What `strict` does not stop:** a hostile job cannot read or run another job, but it can take jobs away from the pool by
listening as an agent that is offline, and those jobs then do not run. Its access token may work for up to 24 hours. Give
code you do not trust an agent pool of its own.

This relies on behaviour Microsoft does not document: that a disabled agent keeps its running job, and how sessions and
job keys work. Re-run `AzureAgentCredentialTests` after Azure or agent changes.

## Still to verify against a live service

- That an exported `kinhin_docker=true` environment variable is picked up as a capability by the agent, and that the demand arrives as `kinhin_docker`.
- That the 60 s busy grace never reaps an agent mid-job, and how often an idle agent blips offline before its first job (each such blip costs a respawn under the 15 s idle grace).
- That a request carries `reservedAgent` before `assignTime`, as the queued rule assumes.
- That a redirect really is how an expired PAT presents on Azure DevOps Services and Server.
- That sequential registration of several runners in one VM is fast enough.
- Azure DevOps Server, real application builds, and scaling across several Macs.

## Verified

2026-10-01, against:
- <https://learn.microsoft.com/en-us/azure/devops/integrate/concepts/rest-api-versioning>
- <https://learn.microsoft.com/en-us/rest/api/azure/devops/distributedtask/pools/get-agent-pools?view=azure-devops-rest-7.1>
- <https://learn.microsoft.com/en-us/rest/api/azure/devops/distributedtask/agents?view=azure-devops-rest-7.1>
- <https://learn.microsoft.com/en-us/rest/api/azure/devops/distributedtask/agents/delete?view=azure-devops-rest-7.1>
- <https://learn.microsoft.com/en-us/rest/api/azure/devops/distributedtask/requests/list?view=azure-devops-rest-7.1>
