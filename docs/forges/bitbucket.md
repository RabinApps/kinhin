# Bitbucket Cloud

How kinhin talks to Bitbucket Pipelines runners, and how that compares with Atlassian's published API spec.

[← Back to README](../../README.md) · [Forge reference index](README.md) · [Setup guide](../forges.md)

> **Supported.** The default, `isolation: strict`, serves macOS jobs in Tart VMs only ([how](#how-strict-runs-a-step)). Linux steps in fresh Tart VMs and Apple containers are built but not yet live-tested, so still refused; Docker and host routes need `isolation: shared` ([why](../isolation.md#forges-strict-refuses)). See [what has been tested](#what-has-been-tested).

## Overview

| | |
|---|---|
| Forge id | `bitbucket` |
| Hosting | Bitbucket Cloud only. The base is fixed at `https://api.bitbucket.org`; `instance` is unused. Bitbucket Data Center is not supported (not researched). |
| Scope | A workspace, or `workspace/repo`. |
| Source | `Sources/KinhinKit/Forges/Bitbucket/BitbucketClient.swift`, `BitbucketForge.swift`, `BitbucketModels.swift`, `BitbucketPipelinesFile.swift`; runner start-up in `Sources/KinhinKit/Images/RunnerBootstrap/RunnerBootstrap+Bitbucket.swift`, and under `strict` in `Sources/KinhinKit/Runtimes/OutsideRunner/` |
| Status | Supported: macOS Tart VMs under `isolation: strict`, the other runtimes with `isolation: shared`. Live-tested with `shared` on Docker and apple/container, and with `strict` on macOS Tart VMs. Linux steps in fresh Tart VMs and Apple containers are built but not yet live-tested; `strict` still refuses them. |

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
- Bitbucket never says which runner ran a step, so before replacing an idle instance kinhin reads the runner's own log, in the guest or, under `strict`, on the Mac (`BitbucketForge+GuestJobs.swift`). A runner that never had a step stays online while `min_runners` or `min_idle` needs it; the log also gives the step's times and result for telemetry. A log that cannot be read counts as a finished job.
- Each runner is created with labels `["self.hosted", "linux.shell" | "macos"] + account labels + pool labels`, de-duplicated case-insensitively; every other platform label is dropped, the default `linux` included, because Bitbucket refuses a runner with two ("Only one platform label must be provided", seen 2026-12-19) (`BitbucketForge.runnerLabels`). A step therefore asks for `linux.shell`, not `linux`.
- Every other label is spelled with lowercase letters, digits and dots only, which Bitbucket requires: `kinhin-docker` becomes `kinhin.docker` and `xcode=16` becomes `xcode.16` (`BitbucketForge.labelName`). Use that spelling in `runs-on`; kinhin turns it back into the pool's own label to route the step (`routingLabels`).
- The platform label is `linux.shell` when the pool's or account's labels carry `kinhin-container`, `kinhin-docker`, `linux` or `linux.shell`, otherwise `macos`. The guest OS is not known when the runners are created, so a **Tart Linux VM needs a `linux` label on its pool or image**: the registration script compares the guest with the label the runners were created with and, on a mismatch, fails with a message naming that label instead of idling under labels no step matches.
- If a create call returns no OAuth secret, or a later runner of the same call fails, the half-created runner records are deleted again; records left under the same name by an earlier crashed run are deleted first.
- The credential bundle `workspaceUUID|repoUUID|runnerUUID|clientId|secret` is stored as the runner token (`BitbucketForge.swift:172`). The agent starts with `--accountUuid --runnerUuid ...` (`RunnerBootstrap+Bitbucket.swift`), plus `--repositoryUuid` when the bundle carries one. The registration script waits 5 s and fails, with each dead runner's log tail, when a runner process has already exited.

- Under `isolation: strict` the runner is not started in the guest at all ([below](#how-strict-runs-a-step)).

## How strict runs a step

In a guest, the OAuth secret is in the runner's arguments, the runner takes further steps, and the runner API has no
ephemeral or one-step option. So under `isolation: strict` the runner and its credential stay on the Mac, and only the step
runs in a VM:

1. kinhin starts a helper process for each runner instance (`OutsideRunnerHelper`). The helper starts Atlassian's runner in a
   macOS sandbox and hands it the secret through a pipe, not as an argument.
2. The runner works in its `macos-tart` mode, which Atlassian does not document and could change. Its `tart` and `sshpass`
   calls go to the helper, which refuses anything it does not know and uses kinhin's image and size, whatever the runner asks
   for.
3. The helper clones a fresh macOS VM for the step, with `strict`'s usual network and a pinned SSH host key, and deletes it
   afterwards.
4. The runner's network goes through the helper. Its sandbox allows TCP to one loopback port, picked at random at each
   start, where the helper relays HTTPS `CONNECT` requests (`OutsideRunnerTunnel`). The relay forwards port 443 only,
   resolves each name itself, refuses it when any of its addresses is this Mac's, private, link-local, CGNAT or multicast
   (in IPv6 forms too), and connects to exactly the addresses it checked. It never reads what it passes on and logs only
   what it refuses, in the helper's log (`the runner's network relay refused …`). The runner is told with Java's proxy
   properties (`-Dhttps.proxyHost`), not `HTTPS_PROXY`, which it would pass on to each step. In runner 6.0.8 the OAuth,
   REST and media clients ask for those properties, and the websocket and the S3 client use them by default; at start-up
   its OAuth and websocket connections were seen to arrive at the relay. A sandbox rule cannot say "this Mac" on macOS 26,
   which is why it names a port ([what that leaves open](../isolation.md#how-strict-serves-bitbucket)).
5. Atlassian's runner clones the repository in a VM of its own, into a folder shared with the Mac. A macOS guest sometimes
   loses sight of a file that was just replaced there, which made about one clone in a few hundred fail with
   `unknown error occurred while reading the configuration files`. So the helper has the repository cloned on the VM's own
   disk and copied into the folder afterwards, which takes a few seconds per step.

The same helper serves a Linux step in a fresh Tart VM ([below](#linux-steps)) or a step in a fresh Apple container
([below](#apple-container-steps)) when that pairing is turned on; both are built but still refused until a live run passes.

### Set it up

1. Add the account, then install the Bitbucket runner and its JDK on the Mac: `kinhin setup repair host-agent`. It installs
   the Bitbucket runner only when the config has a Bitbucket account.
2. Install Tart and Softnet: `kinhin setup repair tart`.
3. Set `min_runners: 1` or more ([why](#keep-a-runner-online)).
4. In `bitbucket-pipelines.yml`, ask for `self.hosted`, `macos` and the pool's labels, and give the step no `image:`. With
   one, Bitbucket refuses the pipeline (`custom-image-not-supported`). The step runs in the pool's image.

```yaml
pipelines:
  default:
    - step:
        runs-on: [self.hosted, macos]
        script:
          - sw_vers
```

`kinhin doctor` says when the runner or its JDK is missing. If only the JDK is gone, delete the `bitbucket-runner` folder the
doctor names before you run the repair again, because the repair skips a runner that is already there.

### What is different

- **Each instance holds one of the Mac's two macOS VM slots all the time**, also between steps, when `tart list` shows no VM.
- **One step at a time.** `runners_per_vm` and warm VMs do not apply.
- **No live step output from the VM.** kinhin shows only what Bitbucket's own log has.
- **`kinhin cleanup` lists and removes these runners** with their VMs (`outsideRunners` in `--json`).

Docker and host routes are not served this way and need `isolation: shared`. Linux steps in fresh Tart VMs
([below](#linux-steps)) and in Apple containers ([below](#apple-container-steps)) are built but still refused until a
live run passes. [Isolation](../isolation.md#how-strict-serves-bitbucket) lists what this leaves open.

### The disk limit

Every folder a step shares with the Mac, and every folder Atlassian's runner can write to, is on a disk of the instance's
own (`OutsideRunnerVolume`): a sparse APFS disk image whose file takes at most `vm.disk_gb` of the Mac, or 50 GB if that is unset, which
the helper makes and mounts when it starts and deletes when it ends. The disk is 1/64 and 16 MB smaller than the limit,
because the image's own maps take room beyond its size (a full 300 MB disk's image measured 304 MB). A write past it fails with "No space left on device", in
the guest and in the runner alike, however fast the step writes and however soon it ends. Stopping or removing the
instance, `kinhin cleanup` included, detaches and deletes the disk too, also when the helper was killed. The
runner's sandbox can neither unmount it nor reach the image file.

A command of the step that fails while the disk is full gets one more line after its output:
`kinhin: the step's folders on this Mac are full: together they hold at most 50.0 GB (vm.disk_gb)`. A full disk does not
end the step by itself: the writes that did not fit have already failed.

The image takes only what was written. It does not give space back while it is mounted, so after a step has filled it, it
keeps that size until the runner stops, also when the files are deleted. Each instance can therefore hold up to
`vm.disk_gb` of the Mac's disk as long as it runs. The disk also counts what the runner keeps between steps, and it holds
as many files as fit; there is no separate limit on the number of files.

While a VM runs, the helper also looks every second (`OutsideRunnerDiskLimit`) at:

- **What the Mac has free.** The floor is the fleet's `reserve.disk_gb`, 10 GB by default. The disk takes its space as it
  is written, so several instances together can still fill the Mac. It does not matter what filled it, and `0` turns this
  check off.
- **Whether the disk is still mounted.** The folder it is mounted on is read-only while nothing is mounted there.

Past the floor, without the disk, or when either cannot be measured, the helper deletes the VM and empties the step's
folders. The step fails, and the helper's log (`helper.log` in the instance's directory) says why. The next step starts
with empty folders, but not while the Mac is short of space.

Measured on macOS 27.2.1 (2026-12-20). `dd` writing about 2 to 4 GB/s into a disk of 1, 2, 10 and 50 GB stopped with "No
space left on device", and the image then took 0.99, 1.98, 9.76 and 49.68 GB of the Mac's disk (GB as 2^30 bytes). In a
macOS 26 VM, a step that wrote 1.8 GB into its `build` folder of a 1 GB disk, then 3.2 GB from four writers at once, and
ended at once, grew the instance's directory by 1,049,628,672 bytes, less than the 1,073,741,824 of its limit
(`OutsideRunnerHostileLiveTests`). Making and mounting the disk took about 1.2 s when the runner starts, and detaching
and deleting it 0.2 to 0.9 s when it stops; a step pays for neither.

What the limit does not cover: the VM's own disk, which the step can fill as well, and the helper's and the runner's logs
in the instance's directory, which the helper keeps under 2 MB and 10 MB.

### Linux steps

kinhin can run a step in a fresh Linux Tart VM the same way, but **`strict` still refuses it**: it has not passed a live
run against Bitbucket yet. Until it has, a Linux Tart image is refused for a `strict` Bitbucket account, and the helper
refuses a step whose VM turns out to be Linux. A debug build turns it on with `KINHIN_OUTSIDE_LINUX_STEPS=1`, for the
live run (`BitbucketStrictLinuxTests` in the [end-to-end suite](../e2e-testing.md)); a release build ignores it. After
that run passes, `OutsideRunner.linuxStepsLiveTested` is set and this section changes.

How it works. The runner is the same, in the same `macos-tart` mode, created with the `linux.shell` label. In runner
6.0.8 that mode never asks which system the guest runs, and the runner tells Bitbucket nothing about its mode, only its
state and version, so Bitbucket sends it the steps its labels match. What the mode does assume of the guest, macOS has
by itself, and the helper gives a Linux VM once, before the step's first command, over the pinned SSH connection
(`OutsideRunnerLinuxGuest`):

- **The step's folders at `/Volumes/My Shared Files/<name>`**, where the runner's scripts look for them. The helper mounts
  Tart's one virtiofs share there.
- **zsh**, with which the runner runs every command (`/bin/zsh`, `source ~/.zprofile`), and which reads the step's
  variables from `/etc/zshenv`, where the runner writes them. Debian and Ubuntu's zsh reads `/etc/zsh/zshenv`, so the
  helper adds a line there that reads `/etc/zshenv`.
- **git and rsync**, for the clone and the build. When baking a Bitbucket Tart Linux VM, kinhin installs both tools and zsh.

A step whose image lacks one fails at once with a message naming it. The clone runs straight into the shared folder:
the disk image that works around a macOS guest's lost files ([above](#how-strict-runs-a-step)) is macOS's own. The rest
is as for macOS: a fresh VM per step, deleted afterwards, `strict`'s network, a pinned host key, the runner and its
credential on the Mac.

To set it up, give the Linux image (or its pool) a `linux` label and ask for `[self.hosted, linux.shell]` in
`bitbucket-pipelines.yml`. Once Linux steps are on, `strict` refuses an image only where its system and that label
disagree, because the runner would take steps meant for the other system.

Not known before the live run:

- Whether Bitbucket sends a `linux.shell` step to this mode with an image the mode can read. A macOS step came with the
  clone image `bitbucket-pipelines-tart-clone`, which kinhin ignores. The helper refuses an empty image name.
- Whether a Linux guest can write the step's folders: virtiofs shows a guest the Mac's owners and modes. The helper
  checks the `build` folder and fails the step if it cannot write it.

### Apple container steps

kinhin can run a step in a fresh Apple container instead of a Tart VM, behind its own gate: **`strict` still refuses it**
until a live Bitbucket run passes (`StepPairings.liveTested` does not list it). Until then `strict` refuses a Bitbucket
account on container pools, and the helper refuses to make a step's container. A debug build turns it on with
`KINHIN_OUTSIDE_CONTAINER_STEPS=1`, for the live run (`BitbucketStrictContainerTests` in the
[end-to-end suite](../e2e-testing.md)); a release build ignores it. After that run passes, add
`.bitbucketAppleContainer` to `StepPairings.liveTested` and this section changes.

How it works. It is the same outside runner and helper as above (`AtlassianTartFrontEnd` over a `StepEnvironment`), with
`AppleContainerStepEnvironment` in place of `TartStepEnvironment`:

- **One fresh container per step.** `tart clone`, `set`, `run`, `stop` and `delete` become a container of the instance's
  own name: created from the container pool's image at the pool's size and platform (no VM slot; it counts against the
  Apple container share), then deleted afterwards.
- **No SSH inside it.** `tart ip` answers a token from TEST-NET-1 (RFC 5737), such as `192.0.2.1`, that only the helper
  understands. `sshpass … ssh admin@<token> <command>` becomes `container exec -i <id> /bin/sh -s` with the command on
  stdin, and only for the token of this runner's own live container: no SSH server, host key or guest address.
- **The step's folders where the runner looks.** The folders it asks for (only `tmp`, `build`, `artifact`, `cache` and
  `ssh` are allowed) are bind mounts at `/Volumes/My Shared Files/<name>`. The path with spaces works as one `--volume`
  argument (checked by hand with `container` 1.7.1 on 2026-12-21). `tmp` is still a copy, the same share and inode checks
  apply, and the instance's disk image and disk watch still hold ([the disk limit](#the-disk-limit)).
- **Strict's container hardening.** A step gets `--cap-drop ALL` with strict's kept capabilities, its own strict network,
  the init-image firewall and kernel arguments (`LinuxContainerCLI`). The pool's `flags:` and Docker never reach it: the
  helper builds the runtime from the pool's image, size and platform alone, and `strict` refuses a pool with
  `docker: true` or widening flags ([why](../isolation.md#forges-strict-refuses)).
- **The same Linux guest preparation.** `OutsideRunnerLinuxGuest` runs once before the step over `container exec`: the
  bind mounts need nothing mounted, zsh reads `/etc/zshenv`, `~/.zprofile` exists, and git and rsync are present. The
  step image is the container pool's image. The default baked Linux image includes `zsh`, `git`, `rsync` and passwordless
  `sudo`; a custom base image must provide them or add them with the pool's `provision_script`, or the step fails before
  anything runs with a message naming what is missing. Give the pool (or the account) a `linux` label so the runner registers with `linux.shell`, and ask
  for `runs-on: [self.hosted, linux.shell]` with no `image:`.

Not known before the live run:

- Whether Atlassian's runner 6.0.8 expects anything of the guest that `container exec` does not give it. The helper maps
  the same requests and keeps the same checks as in the Tart path, but no real Bitbucket step has run through it yet.
- Whether the Linux guest preparation and a step pass `strict`'s capability drop, firewall and network inside an Apple
  container. The same container hardening is tested live for Apple container runners, not yet for steps.
- Whether the runner uses only the `tart` and `sshpass` requests kinhin accepts in this mode (`OutsideRunnerRequest`). A
  new call would fail closed, as in the Tart path.
- Whether the bind mounts, the `tmp` copy, the inode checks and the disk-limit watch behave as in a Tart VM with real
  concurrent steps.

### What does not work

Holding a step until its runner is disabled, as kinhin does for Azure DevOps, does not work here today. The public
OpenAPI lists `PUT /repositories/{workspace}/{repo_slug}/pipelines-config/runners/{runner_uuid}` with a `DISABLED` status
and a `state.cordoned` flag, but documents no request body, and a user ticket
([BCLOUD-24202](https://jira.atlassian.com/browse/BCLOUD-24202)) says `cordoned` is read-only; kinhin has not tested it.
The undocumented call Atlassian's autoscaler makes is reported broken
([BCLOUD-24144](https://jira.atlassian.com/browse/BCLOUD-24144)). The runner's own credential writes the same `state`, so
a job might undo it. Deleting the runner instead does not work either (tried on 2026-12-19). Deleted while the step was
being set up, the step ended with an error. Deleted while the script ran, Bitbucket refused the runner's credential from
then on (401), got none of the step's output and still showed the step as running 8 minutes later.

## Keep a runner online

Bitbucket fails a step at once when no online runner has all its labels; it only waits when a matching runner is online
but busy ([Atlassian's guide](https://support.atlassian.com/bitbucket-cloud/docs/configure-your-runner-in-bitbucket-pipelines-yml/)).
So kinhin cannot start from zero here: set `min_runners: 1` or more.

A runner that has worked stays online until its replacement is, then goes (`FleetEngine.awaitsReplacement`). That needs
room for one more instance for a moment: `max_runners` at least one above `min_runners`, and free capacity. Without room
the old one goes first and the gap returns (about 7 s with Docker on 2026-12-19, longer for a VM); Apple allows two macOS
VMs per Mac, so two busy ones leave none. If no replacement comes online within `vm_boot_timeout` plus two minutes, the
old runner goes anyway. Until it goes it can take another step: under `isolation: shared` in the same guest, under `strict`
in a fresh VM.

Under `strict`, `min_runners: 1` with `max_runners: 2` uses both of the Mac's macOS VM slots while a runner is replaced.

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

On 2026-12-20, under `isolation: strict` in macOS Tart VMs, with one repository, a repository access token and runner 6.0.8
([`BitbucketStrictTests`](../e2e-testing.md)):

- Two steps in a row, taken by the same runner, each ran in a fresh VM. Neither found a runner process there, and SSH on the Mac
  was closed to it.
- A failing step was reported failed, and the next one still ran.
- No VM was left afterwards, and the access token was not in kinhin's log.

That run was before the runner's network went through the relay (above): no step has run through it yet. The relay was
checked in a macOS 26.6.2 VM with a stand-in client (curl in the runner's sandbox reached `bitbucket.org`,
`api.bitbucket.org` and `auth.atlassian.com` through it, and was refused this Mac, the link-local metadata address and port
22, and any direct connection), and runner 6.0.8 was seen to send its OAuth and websocket connections to it at start-up.

That run had one runner at a time. `max_runners: 2` under `strict` has not been tried, and neither has a step that attacks the
helper.

Before that, Atlassian's runner was tried in its `macos-tart` mode without kinhin (2026-12-19, runner 6.0.8,
[`BitbucketTartRunnerTests`](../e2e-testing.md)): two steps of one runner each got a fresh VM, and the runner's secret was in
no file shared with them.

Not run: Tart (macOS and Linux VMs) under `isolation: shared`, the host runtime, and a workspace-wide account or token.
Linux steps under `strict` ([above](#linux-steps)) and Apple container steps under `strict`
([above](#apple-container-steps)) have been built and unit-tested, and checked offline against runner 6.0.8's scripts.
The Apple container mounts (including the path with spaces), `container exec` and `container delete` were checked by hand
with `container` 1.7.1 on 2026-12-21. Neither has run against Bitbucket.

## Still to verify against a live service

- That an unnamed step is matched to its entry in the YAML (named steps are compared with `name:`, unnamed ones by a heuristic).
- That `state.stage.name` carries `PAUSED` and `HALTED` as assumed.
- That the runner works inside Tart VMs (macOS and Linux, `isolation: shared`) and on the host runtime.
- That a 5 s start-up liveness window catches a bad credential without failing slow starts.
- That a workspace access token can list runners (otherwise the 403 fallback path applies).

## Verified

2026-10-01, against Atlassian's OpenAPI document (<https://dac-static.atlassian.com/cloud/bitbucket/swagger.v3.json>, runners, pipeline steps and their OAuth scopes). The runner HTML reference page could not be read, so field-level request and response bodies (`name`, `labels`, the returned OAuth credentials) were not re-checked.
