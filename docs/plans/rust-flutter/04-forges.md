# 04 Forges

> **Phase:** P2 · **Status:** Started: steps 1 and 4, in part · **Blocked by:** 03 · **Blocks:** 06 · **Gate:** feeds G2
> **Primary sources:** `Sources/KinhinKit/Forges/` (11.8k), `Fleet/GitHubScaleSet/`, `Fleet/FleetForgeRetry.swift`, `docs/forges/`
> **Destination:** `kinhin-forges`

## Goal
Port every forge adapter and shared HTTP behavior so job demand, tokens and pipeline views match the Swift forges against the same servers.

**Non-goals:** new forges; adding a forge is documented separately in `docs/adding-a-forge.md`.

## Keep / replace
| Swift | Fate | Destination |
|---|---|---|
| `Forges/Forge/` (Forge, ForgeHTTP, pagination, rate limit, retry, transport) | Replace | `kinhin-forges::core` |
| `Forges/Github`, `Fleet/GitHubScaleSet` | Replace first | `kinhin-forges::github` |
| `Forges/Gitlab`, `Gitea`, `Bitbucket`, `AzureDevOps`, `Buildkit` | Replace, in this order | one module each |
| `ConditionalGetCache`, `RegistrationTokenCache`, `SharedListCache`, `TokenHealthCheck`, `AuthFix` | Replace | `kinhin-forges::cache`, `::auth` |
| `docs/forges/*.md` with `File.swift:line` citations | Kept; citations updated at cutover | [12](12-cutover-removal.md) |

## Interfaces and contracts
`Forge` trait mirrors the Swift protocol (demand, registration, job acquisition, builds). HTTP requests must be identical (paths, headers, pagination, conditional GETs) so recorded fixtures replay.

## Work breakdown
1. Port the shared HTTP layer (retry, rate limit, pagination, transport). Exit: behavior matches on retry and rate-limit fixtures. Test: transport parity tests. Done for what Gitea and GitHub's classic runners use, with the conditional GET, list and registration token caches. Long polls come with the scale sets, and the other authorization schemes with the forges that need them.
2. Record HTTP fixtures from the Swift tests into a shared fixture folder. Exit: every forge test has a replay fixture. Test: fixture replay run on Swift.
3. Port GitHub including the scale-set listener, JIT and sessions. Exit: replay fixtures pass. Test: GitHub suite. Classic runners are ported in `kinhin_forges::github`, tested against a mock server only: no real GitHub was asked. Still to do: scale sets with their JIT runners and sessions, and host mode for GitHub's runner. The Rust engine refuses a config that asks for either.
4. Port GitLab, Gitea/Forgejo. Exit: replay fixtures pass. Test: per-forge suites. Gitea and Forgejo are ported in `kinhin_forges::gitea`, tested against a mock server and tried by hand against Gitea 1.26.4. Not tried on a real server: Forgejo, deleting a runner, and a job that runs.
5. Port Bitbucket, Azure DevOps, Buildkite. Exit: replay fixtures pass. Test: per-forge suites.
6. Port caches and token health. Exit: cache hit and miss counts equal Swift on traces. Test: cache parity tests.
7. Live smoke against the e2e forge setups (`scripts/e2e-forges-setup.sh`). Exit: demand and registration work end to end. Test: e2e forge scripts with `KINHIN_ENGINE=rust`.

Steps 3 to 5 include each forge's list of finished jobs, which the [queue ETA](rust-core.md#queue-eta) rebuilds its history from.

## Suspected bugs in the Swift forges

The Rust code behaves the same until Alex decides, unless the row says otherwise.

| Where | What |
|---|---|
| `GiteaForge.queuedJobs` | An organization account with an empty queue fails each poll: the fallback asks for the organization's task list, which Gitea does not have. Gitea 1.26.4 answers 404. Running jobs use the same list |
| `GiteaClient+Tree.swift:17`, `GiteaClient.swift:498` | A ref with a slash is percent-encoded twice. Gitea 1.26.4 answers 400 for `feature/x` |
| `GiteaClient.swift:607` | An empty later page of tasks becomes placeholder tasks, so exactly 50, 100 or 150 finished tasks would look busy. Not reproduced |
| `GitHubForge.swift:109` | Every listed runner counts as online, also one GitHub calls `offline` |
| `Forge.swift:240` | GitHub has no fresh runner list of its own, so what the engine confirms before it deletes an instance can come from the 3-second cache. Rust asks GitHub |
| `TokenRequirements.swift:55`, `OrgPermissions.swift:79` | Users of an Enterprise Server are sent to the token pages of github.com. Rust names their own server |
| `GitHubClient+Runs.swift:13` | Up to 20 pages of runs are read each poll, and only the first few runs are used. Rust reads one page |
| `GitHubClient+QueueActions.swift:39` | One run that fails stops the others, which may then be cancelled but not queued again. Rust goes on with them |
| `GitHubClient.swift:365` | The date of a registration token is read without fractions of a second, which GitHub's own example has. Not reproduced |
| `PipelineLogText.swift:66` | GitHub's logs start with a byte order mark, so the time of the first line is not read. Rust skips the mark. Not reproduced on a real log |
| Error bodies | An error page larger than the limit of a request is reported as too large, not by its status. Not reproduced |

## Test migration
`KinhinKitTests/Forges*`, `GitHubScaleSet*`; fixtures shared between Swift and Rust.

## Shadow, cutover and rollback
Read-only first: Rust reads demand alongside Swift and compares counts; acting only through [06](06-fleet-engine.md). Rollback by flag.

## Risks
| Risk | Mitigation |
|---|---|
| Subtle request differences get a client rate limited | Request-level diff of recorded traffic in step 2 and 7 |
| Experimental forges have thin tests | Port tests first; mark parity gaps in the sub-plan, not in code |

## Definition of done
- [ ] All six forge modules pass replay fixtures on three OSes.
- [ ] Live e2e smoke green for the four beta-supported forges.
- [ ] The list of docs citations that need regenerating is recorded for cutover.

**Open questions:** Whether Azure DevOps and Bitbucket need live tests before cutover or stay experimental as today.
