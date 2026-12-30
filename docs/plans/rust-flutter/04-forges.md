# 04 Forges

> **Phase:** P2 · **Status:** In progress: every forge is ported. GitHub, Buildkite, Azure DevOps and Bitbucket have only met a mock server · **Blocked by:** 03 · **Blocks:** 06 · **Gate:** feeds G2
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
1. Port the shared HTTP layer (retry, rate limit, pagination, transport). Exit: behavior matches on retry and rate-limit fixtures. Test: transport parity tests. Done for what Gitea and GitHub's classic runners use, with the conditional GET, list and registration token caches. Long polls came with the scale sets, and the other authorization schemes with the forges that need them.
2. Record HTTP fixtures from the Swift tests into a shared fixture folder. Exit: every forge test has a replay fixture. Test: fixture replay run on Swift.
3. Port GitHub including the scale-set listener, JIT and sessions. Exit: replay fixtures pass. Test: GitHub suite. Classic runners and [scale sets](#scale-sets-in-rust) are ported in `kinhin_forges::github`, in Docker and on the machine itself, tested against a mock server only: no real GitHub was asked.
4. Port GitLab, Gitea/Forgejo. Exit: replay fixtures pass. Test: per-forge suites. Gitea and Forgejo are ported in `kinhin_forges::gitea`, tested against a mock server and tried by hand against Gitea 1.26.4. Real jobs run with Gitea 1.26.4 and Forgejo 11 and 15 (`scripts/rust/live-test.sh`). GitLab is ported in `kinhin_forges::gitlab` with its registration in Docker, also under `isolation: strict`, and runs real jobs with GitLab CE 19.7.0 and 16.11.10 (`scripts/rust/gitlab-live-test.sh`): [what is left](#the-other-forges-in-rust).
5. Port Bitbucket, Azure DevOps, Buildkite. Exit: replay fixtures pass. Test: per-forge suites. All three are ported in `kinhin_forges` (`buildkite`, `azure_devops`, `bitbucket`) with their registration in Docker, tested against a mock server only: [what is left](#the-other-forges-in-rust). Bitbucket under `isolation: strict` keeps its runner outside with `kinhin-outside`, on a Mac only so far.
6. Port caches and token health. Exit: cache hit and miss counts equal Swift on traces. Test: cache parity tests.
7. Live smoke against the e2e forge setups (`scripts/e2e-forges-setup.sh`). Exit: demand and registration work end to end. Test: e2e forge scripts with `KINHIN_ENGINE=rust`.

Steps 3 to 5 include each forge's list of finished jobs, which the [queue ETA](rust-core.md#queue-eta) rebuilds its history from. Every adapter that exists has it.

## Scale sets in Rust

The connection is in `kinhin_forges::github::scale_set`, the engine's part in `kinhin_fleet::listening`. What differs from Swift:

- A job is only acquired when the fleet has room for it. Room is 0 while the fleet is paused or drains, when an account is refused, and while a runtime waits after failures. Swift acquires every job it is offered.
- A message is acknowledged after its jobs were acquired. A message with an unknown event is read as far as it can be, with a warning. In Swift it comes back for ever.
- The session is recorded on the disk before its first poll. After a crash the next start takes over that session. The record stays when GitHub did not confirm its end.
- A session that another machine holds is an alert, and is tried again with growing pauses.
- While the connection is down the queue is unknown, not empty and not what it was last.
- A job that was acquired stays with this fleet: GitHub has no way to give it back. It waits through a pause.
- The names are Swift's: `<name>` for the VMs of `image`, `<name>-<image>` for each of `images:` with labels, `<name>-container`, `<name>-docker` and `<name>-host`. The log names them. An image that is missing gets no jobs: its set asks for none. Before, with several runtimes, the set of the VMs was called `<name>-tart`; that one stays on GitHub until somebody deletes it.

Only a real GitHub can show: whether it offers a job again whose message was acknowledged but that nobody acquired, whether it lets a new process refresh the session of one that crashed, and what it does with a capacity of 0 while jobs run.

## The other forges in Rust

What the Rust engine does not do for GitLab, Buildkite, Azure DevOps and Bitbucket. It refuses these and names the setting or the account.

- Bitbucket under `isolation: strict` on Linux and Windows. On a Mac its runner stays outside the VM or container (`kinhin-outside`), tested with stand-ins ([what is left](isolation-parity.md#what-is-left-of-package-9)).
  On Linux only a debug build serves it, for a trial ([what is left](isolation-parity.md#what-is-left-of-package-6)).
- Buildkite and Azure DevOps runners on the machine itself. They cannot run there in Swift either: a host route needs accounts of one repository, and theirs are always a cluster or a pool. The rule is a safeguard, so Rust keeps it and has no host code for them. The others run there ([how](05-runtimes-images.md#host-mode-in-rust)), Bitbucket not on Windows. GitLab's (`gitlab-runner run-single`) takes its token from `CI_SERVER_TOKEN`, so nothing is registered. The process that looks after it removes the runner on the server after the job (`DELETE /api/v4/runners`). The runner hands its environment on to the job, so a job can read the token until then. That is why a strict GitLab account is refused on the host; Swift lets it through.

Where Rust differs from Swift:

- It checks the scopes of a GitLab token, and that the server is GitLab 16 or newer, when it connects. Swift does so only in its token check. A server that does not say is accepted.
- An empty part in a Buildkite rule (`a**b`) matches any text, as one `*` does. In Swift it matches nothing.
- A Buildkite job is only reserved for an instance that was just seen running and that nobody removes. Buildkite has no call that gives a job back: one reserved for an instance that then goes waits up to 5 minutes. The record says `registering` at once, so after a crash the next engine deletes the instance.
- Bitbucket allows about 1,000 requests an hour. Rust keeps its runner list for 15 seconds and the steps for 15 (repository) or 60 (workspace), and a runner that waits for its replacement asks every 15 seconds.
- The path of a Bitbucket scope has to be lowercase ASCII letters, digits, `.`, `_` and `-`.

- Two waiting jobs never have the same id. Gitea, Forgejo and Bitbucket jobs have the id that the server gives; Swift makes one of the repository, the name and the time.
- An error says whether the server did not answer, refused the token, lacks a permission or does not have the scope (`AccessProblem`), for `code` in `forge_probe`.

GitLab CE has shown that its runner works under `strict` without its token in the job, and that nothing is left of it afterwards. Only a real server can show: which scopes a fine-grained GitLab token reports, that a Buildkite agent leaves the list after its job, and that the Stacks API answers as its documentation says. For Azure DevOps: that a job waits in its hold until the agent is disabled, and that the server refuses to delete an agent with a reserved job. For Bitbucket: that its runner works with `linux-shell` or `macos` as its runtime and takes its secret from its standard input (tried only with a stand-in and with Java alone), the wording of the runner's log and how many requests its limit really allows.

## Kinhin Relay in Rust

Pull request [200](https://github.com/RabinApps/kinhin/pull/200) (Swift, open) lets a machine take jobs from Kinhin Relay. Alex asked on 2026-12-27 to bring it to Rust before it merges, beginning
with what is least likely to change. That part is in `kinhin_forges::relay`, ported from the pull request at `11f19748`:

- the messages of machine protocol 2, checked against Relay's contract (`Tests/RelayContract`, a copy from the pull request),
- the sign-in with a code (`DeviceSignIn`), which gives the machine its id and token,
- the connection (`RelayListener`): runs, declines, token rotation, status, reconnects, and the ends that are for good. All 13 transcripts of the pull request replay over a real WebSocket on the machine.

The rest of the pull request that needs no app followed the same day:

- **The account.** `forge: kinhin-relay` has the machine id as its `scope` and, for a Relay of your own, its address as `instance`. The token is stored like every other. `kinhin auth relay` writes both, and
  Relay's new tokens replace the old one in the store.
- **The engine's part** (`PushedRunsForge`, `kinhin_fleet::lifecycle::pushed`). Relay sends each job with the config of its runner, so nothing starts ahead of a job, and each instance gets one. No forge lists
  that runner. A small script in the instance writes down how it ended, and the engine asks for that. `pause` and `resume` also reach Relay.
- **The commands** `auth relay`, `relay workspaces`, `share`, `settings`, `jobs` and `feedback`, and `start --relay URL` or `KINHIN_RELAY_URL` ([what differs](08-cli.md#what-exists)).

**Jobs of Gitea and GitLab servers.** Relay has these besides GitHub's ([pull request 8](https://github.com/RabinApps/kinhin-relay/pull/8) there), and the Rust engine takes them. The Swift app does not.

- Relay registers a runner with the server for the one job and sends its credentials (`run_forge`). `kinhin_bootstrap::PushedRunner` checks them: the label must be the job's own, and the token goes over plain http
  only to a private address. What cannot start is declined with the reason, so that Relay sends the job elsewhere.
- The instance downloads the server's own runner program, checks its SHA-256 against the release's list, and runs it for that job: gitea-runner 6.2.1 or gitlab-runner 19.7.0, the versions that Relay's command line for Linux has.
  The steps run in the instance itself, as GitHub's do. A runner that gets no job for five minutes ends.
- kinhin tells Relay that it takes them (`forge:gitea`, `forge:gitlab`) unless the account's jobs run in a runner sandbox, which these runners do not have. Forgejo's are not taken, because its runner is untested here.
- `strict` cuts jobs off from the local network, so a server that is only there is out of their reach.

**Tried on Linux:** a real Relay (run locally) and GitLab CE 19.7.0, from `kinhin auth relay` to jobs that passed, failed and took less than two seconds in Docker, and the script for VMs in a container. **Not tried:** Gitea's runner,
except with a stand-in, a job of GitHub's from a real Relay, and any of it on a Mac.

**Still to do:** the caches with `kinhin relay cache`, the `local-network` setting with softnet, the connection in `status` and the history of its jobs, whose documents are Swift's to define, and the app. They wait until
the pull request has merged. **Not tried:** GitHub's jobs from a real Relay, in Swift or in Rust, and Relay's jobs in VMs or Apple containers on a Mac.

What differs from Swift:

- It also runs on Linux and Windows. The sign-in and the pools name the real system, and texts say "this machine". Docker counts as Linux: a pool of Windows containers is not told apart yet.
- A connection on which the server says nothing for three beats is given up. Swift waits until the system notices.
- A listener that gave up forgets the runs that wait, because nobody would hear how they end.
- A listener that stops first sends what is left, such as the runs it hands back.
- A message about a run is masked, and cut at 2,000 characters. The device has no model id.
- A server address with a path is refused, as for the other forges.
- Relay's jobs run in Docker, in Apple containers and in Tart VMs. The machine itself, Windows containers and Hyper-V VMs are refused for them when the config loads.
- After a restart the engine still watches the instances that it finds, but no longer reports their end, because the connection is new and does not know their runs. Swift does the same.

As in Swift, an update that was handed to a connection which broke at that moment is lost. Whether Relay accepts one twice, so that kinhin could send it again, is a question for Relay. The version in
`Cargo.toml` is `0.0.0`, which a Relay with a higher minimum would refuse; the release has to set it before anyone can use this.

## Suspected bugs in the Swift forges

The Rust code behaves the same until Alex decides, unless the row says otherwise.

| Where | What |
|---|---|
| `GiteaForge.queuedJobs` | An organization account with an empty queue fails each poll: the fallback asks for the organization's task list, which Gitea does not have. Gitea 1.26.4 answers 404. Running jobs use the same list |
| `GiteaClient+Tree.swift:17`, `GiteaClient.swift:498` | A ref with a slash is percent-encoded twice. Gitea 1.26.4 answers 400 for `feature/x` |
| `GiteaClient.swift:310`, `GiteaForge.swift:338` | Running tasks are matched by `runner_name`, which Gitea 1.26.4 does not send. Name, start and pipeline of a job are missing. Rust reads `/actions/jobs` |
| `GiteaForge.swift:361`, `:370` | The end of a job is read from `updated_at`. Gitea sends `completed_at`, which Rust reads |
| `GiteaClient.swift:607` | An empty later page of tasks becomes placeholder tasks, so exactly 50, 100 or 150 finished tasks would look busy. Not reproduced |
| `GitHubForge.swift:109` | Every listed runner counts as online, also one GitHub calls `offline` |
| `Forge.swift:240` | GitHub has no fresh runner list of its own, so what the engine confirms before it deletes an instance can come from the 3-second cache. Rust asks GitHub |
| `TokenRequirements.swift:55`, `OrgPermissions.swift:79` | Users of an Enterprise Server are sent to the token pages of github.com. Rust names their own server |
| `GitHubClient+Runs.swift:13` | Up to 20 pages of runs are read each poll, and only the first few runs are used. Rust reads one page |
| `GitHubClient+QueueActions.swift:39` | One run that fails stops the others, which may then be cancelled but not queued again. Rust goes on with them |
| `GitHubClient.swift:365` | The date of a registration token is read without fractions of a second, which GitHub's own example has. Not reproduced |
| `PipelineLogText.swift:66` | GitHub's logs start with a byte order mark, so the time of the first line is not read. Rust skips the mark. Not reproduced on a real log |
| `GitLabForge.swift:129` | The fresh runner list takes who is busy from the last read of the running jobs. A runner that has just taken a job can look idle and be deleted. Rust reads the jobs again |
| `BuildkiteForge.swift` | It has no fresh runner list of its own, as GitHub. Rust asks Buildkite |
| `BuildkiteForge.swift:265` | A pool's `key=value` labels become tags of its agents, but only the account's labels decide which jobs count. A job that asks for `node=22` of a pool gets no agent |
| `AzureDevOpsClient.swift:165` | A `+` in a query stays as it is, so a pool with one in its name is looked up with a space. Rust encodes it. Not reproduced |
| `BitbucketForge.swift:72` | The runner list and the steps are read again every 3 seconds, far above Bitbucket's limit of about 1,000 requests an hour. An idle runner that waits for its replacement asks every second (`FleetLifecycle.swift:588`). Rust asks less often |
| `BitbucketForge.swift`, platform marker | The labels decide it for a runner on the machine itself too. A Mac whose fleet is labelled `linux` makes `linux.shell` runners there, which no step fits. Rust goes by the system of the machine |
| `RunnerBootstrap+Bitbucket.swift`, `HostRuntime+Bitbucket.swift` | On the host the OAuth secret is an argument of `start.sh`, which every user of the machine can read. Rust gives it to Java on standard input |
| `HostRuntime+Buildkite.swift`, `HostRuntime+AzureDevOps.swift` | No config reaches them: `ConfigLoader.validateHostScopes` refuses a host route next to such an account |
| `BitbucketModels.swift:34` | A scope such as `acme/..` is accepted. Rust refuses it |
| `GitHubClient+History.swift:11` (pull request 284) | The jobs of every finished run are read, also of runs older than the time asked for. Rust skips those |
| `FleetReconcile+Queue.swift:204` | The id that Gitea and Forgejo's queue has is not read, so a workflow that was dispatched twice gives two jobs with one id: their estimates mix, and "Run next" takes the wrong one. Rust reads it, and Bitbucket's |
| `FleetReconcile+Queue.swift:119` | Jobs of two servers with the same repository and id count as one. Rust tells the servers apart |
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
