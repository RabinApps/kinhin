---
name: kinhin-configure
description: Edit or write a kinhin config.yaml safely - accounts per forge, labels, capacity, runtimes and routes, token scopes. Use when the user wants to connect a forge, change labels, runners or VM sizing, or fix a config that fails validation.
---

# Configure kinhin

**Beta status:** GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps Services, Buildkite and Bitbucket Cloud are supported. Gitea, Forgejo and GitLab CE have run real jobs on
every runtime; GitHub on Tart macOS VMs and apple/container; Azure DevOps on apple/container, Tart macOS and Linux VMs and Docker; Buildkite on apple/container and Tart macOS and Linux VMs; Bitbucket on Docker and apple/container with `isolation: shared`, and on Tart macOS and Linux VMs and apple/container under `strict`.

## Rules

- The config is `~/Library/Application Support/Kinhin/config.yaml` (capital K). `kinhin config init` writes a
  commented starter. Edits made through the CLI or app preserve comments. Routes, projects and labels reload live in a
  running daemon. After editing the file by hand run `kinhin config reload`; while the fleet runs it asks first, so without
  a terminal add `--yes`, once the user agrees. Running jobs go on, and a reload refuses to remove or move an account that
  still has instances: wait until they are gone, never stop the fleet for it without asking.
- **Never put tokens in the config.** Tokens live in the Keychain: `kinhin auth set [--account NAME]`.
- Every forge goes under `accounts:`. The old top-level `repo:`, `gitea:` and `forgejo:` keys are rejected.
- After every edit run `kinhin config validate`. It exits 3 when the config is invalid.
- `isolation:` (`v0.0.1-beta-10` and later): unset means `strict` (one runner per VM by default, Tart Softnet required,
  no shared cache). `runners_per_vm` above 1 then shares only macOS Tart VMs, with no VM boundary between those jobs and no
  `sudo` in them; ask the user first. `share_cache` in runners needs `isolation: shared`; ask for that too.
  `strict` also serves Bitbucket only in Tart VMs and Apple containers, serves a Gitea older than 1.24 or Forgejo older than 15 only
  in an Apple container pool (or Docker on a Linux host), runs Azure DevOps with `runners_per_vm: 1` only, and a `strict` Linux container reaches only public addresses, so a forge or mirror on a private network is out
  of reach. For an old Gitea or Forgejo server add a container pool or upgrade the server; Bitbucket on any other runtime needs `isolation: shared`.
- Prefer `kinhin help` and `kinhin config init` output over this page if they disagree.
- **Public repository?** Fork pull requests must not reach the fleet: follow `docs/open-source.md` (runner group
  without public repos, fork PRs routed to hosted runners, approval for external contributors). For such a fleet set
  `tart_softnet: true` and `runners_per_vm: 1`, keep `share_cache` and `repo_file` off, scope the account to
  `owner/name`, and never add a `host` route.

## Account entries

Account names use lowercase letters, digits, `-` and `_`. `github`, `gitea` and `forgejo` are the primary names.

```yaml
accounts:
  # GitHub: scope is owner/repo, or a bare org name
  - {name: github, forge: github, scope: "owner/repo"}
  # Gitea or Forgejo (forge: forgejo for Forgejo)
  - {name: gitea, forge: gitea, instance: "https://gitea.example.com", scope: "owner/name", labels: ["macos:host"]}
  # GitLab CE (16.0+). A job's tags must include every label.
  - {name: gitlab, forge: gitlab, instance: "https://gitlab.example.com", scope: "group/project", labels: ["macos"]}
```

Azure DevOps needs `forge: azuredevops`, `instance: "https://dev.azure.com/ORG"`, and the agent pool's name as `scope`.
To scale from zero its pool needs an offline placeholder agent, or Azure fails jobs at once:
<https://kinhin.dev/guide/forges/azuredevops#empty-pools>. Azure DevOps Server is untested.

Buildkite needs `forge: buildkite`, `scope: "org-slug/cluster"` (cluster name or UUID) and no `instance`. Its labels are agent tags,
default `["queue=kinhin"]`, and that queue must exist in the cluster as a self-hosted queue. It has run only on apple/container under `isolation: strict`: tell the user that other runtimes and `isolation: shared` are untested.

