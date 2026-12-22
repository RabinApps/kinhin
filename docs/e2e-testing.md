# End-to-end testing

<!-- docs-sync:begin test-count-e2e -->
`swift test` runs 7015 test methods against fakes (`FakeTart`, `FakeSSH`, `FakeGitea`, ...), with no VMs and no network.
<!-- docs-sync:end test-count-e2e -->

With `--parallel` it takes about five minutes. That keeps the suite fast, but it can only prove kinhin agrees with its
own model of a forge or a runner. The end-to-end (e2e) suite in `Tests/E2E` checks the model against the real thing: a
real forge in a container, a real kinhin daemon, a real runner image, and a job that really runs inside a guest.

[← Back to README](../README.md) · [Contributing](../CONTRIBUTING.md) · [Adding a forge](adding-a-forge.md)

## How it is built

- **A separate Swift package** (`Tests/E2E/Package.swift`). The root `swift test` and `scripts/check.sh` can never
  load it, so nothing here boots a container unless you run `scripts/e2e.sh`.
- **Swift Testing**, not XCTest: parameterized `@Test(arguments:)` gives the forge × runtime matrix for free, tags
  group the tiers, and one `.serialized` parent suite (`Infra`) keeps the heavy suites from fighting over the Mac.
- **A black box.** The suite drives the real `kinhin` binary as a subprocess and judges outcomes by what the forge
  itself reports, never by kinhin's own view of events. It has no dependency on `KinhinKit`.
- **Sandboxed.** Every scenario gets its own support directory (`KINHIN_SUPPORT_DIR=/tmp/ke2e-<id>`: config, state,
  logs, daemon socket) and reads its forge tokens from the environment (`KINHIN_TOKEN_STORE=env`, a debug-build
  feature). It never touches your real config, daemon or Keychain. This is why `scripts/e2e.sh` builds a **debug**
  `kinhin`.

## Running it

**Run it in CI.** The script refuses to run outside CI unless `KINHIN_E2E_LOCAL=1` is set, and that is for a local
test the user asks for, never routine. Start the `e2e.yml` workflow by hand
(`workflow_dispatch`, choosing the tier) and read its logs. The commands below are what the workflow runs, for
reference; do not type them locally.

```bash
scripts/e2e.sh                # quick: CLI, security and coverage guards. Seconds, no Docker.
scripts/e2e.sh --local        # + real Gitea/Forgejo lifecycle, fleet behavior, smoke toolchains (Docker, container)
scripts/e2e.sh --full         # + GitLab CE and the whole toolchain catalog (hours, several GB)
scripts/e2e.sh --local -- --filter LifecycleTests     # anything after -- goes to `swift test`
```

`--full` turns the Tart macOS (`macos-tahoe-base`), Tart Linux (`ubuntu`) and host lanes on unless their variables
are already set. Narrow the matrix with environment variables:

| Variable                                            | Effect                                                                         |
| --------------------------------------------------- | ------------------------------------------------------------------------------ |
| `KINHIN_E2E_FORGES=gitea,forgejo`                   | Only these forges (`gitea`, `forgejo`, `gitlab`, `github`, `buildkite`, `bitbucket`, `azuredevops`) |
| `KINHIN_E2E_RUNTIMES=docker,appleContainer`         | Only these runtimes                                                            |
| `KINHIN_E2E_HEAVY=1`                                | Include GitLab CE (several GB, minutes to boot)                                |
| `KINHIN_E2E_TOOLCHAINS=full`                        | The whole toolchain catalog instead of the smoke set                           |
| `KINHIN_E2E_TART_BASE=<macOS tart image>`           | Turn on the Tart macOS lane (bakes from it with `image prepare --source`)      |
| `KINHIN_E2E_TART_LINUX_BASE=<Linux tart image>`     | Turn on the Tart Linux lane (e.g. `ghcr.io/cirruslabs/ubuntu:latest`)          |
| `KINHIN_E2E_ISOLATION=shared`                       | Run lanes under `isolation: shared` instead of the default `strict`, unless the test sets its own |
| `KINHIN_E2E_HOST=1`                                 | Turn on the host lane (jobs run on this Mac, in the sandbox's work dirs)       |
| `KINHIN_E2E_GITHUB_TOKEN`, `KINHIN_E2E_GITHUB_REPO` | Turn on the GitHub lane against a **throwaway** repository                     |
| `KINHIN_E2E_BUILDKITE_TOKEN`, `KINHIN_E2E_BUILDKITE_SCOPE` | Turn on the Buildkite lane against a **throwaway** organization; the scope is `org/cluster` and the cluster needs a `kinhin` queue (`KINHIN_E2E_BUILDKITE_REPO` overrides the placeholder repository the pipeline names) |
| `KINHIN_E2E_BITBUCKET_TOKEN`, `KINHIN_E2E_BITBUCKET_SCOPE` | Turn on the Bitbucket lane against a **throwaway** repository with one commit; the scope is `workspace/repo`, the token a repository access token with `repository:write`, `pipeline`, `pipeline:write` and `runner:write` |
| `KINHIN_E2E_LINUX_HOST_VM=<local Tart VM>`          | Turn on the [Linux host lane](#bitbucket-strict-on-a-linux-host): kinhin runs inside a clone of this VM, made by `scripts/e2e-linux-host-setup.sh provision` (`linux-host-e2e`). `KINHIN_E2E_LINUX_HOST_BIN`, `_KEY`, `_USER` and `_IMAGE` override the Linux kinhin, the SSH key, the VM's user and the step image |
| `KINHIN_E2E_BITBUCKET_RUNNER_DIR` | For `BitbucketTartRunnerTests`: a folder with Atlassian's runner (`bin/start.sh`, `bin/runner.jar`) and a Java 25 JDK in `jdk` (`jdk/Contents/Home/bin/java`) |
| `KINHIN_E2E_AZURE_TOKEN`, `_ORG`, `_PROJECT`, `_POOL` | Turn on the Azure DevOps lane against a **throwaway** project and its self-hosted pool (authorized for all pipelines); the PAT needs Agent Pools, Build and Code scopes. `KINHIN_E2E_AZURE_REPO` names another repository for the pipeline files, `KINHIN_E2E_AZURE_FLOOR=1` runs with `min_runners: 1` if the pool fails jobs fast when no agent matches |
| `KINHIN_E2E_KEEP=1`                                 | Keep the sandbox directories (config, logs) of a failed run                    |
| `KINHIN_E2E_VIDEO_IMAGE=<image>`                    | Turn on the real-video test of `kinhin video` (a built video image, e.g. `kinhin-video:local`); `KINHIN_E2E_VIDEO_RUNTIME=container\|docker` picks the runtime |
| `KINHIN_E2E_GITEA_IMAGE`, `_FORGEJO_IMAGE`, `_GITLAB_IMAGE` | Override the pinned forge images                                       |
| `KINHIN_E2E_AI=1`                                   | Turn on the live healing-advisor lane (macOS 26+ with Apple Intelligence turned on) |

A run that is stopped (Ctrl-C, a closed terminal, a `pkill` from another session, a sleeping Mac) can leave a daemon,
containers, baked images and `/tmp/ke2e-*` sandboxes behind, and pipelines, files and runners on a hosted forge.
`scripts/e2e.sh` sweeps those before it starts and again when it exits, and `scripts/e2e-sweep.sh` does the same on its
own. Each run records what it makes on a hosted forge in `~/Library/Caches/kinhin-e2e`, so even a killed run is cleaned up by the
next one ([hosted forges](e2e-hosted-forges.md#if-a-run-leaves-things-behind)). On the Mac, the sweep only touches things the suite created (sandboxes named `ke2e-*`,
containers named `ke2e-*` or `ke2ed-*`, or built from a `ke2e-*` image, and daemons recorded in a sandbox's `daemon.pid`), and does
nothing while another run is active.

### What the machine needs

- Apple Silicon, with **Docker** (Docker Desktop, OrbStack or Colima), and/or the `container` CLI, and/or Tart.
  Lanes whose runtime is missing are skipped.
- **A real fleet can keep running for Docker, Apple container and host lanes.** The suite's daemon mints and adopts only
  `ke2ed-*` instances (`KINHIN_INSTANCE_PREFIX`, a debug-build switch), so a fleet's `kinhin-*` containers are never
  touched. The fleet and the suite still share the Mac's CPU, memory and disk. kinhin sizes each daemon from host totals
  and does not see the other one, so before an e2e run raise the fleet's `reserve` (cpu, memory) by the suite's share,
  and lower it afterward.
- **Tart lanes run beside a fleet too, up to Apple's cap.** Apple caps running macOS VMs at two per Mac. A Tart macOS
  lane therefore refuses to start only while the fleet already runs two macOS VMs, since its own VM would be a third.
  A fleet's stopped VMs and its Linux VMs never block a lane. Leftovers of an earlier run (`ke2ed-*`) always block, and
  `scripts/e2e-sweep.sh` removes them. The rule is `Instances.tartBlockers` (`Tests/E2E/Sources/E2ESupport/Runtimes.swift`).
- Plenty of free disk (the Docker VM filled up once during this work and silently broke pulls and container starts). Forge images, runner images and the Docker VM's own disk add up; a full Docker VM makes pulls
  fail with `no space left on device`.
- A LAN address. Containers cannot reach the host's `localhost`, so the suite addresses its forges by the Mac's
  address (plain http, with `allow_insecure_http: true` in the sandbox config).
- It cannot run in `kinhin-xcode` CI: that runner is itself a Tart VM, and Apple Silicon does not nest VMs. See
  [`.github/workflows/e2e.yml`](../.github/workflows/e2e.yml): run by hand (`workflow_dispatch`) on a dedicated Mac
  labelled `kinhin-e2e`, never on pull requests. The nightly and weekly schedules are switched on once that Mac exists
  (beta-2); until then the T2 and T3 cadences below are the target. Until that Mac is registered the workflow has no
  runner and the tiers cannot run at all: do not run them locally instead.
- Register the Mac with `scripts/e2e-mac-setup.sh check`, then `create-user`, `prepare` and `register` in that order
  (each has `--dry-run`). [Setting up the e2e Mac](e2e-runner-mac.md) explains the separate macOS account, the
  security settings the repository needs and the cleanup steps.

### On a Linux host

The package builds on Linux, and the Docker lanes (Gitea and Forgejo in Docker, the Docker runtime) run there. Tart,
Apple container and the macOS host lane need a Mac. Use a Linux host only for a test the user asks for: the script
refuses to run outside CI unless `KINHIN_E2E_LOCAL=1` is set.

```bash
KINHIN_E2E_LOCAL=1 KINHIN_E2E_FORGE_HOST=172.17.0.1 KINHIN_E2E_FORGES=gitea KINHIN_E2E_RUNTIMES=docker \
  scripts/e2e.sh --local -- --filter 'LifecycleTests|OneJobGiteaTests'
```

- `KINHIN_E2E_FORGE_HOST` is the address the containers use to reach the forge. Forges publish on loopback too, but a
  container cannot reach the host's `localhost`. The Docker bridge gateway (`172.17.0.1` by default; check with
  `docker network inspect bridge`) is the usual choice.
- Needs Docker and a Swift 6.2 or newer toolchain. `scripts/ci-install-swift.sh` installs the one CI uses on Ubuntu 24.04.
- The runner image build downloads the Gitea runner from `gitea.com` and reads its version from `gitea.com`. Docker
  lanes also look up `api.github.com`. Containers must resolve and reach these hosts. If the build reports
  `Could not resolve host: gitea.com`, the network blocks them; the test then fails before any job starts.
- Last run on an x86_64 Linux host: the two `Job lifecycle` tests passed. The two `Telemetry` tests failed on
  the `cicd_pipeline_result` checks, and the cause is not yet known. Treat that as an open item, not a
  pass.

### Bitbucket strict on a Linux host

`BitbucketStrictDockerTests` runs kinhin itself on a Linux host: a clone of an Ubuntu 24.04 Tart VM, driven from the
Mac over SSH (`LinuxHostLane`). In the VM, Atlassian's runner stays in bubblewrap and each step gets a fresh Docker
container. The suite runs on the Mac as usual; only kinhin, its runner and the steps are in the VM.

Make the VM once, and again after a kinhin change that needs a new step image:

```bash
scripts/e2e-linux-host-setup.sh build       # a debug Linux kinhin of this checkout, built in Docker
scripts/e2e-linux-host-setup.sh provision   # the base VM linux-host-e2e: Docker, bubblewrap, fuse2fs, the step image
scripts/e2e-linux-host-setup.sh verify      # optional: boot a throwaway clone and probe what the lane needs
```

`provision` installs Docker Engine (Ubuntu's `docker.io`), bubblewrap, socat, fuse3 and fuse2fs, adds `user_allow_other`
to `/etc/fuse.conf`, turns on lingering for the VM's user and loads the [bubblewrap AppArmor profile](tasks.md#sandboxed-runs-on-linux)
when Ubuntu restricts user namespaces. It never turns that restriction off. `check` reports what is missing, and every
command takes `--dry-run`.

Then run the lane with the Bitbucket variables of the [hosted forges](e2e-hosted-forges.md) exported in the same shell:

```bash
KINHIN_E2E_LOCAL=1 KINHIN_E2E_FORGES=bitbucket KINHIN_E2E_LINUX_HOST_VM=linux-host-e2e \
  scripts/e2e.sh --local -- --filter BitbucketStrictDockerTests
```

`scripts/e2e.sh` builds the Linux kinhin again first, and each lane copies it into its clone, so a code change needs no
new VM. The token reaches kinhin in the VM on the SSH session's stdin and lives only in the daemon's environment. Each
clone (`ke2e-lh-*`) is deleted when its test ends, and `scripts/e2e-sweep.sh` deletes one a killed run left. `--full`
turns the lane on when `linux-host-e2e` exists. The trial switch `KINHIN_TRIAL_BITBUCKET_DOCKER=1` is set by the lane.

## The tiers

| Tier | What                                                                              | Where                                 | Cadence             |
| ---- | --------------------------------------------------------------------------------- | ------------------------------------- | ------------------- |
| T0   | The fake-based suite (`scripts/check.sh`)                                         | `kinhin-xcode` CI                     | Every PR            |
| T1   | Quick: CLI, security, coverage guards (real binary, sandboxed filesystem)         | Anywhere the binary builds            | On demand           |
| T2   | Local: Gitea and Forgejo in Docker; Docker and Apple container runtimes           | The e2e Mac                           | Nightly             |
| T3   | Full: + GitLab CE and every toolchain                                             | The e2e Mac                           | Weekly              |
| T4   | Credential-gated: GitHub (and, when fixtures exist, the other hosted forges)      | The e2e Mac, secrets from CI          | Weekly, if secrets  |

## What is checked

**`LifecycleTests`** (forge × runtime, from `LifecycleCase.all`: every `ForgeKind` × every `RuntimeKind`). A job is
pushed to a real forge. The test then asserts, with the forge as judge:

1. The job ran **inside the guest**: it opens a "proof" issue whose body is the guest's `uname -s`, hostname and working
   directory, and the kernel matches the runtime (`Linux` for containers and Tart Linux, `Darwin` for Tart macOS) and
   the hostname is not this Mac's. In host mode, where it is this Mac, the job must have run in its instance's work
   directory inside the sandbox.
2. The instance that ran it is **deleted** afterwards, within the forge's exit rule (deregistration or idle grace).
3. The forge **no longer lists** the runner (kinhin deregistered what it spawned).
4. The access token is **absent from kinhin's log** and the daemon is still alive.
5. A job that **fails** is reported failed by the forge, produced no proof, and a good job afterwards still runs.

**`FleetBehaviorTests`**: pause/resume (a paused fleet starts nothing, even after a runner is killed), a `SIGKILL`ed
daemon whose orphan runner is reconciled away by the next daemon, the `max_runners` ceiling with two concurrent jobs,
a job longer than the idle grace on every Gitea/Forgejo lane, a picked-up job not being scaled down under it with no
floor (Gitea 1.26, Forgejo, GitLab), a forge that hangs mid-job (`docker pause` for 45 s) costing neither the runner
nor the job, the Tart `warm_pool` (a warm VM waits, the next job claims it), and a broken image backing the fleet off
instead of crashing. It also pins a known limitation ([below](#known-limitations)) with `withKnownIssue`, which fails
loudly the day the limitation is fixed.

**`FeatureTests`**: on a busy fleet, `status --json` shows the busy instance, `pipeline --json` lists it, `logs`
shows the daemon's history with no token, and `requeue`/`skip` are refused clearly on a forge without a queue API.
Routing precedence with two pools (Docker default, Apple container by repo route): a repo route beats the default on
Gitea and Forgejo; the workflow route is pinned as a known issue.

**`ImageUpdateTests`** (no forge and no daemon; Docker and Apple container, whichever this Mac has): `kinhin image update`
for the Linux images against the real runtime and the real Docker Hub. The first check on an image with no record takes a
baseline (and builds nothing), the second finds it up to date. A record rewritten to an old digest is reported as a newer
version by `--check`, which still builds nothing, and `--apply` rebuilds it on the registry base, leaves the image in the
runtime, records the new digest and keeps the old one for a rollback; a check afterwards says up to date. A base pinned to a
digest is never checked and records nothing, an unknown image is a usage error (exit 2), and `--check` with `--apply` is
too. The "newer version" is made up: the suite cannot make Docker Hub publish a new Ubuntu, so it plants an old digest. The
`--apply` test is a real bake (the base layers, the runner agent and the commit), several minutes on a cold cache. To run it
yourself, and only when you mean to:

```bash
KINHIN_E2E_LOCAL=1 scripts/e2e.sh --local -- --filter ImageUpdateTests
KINHIN_E2E_LOCAL=1 KINHIN_E2E_RUNTIMES=docker scripts/e2e.sh --local -- --filter ImageUpdateTests   # one runtime
```

**`VideoTests`** (quick tier, hermetic): `kinhin video init | list | build | music search | add | list` through the real binary against a local
stand-in for the music library (`MusicLibraryStub`, a small Python server; a debug `kinhin` is pointed at it with
`KINHIN_OPENVERSE_URL`, which release builds never read). It checks that search honors the license and length filters and lists
built-in tracks first; that `add` downloads the file with the right SHA-256, writes the provenance `.json`, and sets `music:` in the
video's YAML while keeping its comments; that a non-reusable license is refused (exit 2) before anything is saved and CC BY needs
`--license cc-by` and brings its credit; that several videos need `--video` and only that one is edited; that a JSON config is
not rewritten; that `theme new` writes a starter that extends a built-in theme and the video suite accepts it; and that a rate-limited or unreachable library is exit 4 with the built-in tracks still shown. One test builds a
real video in a container from a track added with `music add` and checks `music.json` and the finished mix's loudness; it runs
when `KINHIN_E2E_VIDEO_IMAGE` is set (it is skipped otherwise).

**`HealingTests`** (Gitea on Docker; the healing agent on second-scale cadences with `KINHIN_HEALING_TIMINGS=fast`, a
debug-build switch): a reserve no Mac can meet makes the agent prune a planted stale cache entry on its own, then queue an
image prune for approval; `heal` exits 1 and `status` carries the `healing` alert until `heal dismiss` closes it, and a
dismissed fix is not raised again. `healing.auto: none` turns the cache prune into an approval that `heal approve` runs;
`healing.enabled: false` journals nothing while jobs still run. A broken image (runners failing on a healthy runtime,
which no rule covers) is surfaced with no advisor; with a fixed advisor (`KINHIN_HEALING_ADVISOR=stub:…`, debug only) a
pick outside the allowlist is ignored and a destructive pick only waits for approval. On the Tart Linux lane a warm VM
deleted out of band is recycled on its own and the next job still runs. With `KINHIN_E2E_AI=1` the real on-device model
answers from the daemon with an allowed fix or none. Every scenario checks that the daemon survived, the token never
reached the log and the journal is owner-only. **`HealingCLITests`** (quick tier): `heal` with no daemon (exit 1, a
stable document), `approve`/`dismiss` argument and daemon errors, `healing:` validation (exit 3) and export, and the MCP
`heal_status` tool with no approving tool beside it.

**`TelemetryTests`** (quick tier, no Docker; a real `kinhin daemon` with an unreachable forge, OTLP to a local stand-in
collector, `OTLPCollectorStub`, a small Python server that records each POST's path, headers and the printable strings in its
body, so a test can tell which metrics, span names and resource attributes an export carries without a protobuf decoder).
It checks, against the daemon as a black box:

- *Prometheus:* `GET /metrics` answers with the always-published `kinhin_` gauges and the forge request counter (by forge and
  status class, never by URL); only `GET /metrics` is served; a bare `prometheus_listen` port is unreachable on the LAN address
  while `0.0.0.0` is reachable and logs a warning; a port that is already taken leaves telemetry off and the daemon up.
- *Reload:* `kinhin config reload` leaves an unchanged listener alone, moves it to a new port (same daemon process, old port
  released), closes it when `enabled: false`, re-opens it, and refuses an invalid config (exit 3) before it reaches the daemon.
- *OTLP:* metrics and logs reach the collector with the kinhin resource (`service.name`, `service.version`, host attributes, the
  user's attribute, the SDK's own) and keep coming; collector headers from `OTEL_EXPORTER_OTLP_HEADERS` arrive as request
  headers and never in the log or the exported data; `protocol: grpc` opens an HTTP/2 connection (`HTTP2PrefaceProbe`); an
  unreachable collector never hurts the daemon; a stopping daemon flushes what it had not yet exported (`export_interval_seconds: 3600`).
- *Environment:* `OTEL_EXPORTER_OTLP_ENDPOINT` beats the config endpoint, `OTEL_METRICS_EXPORTER=none` removes a signal,
  `OTEL_RESOURCE_ATTRIBUTES` adds attributes but `service.name` cannot be replaced, `OTEL_SDK_DISABLED=true` wins over
  `enabled: true`. The sandbox strips inherited `OTEL_*` variables so a developer's collector never leaks into a run.
- *Off by default:* with no `telemetry:` section, or `enabled: false` naming a port and a collector, nothing is bound and the
  collector receives nothing.
- *Logs and validation:* `log_format: json` writes one JSON object per line (even with telemetry off) and the default stays plain
  text; thirteen bad `telemetry:` values are each exit 3 and name their key, and a config using every key validates.

**`AlertsTests`** (quick tier, no Docker; a real `kinhin daemon` with an unreachable forge, alerts to a local stand-in webhook,
`WebhookStub`, a small Python server that records each POST's path, headers and body). It checks: a fleet that cannot start sends
one `startup` alert in each of the generic, Slack, Discord and ntfy shapes (and never the forge token); with no `alerts:` section
or `enabled: false` nothing is sent; a webhook answering 500 is tried and the daemon keeps answering `status`; `kinhin alerts test`
posts once, exits 4 on a refusing endpoint and 3 with no webhook; two `webhooks:` with different `events:` each receive
only their own event types (the `startup` alert reaches the one that selected it) and `alerts test --webhook NAME` reaches
only that one, and the legacy single `webhook:` still works; a plain-http, non-loopback URL is refused (exit 3). A problem that
is raised and then clears needs a fleet that starts, so that pair is covered by the unit suite; a real Slack, Discord or ntfy
endpoint is a manual check.

**`TelemetryLifecycleTests`** (local tier: a real forge and runtime, per forge × runtime cell, the daemon exporting to the stub and
to `/metrics`): after a real job, `kinhin_jobs_picked_up` and `kinhin_jobs_completed` count it, each of clone, boot, register and
teardown was timed, `cicd_pipeline_run_duration` is a histogram and `cicd_pipeline_result` is the forge's verdict (`success`; on Bitbucket its runner's log gives it), and one job trace reaches the collector with the
`kinhin.job` root and its phase spans, the instance id as a span attribute, and the kinhin resource; the instance's log lines
arrive with its id. No instance name, job name or token appears on any metric, and no token on any export. A failing workflow is still counted as
picked up and completed (`failure`, never `success`), is not a `cicd_system_errors` sample, and the next job is
counted too.

**`CLITests`**: version and exit codes (usage 2, config 3), `--json` errors, `config init` on a pristine machine,
`config migrate`, `config export` and `import`, the account lifecycle, `doctor` (and a support bundle with no token in it), runtimes and routes,
read-only inventory commands, toolchain detection, `workflow test` and `workflow route`, `reset`, and an MCP
handshake over stdio.

**`SecurityTests`** (from [security.md](security.md)): support directory, config, log directory, log file and daemon
socket are owner-only; plain http to a remote forge is refused unless opted in (loopback is allowed); a host route
needs `--consent`; tokens never appear in command output or the log.

**`OneJobGiteaTests`** (Gitea 1.23/1.24/1.26, Forgejo 11/15), under `isolation: strict`: on a server that enforces one
job (Gitea 1.24+, Forgejo 15+) two jobs from one workflow run on different instances and the first finds no `.runner`
file; on an older one no runner is registered, no job starts, and `doctor --json` names the server.

**`OneJobReplayTests`** (the enforced servers): a hostile job collects what it can read as root in its container (files,
deleted files still open, every process's arguments and environment, the runner's memory) and a second client replays
it while the job runs and after kinhin has stopped. The job can read the running runner's credential, but the server
hands it no other job and rejects it afterwards; the registration token is not among what it finds. The same attack
took a second job on Gitea 1.23 and Forgejo 11 before `strict` refused them.

A guest under `strict` cannot reach a forge on this Mac: the guest firewall blocks private addresses. So on Apple
container these two suites' job-running tests were run (2026-12-12) with a kinhin build that had the guest firewall and
per-instance network removed; the refusal test ran on the unmodified build. The network side of `strict` is therefore
not covered by them.

**`OneJobGitLabTests`** (GitLab CE, gated like GitLab's own lifecycle lane on `KINHIN_E2E_HEAVY=1` or naming `gitlab`
in `KINHIN_E2E_FORGES`): a runner waiting for a job still has a working token and has started no `bash` stand-in;
jobs finish with trace, artifacts and cache; a `run:` job fails under `strict` even when it sets `FF_CONCRETE`; the
reset answers 201 and the runner delete 204; and the runner tokens a job can find in environments, files and the
runner's memory take no job under `strict`, during it or after (under `shared`, the control, they do). Run on Apple
container (2026-12-12) with the guest firewall removed, for the reason above.

**`AzureAgentCredentialTests`** (gated on the `KINHIN_E2E_AZURE_*` variables): signs in with the credential of throwaway
agent records and checks that it cannot enable, add, change or delete agents or listen as another one, that a disabled
agent is given no job, and that a running job outlives disabling its agent. It also checks that the credential cannot
take over an agent that is already listening, read a job it takes as another agent, or outlive its own agent. Two known
issues are recorded there: it can listen as an agent that is offline, and an access token outlives its agent. The last
test attacks a real `strict` runner on Apple container (and Tart, where configured): a job starts a second listener while another
job waits. They are what [`strict` on Azure DevOps](forges/azuredevops.md#how-strict-serves-azure-devops) relies on.

**`BitbucketReplacementTests`** (gated on the `KINHIN_E2E_BITBUCKET_*` variables): with `min_runners: 1` and
`max_runners: 2`, runs a job and samples Bitbucket's runner list until that runner has been replaced. Some runner must be
online in every sample.

**`BitbucketRunnerDeletionTests`** (same variables, Docker only): an experiment. It deletes a runner from
Bitbucket while its step works and prints whether the step still finishes and reports, which would let `strict` serve a runner
inside its guest.

**`BitbucketStrictTests`** (same variables and a macOS Tart base image): `isolation: strict` on Bitbucket. The runner stays on the
Mac and each step gets a VM. Two jobs in a row must each find a fresh VM with no runner process in it and SSH on the Mac closed
to it. A failing step must be reported failed and the next one still run. Afterwards no VM may be left and the access token must
not be in kinhin's log. The runner reaches Bitbucket only through the helper's relay: if no runner comes online, the test
prints what the relay refused and the runner's connection errors, and afterwards neither log may hold a refusal or a
connection that went around the relay. It needs a free macOS VM slot.

**`BitbucketStrictLinuxTests`** (the same variables and a Linux Tart base image; run, passing, 2026-12-21): the same
two-step and recovery checks with the helper's Linux guest preparation in a fresh Linux Tart VM, and a hostile step.

**`BitbucketStrictContainerTests`** (the same variables and Apple container; run, passing, 2026-12-21): `isolation:
strict` with each step in a fresh Apple container. The lane uses the baked Linux image's `zsh`, `rsync`, `git` and
`sudo`, and checks two steps back to back in different kernels, the
guest shell, tools and working folder, step variables, strict capabilities and kernel limits, DNS, blocked Mac
connections, a failing step and recovery, and no container or network left. Its hostile test checks links to a Mac canary
from `build` and `tmp`, FIFOs, device and setuid attempts, mount and user-namespace refusal, the mounts and shared folders
a step can see, and a tampered `/etc/zshenv` and `/etc/zsh/zshenv` in the next step. A third test checks that lane
teardown removes the helper and sandbox.

**`BitbucketStrictDockerTests`** (the same variables and `KINHIN_E2E_LINUX_HOST_VM`; **not run yet**): `isolation:
strict` on a [Linux host](#bitbucket-strict-on-a-linux-host), with each step in a fresh Docker container. The ordinary test
checks two steps in different containers, no runner in `ps`, strict capabilities, a closed gateway, none of the VM's
ports or this Mac's reachable from the step (each one first opened from the VM itself), no host path or runner secret in
the step, a failing step and recovery, and no container or network left. The hostile test leaves artifacts that link to
`/proc/self/environ`, `/proc/self/mem` and a canary key in the VM user's `~/.ssh`, and none may arrive as a file; writes
twice the step's disk (`docker.disk_gb`) into `build`, which must stop with "No space left" while the VM keeps its
`reserve.disk_gb`; looks for the VM's sockets in the container; and leaves root-owned owner-only files in `cache` and
`artifact`, which must be uploaded or removed, with no root-owned file left in the instance's folders and empty shares
in the next step, a fresh container.

**`BitbucketTartRunnerTests`** (same variables, `KINHIN_E2E_BITBUCKET_RUNNER_DIR` and `KINHIN_E2E_TART_BASE`): an
experiment. Atlassian's runner has a `macos-tart` mode that Atlassian does not document: the runner stays on the
Mac and runs each step in a Tart VM. The test tries three ways for a step to ask for it, without kinhin, and prints
whether two steps in a row finished. It fails if a VM is reused or left behind, or if the runner's secret is, as written, in a folder a VM can read. It
needs a free macOS VM slot.

**`BitbucketStrictHostileTests`** (the same variables and a macOS Tart base image; run, passing on 2026-12-20): a hostile step under
`isolation: strict` with Atlassian's real runner. The step leaves links to a canary of the Mac among its artifacts, which
the runner reads from the shared folder and uploads, and the next step says whether what it was given is the canary. The
steps get the canary's path and digest, never its content.

**`BitbucketRunnerCredentialTests`** (gated on the `KINHIN_E2E_BITBUCKET_*` variables; **not run yet**): finds out whether
`strict` could serve a Bitbucket runner inside its guest. It prints whether a runner can be disabled and whether its own credential can undo that,
add or delete runners, and, from a real step on Docker, whether the step can reach its runner's secret and survives the
runner being disabled.

**`ToolchainTests`**: `kinhin bench toolchains --thorough` cold-installs, verifies and runs a workload for tools in a
real guest on Docker, Apple container and Tart Linux (a smoke set by default, every one of which must actually run;
the whole catalog with `KINHIN_E2E_TOOLCHAINS=full`), failing on any failed row or any skip without a reason; and a
real runner job on every guest runtime that runs `kinhin-toolchain install node@22` and proves it.

**`CoverageTests`** keep the suite honest as kinhin grows. They need no infrastructure:

- every forge in `kinhin auth set --help` must be classified in `CoverageTests.forges` as live, gated or waived with a
  reason, so adding a forge fails here until someone decides how it is tested;
- every runtime `kinhin runtimes route add` accepts must have a `RuntimeKind` (Tart twice: macOS and Linux guests), so
  a new runtime joins the forge × runtime matrix or fails here;
- every command in `kinhin help` must map to a test or a stated reason in `CoverageTests.commands`, and no entry may
  name a command that no longer exists;
- every command must answer `--help` with exit 0.

### A hostile Bitbucket step under strict

Under `isolation: strict` Bitbucket's runner stays on the Mac, in a macOS sandbox, and a helper does its `tart` and `ssh`
calls (`OutsideRunner`). What a hostile step can do to that part is tested in the main package, not here:

- **Unit tests** with fakes and the real `sandbox-exec`, run by `swift test`: `OutsideRunnerSandboxTests` (links, hard links,
  other programs, other Unix sockets, the copied `kinhin` run with other arguments), `OutsideRunnerSharesTests` (FIFOs,
  sockets, an oversized cache log, odd names, folders nested past `PATH_MAX`, files made undeletable), `AtlassianTartFrontEndTests`
  (step boundaries), `OutsideRunnerDiskLimitTests` (the watch) and `OutsideRunnerControlTests` (more than 32 connections, frames that lie about their length, a flood of
  refused calls against the helper's log).
- **`OutsideRunnerHostileLiveTests`**, live, in `scripts/hostile.sh`: the real helper, sandbox, shims and Tart VMs, with a
  script in place of Atlassian's Java runner that makes runner 6.0.8's calls through the shims. Its credential is made up,
  so it needs no token and no Bitbucket. Set `KINHIN_HOSTILE_TART_IMAGE` to a local macOS image that trusts kinhin's guest
  key in `~/.tart/ssh` (an image `kinhin image prepare` made), with the guest agent and passwordless `sudo` for `admin`.
  Each VM is a clone named `hostiletest-or-…`, deleted afterwards; a test waits while two other VMs run and skips with less
  than 50 GB free. It checks that links the runner or the guest leaves in a shared folder read and write nothing of the Mac,
  and that the guest can make no device or setuid file there; that the runner's secret is in no file a VM can read; that a
  step finds nothing of the last one, and that a guest's changes to its own system stay in its VM; that a guest which swaps
  its host key is not reached again; that 190 MB of output leaves the helper's memory and the disk as they were; that
  nothing of the instance runs after its helper was killed mid-step and stopped; and that a step which writes past
  `vm.disk_gb` (1 GB in the test), fast, from four writers and ending at once, puts no more than that on the Mac's disk,
  is told the limit, and that the runner goes on. `OutsideRunnerVolumeTests` does the same with a real disk image and no
  VM, in `swift test`.
- **`BitbucketStrictHostileTests`**, above, for what only Atlassian's real runner shows, and its Apple container sibling
  `BitbucketStrictContainerTests` (run, passing, 2026-12-21).

## Hosted forges

GitHub, Buildkite, Azure DevOps and Bitbucket are real services, so their lanes are gated on credentials. The full
set-up (accounts, tokens, secrets, what the first run must confirm) is in
[Setting up the hosted e2e lanes](e2e-hosted-forges.md).

## Adding a forge

Follow [adding-a-forge.md](adding-a-forge.md), then:

1. Add a `ForgeFixture` in `Tests/E2E/Sources/E2ESupport/` (see `GiteaFixture`): start a throwaway server, mint a
   token, create a repository, push workflows, and report the proof issue, run statuses and registered runners from
   the forge's own API.
2. Add a case to `ForgeKind` and to the `switch` in `Lane.start`.
3. Classify it in `CoverageTests.forges`. If it cannot run locally, mark it gated or waived and say why.

## Known limitations

- **Gitea 1.24 and older show no queued job until a runner exists.** The task API lists a task only after a runner
  asks for it, so with `min_runners: 0` kinhin never sees the work. The suite runs those versions with
  `min_runners: 1` (a warm runner) and pins the blind spot in `FleetBehaviorTests.queuedJobIsSeenWithoutAFloor`, which
  expects it as a known issue on Gitea 1.24.
- **A `min_runners` floor lands in the default pool.** Host lanes therefore run without one (Gitea 1.26, Forgejo,
  GitLab), since a host route can never be the default.
- **Workflow routes never match on Gitea or Forgejo.** Neither queue endpoint names a job's workflow (a Gitea 1.26 job
  carries only its name, labels, branch, commit and URLs; the run carries the workflow *file*, not its `name:`), so an
  `owner/repo@Workflow` route is ignored and the repo route or labels decide. Pinned in
  `FeatureTests.routesWinInPrecedenceOrder`. Repo routes work.
- **Gitea 1.25+ and Forgejo 11+ do not have that limit.** kinhin reads `/actions/jobs?status=queued` (Gitea; a job
  nobody has picked up is `queued`, and `waiting` matches nothing) and `/actions/runners/jobs?labels=` (Forgejo; the
  labels are the runner's label set). Verified live with no floor on Gitea 1.26.4 and Forgejo 11. Gitea 1.25.5 listed
  the same job on the same endpoint; the no-floor lifecycle has not been run on 1.25 itself.

## Status

What has actually been run, so the table does not claim more than it checked (2026-10-10):

| Lane                                                      | Status                                                                     |
| --------------------------------------------------------- | -------------------------------------------------------------------------- |
| Quick tier (CLI, security, coverage)                      | Run, passing                                                               |
| Tart guard beside a fleet (`TartGuardTests`, pure rule)   | Unit-tested, passing locally; a `full` run beside a live fleet **not run yet** |
| Gitea, Forgejo, GitLab CE × Docker, Apple container       | Run, passing (lifecycle, failing job)                                      |
| Gitea, Forgejo, GitLab CE × Tart Linux (`ubuntu`)         | Run, passing (lifecycle, failing job; long job on Gitea/Forgejo)           |
| Gitea, Forgejo, GitLab CE × Tart macOS (`macos-tahoe-base`) | Run, passing (lifecycle, failing job; long job on Gitea/Forgejo)         |
| Gitea (1.26), Forgejo, GitLab CE × host                   | Run, passing (lifecycle; long job and failing job on Gitea/Forgejo)        |
| Gitea 1.25                                                | Endpoints probed live; lifecycle **not run**                               |
| Fleet behavior (all tests above)                          | Run, passing                                                               |
| Features (busy-fleet commands, routing precedence)        | Run, passing; workflow routes pinned as a known issue                      |
| Toolchains: bench `--thorough` smoke set                  | Run, passing on Docker, Apple container, Tart Linux; full catalog **not run** |
| Toolchains: per-job `kinhin-toolchain install`            | Run, passing on Docker, Apple container, Tart Linux, Tart macOS            |
| GitHub                                                    | Fixture written, **not run**: needs a throwaway repository and a token     |
| Buildkite                                                 | Lifecycle and telemetry under `strict` on Apple container (2026-12-18) and on Tart macOS and Linux VMs (2026-12-20): run, passing. Docker, `isolation: shared` and a hostile job using its agent's token: **not run** |
| Bitbucket                                                 | Lifecycle and telemetry on Docker and Apple container under `isolation: shared`: run, passing (2026-12-19). On Tart macOS VMs under `strict` (`BitbucketStrictTests`): run, passing (2026-12-20), also through the runner's HTTPS relay. Linux steps under `strict` in Tart VMs (`BitbucketStrictLinuxTests`) and Apple containers (`BitbucketStrictContainerTests`): run, passing (2026-12-21). Steps in Docker on a Linux host under `strict` (`BitbucketStrictDockerTests`): written, **not run**. On Tart (macOS and Linux VMs) under `shared` and the host runtime: **not run** |
| Azure DevOps                                              | One job on Apple container under `isolation: shared` and two under `strict`, scaled from zero with an offline placeholder agent in the pool: run, passing (2026-12-18, Azure DevOps Services). Lifecycle and telemetry under `strict` on Tart macOS and Linux VMs: run, passing (2026-12-20). A job on Docker under `shared`: run, passing (2026-12-21). The rest of the lane, Docker on a Linux host and Azure DevOps Server: **not run** |
| Image updates on Docker (`ImageUpdateTests`)              | Run, passing locally (2026-12-01), 5 tests, the real bake took 142 s       |
| Image updates on Apple container (`ImageUpdateTests`)     | Written, compiles, **not run**                                             |
| Telemetry (quick tier: `TelemetryTests`)                  | Written, **not run** in CI yet (#64)                                       |
| Telemetry with a job (`TelemetryLifecycleTests`)          | Written, **not run** in CI yet (#64); Forgejo × Docker on a Mac fails (2026-12-12) |
| Alerts (quick tier: `AlertsTests`)                        | Written, compiles, **not run** (no `kinhin-e2e` runner yet)                |
| Healing (quick tier: `HealingCLITests`)                   | Run, passing (2026-10-14)                                                  |
| Healing on Gitea × Docker (`HealingTests`, 6 scenarios)   | Run, passing (2026-10-14)                                                  |
| Healing, live on-device advisor (`KINHIN_E2E_AI=1`)       | Run, passing on macOS 27 with Apple Intelligence (2026-10-14)              |
| Healing on Tart Linux (warm VM deleted out of band)       | Written, **not run**: needs the Tart Linux lane                            |
| One job per runner, Gitea 1.23/1.24/1.26, Forgejo 11/15 (`OneJobGiteaTests`, `OneJobReplayTests`) | Run, passing (2026-12-12, Apple container; guest firewall removed for the tests that run jobs) |
| One job per runner, GitLab CE 18.4 (`OneJobGitLabTests`)                      | Run, passing (2026-12-12, Apple container, guest firewall removed)         |
| A Bitbucket runner is replaced without a gap (`BitbucketReplacementTests`) | Run, passing (2026-12-19, Docker and Apple container) |
| Whether a Bitbucket step outlives its runner's record (`BitbucketRunnerDeletionTests`) | Run (2026-12-19, Docker). The answer is no: deleted while its script runs, the step stays in progress and its output never arrives; deleted during set-up, it ends with an error |
| Whether a Bitbucket runner can stay outside its step's VM (`BitbucketTartRunnerTests`) | Run (2026-12-19, one Mac). The answer is yes, for a step with the `macos` label and no `image:`: two steps of one runner each ran in a fresh VM, and the runner's secret was in no shared file. With an `image:`, Bitbucket refused the pipeline (`custom-image-not-supported`). The Docker label was **not run** |
| A hostile Bitbucket step against what stays on the Mac under `strict` (`OutsideRunnerHostileLiveTests`, stand-in runner) | Run, passing (2026-12-20, one Mac, macOS 26.6 guests): all five cases |
| A hostile Bitbucket step with Atlassian's runner (`BitbucketStrictHostileTests`) | Run, passing (2026-12-20, one Mac, macOS 26.6 guests): none of the three links reached the Mac's canary, and the step's ordinary artifact came through |
| What a Bitbucket runner's credential can do (`BitbucketRunnerCredentialTests`) | Written, **not run** |
| What an Azure DevOps agent's credential can do (`AzureAgentCredentialTests`) | Run (2026-12-18, Azure DevOps Services): it can listen as an agent that is offline but cannot read the jobs it takes, and cannot take over a listening one; an access token outlives its agent (both known issues). A hostile job under `strict` on Apple container could not take the next job: run, passing. Run again in full (2026-12-21): the same results, and the hostile job could not take the next job on Apple container or Tart Linux and macOS VMs either; the running-job test passed on Docker. One control request got a server error (500) from Azure and passed on a rerun |
| App UI, App Intents, upgrade/migration                    | **Not started** (out of scope of this pass)                                |

The website has its own browser suite, `website/e2e` (Playwright): see "Website tests" in [CONTRIBUTING.md](../CONTRIBUTING.md). It is separate from the forge tiers above and needs no credentials.
