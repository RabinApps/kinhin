# Forge support

Which CI platforms kinhin serves, how to connect each one, and how to serve many accounts from one fleet.

[← Back to README](../README.md) · [Per-forge API notes](forges/README.md) (endpoints, versions)

Step-by-step guides per forge: [GitHub Actions](https://kinhin.dev/how-to-run-github-actions-on-a-self-hosted-mac) · [GitLab CI](https://kinhin.dev/how-to-run-gitlab-ci-jobs-on-a-mac) · [Gitea and Forgejo Actions](https://kinhin.dev/how-to-run-gitea-or-forgejo-actions-on-a-mac)

A **forge** is a CI platform. kinhin speaks one protocol to all of them (get a registration token, list and remove
runners, report queued demand), and each platform implements it behind that interface. One fleet can serve **several
at once**: each VM is assigned to whichever forge has the most pending work, registers there, and is deleted when
its job finishes.

| Forge               | Status       | Runner agent   | Scope                                                  |
| ------------------- | ------------ | -------------- | ------------------------------------------------------ |
| GitHub Actions      | ✅ supported | actions-runner | `owner/name` repo or org, optional enterprise instance |
| Gitea Actions       | ✅ supported | gitea-runner   | `owner/name` repo or org, any instance                 |
| Forgejo Actions     | ✅ supported | gitea-runner   | `owner/name` repo or org, any instance                 |
| GitLab CE           | ✅ supported | gitlab-runner  | project or group path (`group/sub/proj`)               |
| Azure Pipelines     | ✅ supported | azure agent    | agent pool name, `instance` is the organization URL; scaling from zero needs a [placeholder agent](forges/azuredevops.md#empty-pools) |
| Buildkite           | ✅ supported | buildkite-agent | `org/cluster`                                         |
| Bitbucket Pipelines | ✅ supported | bitbucket runner | workspace or `workspace/repo`; needs [`min_runners: 1`](forges/bitbucket.md#keep-a-runner-online), and `isolation: shared` except for macOS VMs |
| Kinhin Relay        | 🧪 experimental, opt-in | actions-runner | machine id; set up with `kinhin auth relay` ([guide](relay.md)) |

## What has been tested

Gitea, Forgejo and GitLab CE run real jobs on every runtime in kinhin's [end-to-end suite](e2e-testing.md): a real
server in a container, a real runner, and a job whose result the forge itself reports. GitHub Actions has been run by
hand against github.com; its e2e lane needs a throwaway repository and is not run yet. Azure Pipelines has run part of
the suite, on apple/container and Tart macOS and Linux VMs ([what it covered](#azure-pipelines)). Buildkite has run part of the suite, on
apple/container and Tart macOS and Linux VMs ([what it covered](#buildkite)), and so has Bitbucket Pipelines, on Docker and
apple/container ([what it covered](#bitbucket-pipelines)).

| Forge                 | Versions run                     | Runtimes                                                           |
| --------------------- | -------------------------------- | ------------------------------------------------------------------ |
| GitHub Actions        | github.com                       | Tart macOS VMs, apple/container                                    |
| Gitea Actions         | 1.24, 1.26                       | Tart macOS and Linux VMs, apple/container, Docker, host            |
| Forgejo Actions       | 11                               | Tart macOS and Linux VMs, apple/container, Docker, host            |
| GitLab CE             | 18.4                             | Tart macOS and Linux VMs, apple/container, Docker, host            |
| Azure Pipelines       | Azure DevOps Services            | Tart macOS and Linux VMs, apple/container                          |
| Buildkite             | buildkite.com                    | Tart macOS and Linux VMs, apple/container                          |
| Bitbucket Pipelines   | Bitbucket Cloud                  | Docker and apple/container, `isolation: shared`; Tart macOS VMs, `isolation: strict` |

Under `isolation: strict` (the default), Gitea older than 1.24 and Forgejo older than 15 cannot limit a runner to one
job, so they get runners only in a `strict` container (an Apple container pool, or Docker on a Linux host), which keeps
the runner's credential from its job ([how](isolation.md#how-strict-serves-an-old-gitea-or-forgejo-server)). In Tart VMs
and on the host they are refused: upgrade the server, or set `isolation: shared` ([Isolation](isolation.md#forges-strict-refuses)). The
runs above, except Azure Pipelines, Buildkite and Bitbucket, are from before `strict` existed, so they do not cover the
default. Azure Pipelines and Buildkite have run under `strict` on apple/container and Tart macOS and Linux VMs. `strict` serves Bitbucket in macOS Tart VMs
only, and has run there. Under `strict`, Gitea, Forgejo 15 and
GitLab CE have run real jobs on Docker on a Linux host, before the last fixes to `strict`. On apple/container they
have run only in a test build without the guest firewall ([status](e2e-testing.md#status)).

Gitea 1.24 and older report no queued job until a runner exists, so they need `min_runners: 1`; Gitea 1.25+ and
Forgejo 11+ list queued jobs themselves and work with `min_runners: 0`. If something doesn't work for you, please open a
"Forge report" issue.

## Connecting a forge

Every forge is an entry under `accounts:` in `config.yaml`, with its own token in the Keychain. You can add one with
`kinhin auth add <name> --<forge> --scope <scope>` or in the app's Connect form. `kinhin auth set --<forge>` stores or
replaces the token (`--account NAME` targets a specific account).

Agents are baked into the image only when a token for that forge exists, so no credential means no agent.

### GitHub

The main path. The [Quick start](../website/guide/quick-start.md) walks through the token and the first fleet.

```yaml
accounts:
  - name: github
    forge: github
    scope: "acme/widgets" # or an org name
    instance: "https://github.example.com" # optional; github.com when absent
    labels: [] # unused for GitHub
```

Token: a personal access token, fine-grained or classic. Use a fine-grained one limited to what kinhin serves if you can:

| Token | For one repository | For an organization |
| --- | --- | --- |
| Fine-grained | Repository permissions: Administration read and write, Actions read-only, Metadata read-only | Organization permission: Self-hosted runners read and write. Repository permissions, on all repositories: Actions read-only, Metadata read-only |
| Classic | `repo` | `admin:org` and `repo` |

The account's `instance` is optional: leave it out for github.com. When it is present it must be a base URL —
GHES (`https://github.example.com`) or GHEC data residency (`https://acme.ghe.com`) — and `allow_insecure_http`
applies to it the same way as for self-hosted Gitea/Forgejo/GitLab.

### Gitea and Forgejo

Forgejo is Gitea's upstream and wire-compatible, so both use the same runner binary and the same setup.

```yaml
accounts:
  - name: gitea # or "forgejo" with forge: forgejo
    forge: gitea
    instance: "https://gitea.example.com"
    scope: "owner/name" # or an org name
    labels: ["macos:host"] # jobs opt in via runs-on: macos:host
```

Token: an access token with runner-management rights on the scope (`kinhin auth set --gitea` or `--forgejo`). The
runner has no single-job mode, so kinhin deletes the VM shortly after its runners go idle.

### GitLab

Self-managed GitLab CE 16.0 or later (run end to end on 18.4).

```yaml
accounts:
  - name: gitlab
    forge: gitlab
    scope: "group/project" # or a group path; subgroups nest
    instance: "https://gitlab.example.com"
    labels: ["macos"] # runner tags
```

Token: a personal, project or group access token with `create_runner`, `manage_runner` and `read_api` (or `api`)
scopes. Creating runners needs Maintainer on a project or Owner on a group. kinhin creates each runner through the API,
runs one job, and deletes it. A pending job counts as demand when every tag it asks for is one some pool advertises
(the runners carry the pool's labels). `vm.ephemeral: false` is rejected for a GitLab account, because the runner
deletes itself after one job. Only the tagged jobs of projects the token can read count; a single project the token
cannot read is an error, not an empty queue.

### Azure Pipelines

Azure DevOps Services. Under `isolation: strict`, each job waits until its agent is closed to other jobs; use a pool of its
own for code you do not trust ([how it works](forges/azuredevops.md#how-strict-serves-azure-devops)).

```yaml
accounts:
  - name: azure
    forge: azuredevops
    instance: "https://dev.azure.com/your-org"
    scope: "kinhin" # the agent pool's name
    labels: ["kinhin"] # what a pipeline's demands must name
```

Token: a personal access token with Agent Pools (read and manage).

**To scale from zero, the pool needs an offline placeholder agent.** Without an agent that could run the job, Azure fails
it at once instead of queueing it, and kinhin starts nothing. Set it up as described in
[Empty pools](forges/azuredevops.md#empty-pools) before your first pipeline run.

- **Tested** (2026-12-18, Azure DevOps Services, apple/container): with a placeholder in the pool and `min_runners: 0`, a
  runner took a pipeline job in under 30 seconds, the job ran for over 4 minutes and succeeded, and the instance was
  deleted when the engine stopped. On 2026-12-20, a passing and a failing job each ran in a fresh Tart macOS or Linux VM
  under `isolation: strict`, with their telemetry, and were gone afterwards. On 2026-12-21, a hostile job under `strict`
  could not take the next job on apple/container or Tart macOS and Linux VMs, and a job ran on Docker under `shared`
  ([what was tested](forges/azuredevops.md#what-has-been-tested)). In beta 2, one user ran smoke jobs with two concurrent VMs.
- **Not tested:** Azure DevOps Server, several Macs on one pool, real application builds, Tart VMs under `isolation: shared`
  since beta 2, Docker on a Linux host, and the rest of the [end-to-end suite](e2e-testing.md).

### Buildkite

Buildkite is hosted only, so there is no `instance`. kinhin's agents join one cluster. Under `isolation: strict`, kinhin
reserves one job and gives the agent a token for that job, never the cluster's agent token
([how it works](forges/buildkite.md#one-job-per-agent-under-strict)).

```yaml
accounts:
  - name: buildkite
    forge: buildkite
    scope: "your-org/your-cluster" # organization slug, then the cluster's name or UUID
    labels: ["queue=kinhin"] # agent tags; this is the default
```

Token: a REST API access token with `read_agents`, `write_agents`, `read_builds`, `read_clusters` and `write_clusters`.

Create a self-hosted queue named `kinhin` in the cluster first: kinhin checks that the queue exists. A step selects it
with `agents: { queue: kinhin }`.

- **Tested** (2026-12-18, Buildkite's free plan, one cluster with a self-hosted `kinhin` queue, apple/container,
  `isolation: strict`): scaled from zero, a job ran in a fresh container that was gone afterwards. A failing job was
  reported failed and the next one still ran. Result and run time reached [telemetry](telemetry.md), also for a job
  shorter than the poll interval. On 2026-12-20, the same tests passed on a Tart macOS VM (macOS 26.6) and a Tart Linux VM
  (`ghcr.io/cirruslabs/ubuntu`) under `isolation: strict`
  ([what was tested](forges/buildkite.md#what-has-been-tested)).
- **Not tested:** Docker and `isolation: shared`. A hostile job that tries to take another job with its agent's token has
  not been run either.
- **Not available:** the host runtime, since an account covers a whole cluster ([why](security.md)).

### Bitbucket Pipelines

Bitbucket Cloud only, so there is no `instance`. `isolation: strict`, the default, serves steps in Tart VMs (macOS and Linux)
and Apple containers: the runner and its credential stay on the Mac, and each step gets a fresh VM or container
([how it works](forges/bitbucket.md#how-strict-runs-a-step)). Docker and host routes need `isolation: shared` on the account, because a job there can read its runner's credential and take more steps
with it ([why](isolation.md#forges-strict-refuses)). Use that only for code you trust.

```yaml
accounts:
  - name: bitbucket
    forge: bitbucket
    scope: "your-workspace/your-repo" # or a workspace
    # isolation: shared # for anything but macOS VMs; this account only, the others keep the default, strict
min_runners: 1 # Bitbucket fails a step at once when no runner is online
max_runners: 2 # room for the next runner to start before the old one goes
```

For `strict`, then run `kinhin setup repair host-agent`, which installs the Bitbucket runner and its JDK on the Mac, and
`kinhin setup repair tart` if Tart or Softnet is missing.

Token: a repository access token (or a workspace one, not tested) that can read repositories and pipelines, and read and
write runners.

A step selects the runner with `runs-on: [self.hosted, linux.shell]`, or `macos` in place of `linux.shell`. Bitbucket
allows only lowercase letters, digits and dots in a label, so `kinhin-docker` becomes `kinhin.docker`. A Tart Linux pool
needs a `linux` label ([how runners register](forges/bitbucket.md#registration-flow)). Under `strict`, a step must not have an
`image:`, or Bitbucket refuses the pipeline.

- **Tested** (2026-12-19, Bitbucket Cloud, one repository, Docker and apple/container, `isolation: shared`): a job ran in a fresh container
  that was gone afterwards, with its runner. A failing job was reported failed and the next one still ran. With
  `min_runners: 1` and `max_runners: 2`, a runner stayed online until its replacement was. Pickup, completion and run time
  reached [telemetry](telemetry.md).
- **Tested under `isolation: strict`** (2026-12-20, macOS Tart VMs, one repository): two jobs in a row on one runner each ran in a fresh
  VM, with no runner process in it and SSH on the Mac closed to it. A failing job was reported failed, the next one still ran, and
  no VM was left.
- **Not tested:** Tart (macOS and Linux VMs) under `isolation: shared`, the host runtime, and a workspace-wide account.
- **Tested under `isolation: strict`** (2026-12-21, Linux Tart VMs and Apple containers, one repository): two steps in a row each ran in a fresh VM or container, a failing step was reported failed and the next one still ran, and a hostile step reached nothing of the Mac or the next step.
- **Not available:** `isolation: strict` on Docker and the host, and Bitbucket Data Center.

### Kinhin Relay

**Kinhin Relay** is opt-in and experimental. It routes GitHub Actions jobs from Relay's GitHub App to this Mac, so
the Mac needs no GitHub token for them. Sign in with `kinhin auth relay`; see [Kinhin Relay](relay.md).

Want another forge? Open a [feature request](https://github.com/RabinApps/kinhin/issues/new/choose).

## Multiple accounts

Serve as many orgs, instances and pools as you like from one fleet. Accounts named `github`, `gitea` and `forgejo` are
the primary ones; any other name works for additional accounts:

```yaml
accounts:
  - name: work # lowercase letters, digits, - or _
    forge: github
    scope: "bigco"
  - name: home-gitea
    forge: gitea
    scope: "me/repo"
    instance: "https://git.home.lan"
```

- `kinhin auth add work --github --scope bigco` writes the entry, `kinhin auth list` shows every account, and
  `kinhin auth remove work` deletes the entry and its token. The app's Connect form has the same controls.
- Remove an account, or change its `forge`, `instance` or `scope`, when it has no instances left (`kinhin status`), or stop
  the fleet first. A reload [refuses such a change](/guide/config#live-reload) while the account still has instances. A
  restart of the daemon or the app does not check: it uses the new config and deletes them.
- Each account has its own token and attach state. One account with a bad token is detached with the reason in the
  status line while the others keep serving.
- Top-level `repo:`, `gitea:` and `forgejo:` keys are rejected; declare every forge in `accounts:`.

## Plain `http://` instances

Self-hosted instances must use `https://` because the token is sent with every request; `localhost`, `127.0.0.1` and
`[::1]` are exempt. When an instance is http, the account opt-in is `allow_insecure_http: true`:

```yaml
accounts:
  - name: lab-gitea
    forge: gitea
    scope: "me/repo"
    instance: "http://gitea.lan:3000"
    allow_insecure_http: true # the token is sent in cleartext
```

kinhin logs a warning each time such an account attaches.

This flag applies only to self-hosted forges (Gitea, Forgejo, GitLab, or any GHES host). GitHub is
hosted by default, so it must never use `http://`; when a GitHub account does declare `instance: http://...`, the
account's `allow_insecure_http` opt-in lets the token cross the network in cleartext.

## Enterprise instances

GitHub accounts can carry an optional enterprise host. It is required to use GitHub Enterprise Server or GitHub
Enterprise Cloud with data residency, but otherwise optional: a blank or absent `instance` means github.com.

```yaml
accounts:
  - name: ghes
    forge: github
    scope: "bigco"
    instance: "https://github.example.com" # GHES base URL, or https://acme.ghe.com for GHEC data residency
    labels: [] # unused for GitHub
```

The runner's own registration `--url` is still `https://<host>/<scope>`; only the API and web links change. GitHub
still requires https: `allow_insecure_http` is accepted for GHES accounts, but https is always expected.

## Per-project toolchains and forges

[Per-project toolchains](toolchains.md#per-project-toolchains) need the branch or tag a job runs at and the repo's
`.kinhin/config.yml` (or the older `.kinhin.yml`). GitHub, Gitea/Forgejo and GitLab supply both.

## More forges

Adding a platform means implementing the Forge protocol (client, bootstrap script, lifecycle notes); the autoscaler,
pool, checklist and status surfaces come for free. For the full step-by-step checklist (config, engine, runner bootstrap,
CLI, app, tests and docs), follow [Adding a forge](adding-a-forge.md); the protocol itself is in
`Sources/KinhinKit/Forges/Forge.swift`. Forges decide _who hands kinhin jobs_; [runtimes](runtimes.md) decide _where
those jobs run_.