Bitbucket needs `forge: bitbucket`, `scope: "workspace/repo"` (or a workspace) and no `instance`. Set `min_runners: 1` and `max_runners: 2` or more, or Bitbucket fails
steps at once. Its labels allow lowercase letters, digits and dots only (`kinhin.docker`, not `kinhin-docker`).
Under `strict` it serves Tart VMs (macOS and Linux) and Apple containers: after adding the account run `kinhin setup repair host-agent`,
and give the steps no `image:`. Linux steps need a `linux` label on the image or pool and `runs-on: [self.hosted, linux.shell]`;
an Apple container pool must not have `docker: true` or widening `flags:`. Docker and host routes need `isolation: shared`: ask
the user first, because a job can then read its runner's credential. Tart under `shared` and the host runtime are untested.

Self-hosted Gitea, Forgejo and GitLab must use `https://` unless the host is loopback or the account sets
`allow_insecure_http: true`.

## Token scopes

| Forge | Token needs |
| --- | --- |
| GitHub | PAT with `repo` (org runner-admin for an org scope) |
| Gitea / Forgejo | Access token with runner-management rights |
| GitLab | `create_runner`, `manage_runner`, `read_api` or `api`; Maintainer on a project or Owner on a group |
| Buildkite | REST API access token with `read_agents`, `write_agents`, `read_builds`, `read_clusters`, `write_clusters` |
| Bitbucket | Repository or workspace access token: read repositories and pipelines, read and write runners |

`kinhin auth add NAME --<forge> --scope S` prints the exact requirements for that forge.

## How a job reaches the fleet

| Forge | Job targeting |
| --- | --- |
| GitHub, Gitea, Forgejo | `runs-on:` labels |
| GitLab | Runner tags |
| Buildkite | `agents:` tags, such as `queue: kinhin` |
| Bitbucket | `runs-on: [self.hosted, linux.shell]`, or `macos` for a macOS VM |

A job must request all of the account's labels (default `["self-hosted","macos","arm64"]`; on Buildkite, `["queue=kinhin"]`). A repo `.kinhin/config.yml` (or `.kinhin.yml`) is
only honored on GitHub, Gitea/Forgejo and GitLab.

## Capacity and VM settings

| Key | Default / notes |
| --- | --- |
| `min_runners` / `max_runners` | 0 / 2. `min_runners` is fleet-wide, counts busy runners and fills `runtimes.default` |
| `min_idle` | 0. Idle registered runners kept per pool or image: on `container:`, `docker:`, each `images:` entry; `image_min_idle` for `image:` |
| `job_resources` | off. `{enabled, max_cpus, max_memory_gb}`: jobs ask for their own size with `runs-on:` labels `kinhin-cpu-<n>` and `kinhin-memory-<n>gb`; a size that cannot be had waits, and `kinhin queue` says why |
| `container.docker` / `container.flags` | false / []. Docker inside each Apple container runner (re-bake with `kinhin image prepare --container`), pulling Docker Hub images through kinhin's cache container `registry-cache-kinhin`; `docker: { cache: false }` keeps Docker without the cache (on `container:` or a pool); `docker: { build_cache: true }` keeps each runner's /var/lib/docker in a volume between jobs (trusted pools only); `container.registry_cache_ttl_hours` (336, `0` = never expire) sets the cache's TTL; extra `container run` arguments, one list element each, never `--cpus`/`-c`, `--memory`/`-m`, `--name`, `--rm`, `--detach`/`-d`, `--platform`, `--arch`/`-a`, `--os`, `--help`/`-h`, `--version` or a bare `--` |
| `container.platform` | `linux/arm64`. `linux/amd64` runs x86_64 runners under Rosetta, registered with `x64` instead of `arm64`; also per pool. Re-bake with `kinhin image prepare --container` after changing it. With `docker: true`, builds go through the `kinhin` buildx builder (`BUILDX_BUILDER`), since dockerd's built-in builder fails under Rosetta |
| `container.pools` | none. Named Linux pools (`NAME: {image, labels, cpus, memory_gb, min_idle, docker, flags, max, platform, default}`; top-level `container:` keys are the defaults; `default: true` on one pool makes it the one that takes the jobs no pool's labels claim, else the fewest-labels pool does). A job goes to the pool whose labels it carries, `kinhin-container-NAME` targets one; pools share Apple container's CPU and RAM. Bake with `kinhin image prepare --container --pool NAME` or `--all` |
| `enabled` | true. On `container:`, a `container.pools` entry, `docker:` and `runtimes.tart.enabled`: false keeps the pool's settings but takes it out of routing and scheduling (running instances drain). The default runtime and runtimes a route names cannot be disabled (a pool marked `default: true` can) |
| `runners_per_vm` | 1 to 8, default 1. Packs several jobs into one VM; under `strict`, only into macOS Tart VMs. |
| `poll_interval` | 20 seconds, minimum 5 |
| `vm` | `cpu: 4`, `memory_gb: 8`, `ephemeral: true` |
| `reserve` | `cpu: 2`, `memory_gb: 4`, `disk_gb: 10` left for the host |
| `image` / `base_image` | `tahoe-base`, and a Tart image ref (optionally `@sha256:` pinned) or local VM name |
| `auto_resume` | false |
| `autostart` | true: a starting daemon starts the fleet |

Capacity is `min(max_runners, (cores - reserve.cpu)/vm.cpu, (RAM - reserve.memory_gb)/vm.memory_gb, free_disk/disk_per_vm)`.
`disk_per_vm` is 50 GB for Tart and 8 GB for container slots. macOS allows only two macOS VMs per Mac. `kinhin doctor`
prints the cap and which constraint binds.

## Runtimes and routes

Runtimes: `tart` (default), `appleContainer`, `docker`, `host`. Route precedence: workflow route, repo route,
`runs-on:` label, default.

```yaml
runtimes:
  default: tart
  budget: {tart: 0.6, appleContainer: 0.4}
  routes:
    - {pattern: "acme/api", runtime: appleContainer}
    - {pattern: "acme/scripts", runtime: host, consent: true}
```

Or use the CLI: `kinhin runtimes route add <pattern> <tart|appleContainer|docker|host> [--consent]`.

To move **one workflow** to a runtime (editing its `runs-on:` and reconciling the route automatically), use the
`kinhin-route-workflow` skill — it also decides *which* runtime fits the workflow.

Host mode runs jobs unisolated on the Mac. It needs `consent: true`, `default: host` is rejected, every account must be
scoped to one `owner/name`, it works for GitHub, Gitea and Forgejo only, and workflows opt in with
`runs-on: [kinhin-host]` after `kinhin setup repair host-agent`. Warn the user before suggesting it for untrusted code.

## Alerts

`alerts:` pushes a message to webhooks when a fleet problem is raised or clears. Off by default. `alerts.webhooks` is a
list of `{name, url, format, headers_keychain, min_severity, events, notify_on_resolve}`; `format` is `generic`, `slack`,
`discord` or `ntfy`, `url` is https (http only for localhost) and `events` picks from `disk`, `credentials`, `queue`,
`spawn-backoff`, `orphans`, `startup` (omit for all). `alerts.enabled: true` needs at least one webhook; the old single
`webhook:` still works as a webhook named `default`. Store a token with `kinhin alerts set-token NAME`, check it with
`kinhin alerts test [--webhook NAME]`. Details: [Alerts](https://github.com/RabinApps/kinhin/blob/main/docs/alerts.md).

## Common validation failures

- Old top-level `repo:`, `gitea:` or `forgejo:` key: move it under `accounts:`.
- `default: host` in `runtimes`: pick `tart`, `appleContainer` or `docker`.
- `http://` instance on a self-hosted forge: use `https://` or set `allow_insecure_http: true` deliberately.
- Image names starting with `kinhin-` or `orchard-` are reserved.

## More

- [Forge setup](https://github.com/RabinApps/kinhin/blob/main/docs/forges.md)
- [Runtimes](https://github.com/RabinApps/kinhin/blob/main/docs/runtimes.md)
- [Scaling](https://github.com/RabinApps/kinhin/blob/main/docs/scaling.md)
