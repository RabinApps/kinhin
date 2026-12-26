# Runtimes & routing

Where jobs run (Tart VMs, apple/container microVMs, Docker containers, or directly on your Mac) and how one fleet routes
each job between them.

[← Back to README](../README.md)

> **Beta:** every runtime has run real jobs from Gitea, Forgejo and GitLab CE in the
> [end-to-end suite](e2e-testing.md): Tart macOS and Linux VMs, apple/container, Docker and host mode. GitHub has run on
> Tart macOS and apple/container.

| Runtime             | Runs                                                         | Isolation                                    |
| ------------------- | ------------------------------------------------------------ | -------------------------------------------- |
| **Tart**            | macOS jobs, or Linux jobs on a [Linux base](#tart-linux-vms) | One VM per runner (linked clone)             |
| **apple/container** | Linux jobs                                                   | One lightweight microVM per runner container |
| **Docker**          | Linux jobs ([Windows jobs](#windows-containers) on Windows)  | Containers in your provider's shared VM      |
| **Hyper-V**         | [Windows jobs](#hyper-v-vms) on a Windows PC                 | One VM per runner                            |
| **Host**            | Jobs on the Mac itself                                       | None. Opt-in, trusted repos only.            |

## Which runtimes each host has

| Runtime             | Mac (Apple Silicon) | Linux (arm64 or x86_64) |
| ------------------- | ------------------- | ----------------------- |
| **Tart**            | Yes                 | No                      |
| **apple/container** | Yes                 | No                      |
| **Docker**          | Yes                 | Yes                     |
| **Host**            | Yes                 | No                      |

Each runner is bound to the image its job resolved to: the base image, or a derived image for the project's
[toolchains](toolchains.md#per-project-toolchains). Neither Linux container runtime bakes toolchains; jobs install them
with [`kinhin-toolchain install`](toolchains.md#per-job-toolchains). Baked Linux container images (Apple container and
Docker) include `git`, `jq`, `sudo`, `unzip`, `zsh` and `rsync` next to the runner agents. The last two let the default
container image run Bitbucket Linux steps. Older container images need a re-bake (`kinhin image prepare --container`,
`--container --pool NAME` or `--docker`). Tart Linux VM images do not include `zsh` or `rsync` by default.

## macOS (Tart)

### Choosing the base image

`image prepare` clones a Cirrus Labs macOS image by default and bakes the runner agents into it. To start from another
published image (`macos-golden-gate-base`, `macos-tahoe-xcode`, …), set the top-level `base_image:` or pick one in the app's
macOS card, then press **Rebuild image…** in that card: a changed base image only takes effect once the image is rebuilt (the
Apple container and Docker rows have a **Build image…** button for their Linux images). `kinhin doctor` flags a reference that is neither a published image, a digest pin of one, nor a local VM, so a typo doesn't
surface as a failed clone mid-prepare.

`kinhin image prepare` automates a clone-boot-inject sequence and skips the download when tart or the image already
exists. By hand, the first two steps are `tart clone ghcr.io/cirruslabs/macos-tahoe-base:latest tahoe-base` and
`tart run tahoe-base`; the runner agent is then injected over SSH. Point `image:` at the result (`tahoe-base`).

### Multiple macOS images

Besides the main `image:`, you can keep extra named images, each baked on its own base, for example one on a Cirrus
`-xcode` image for jobs that need full Xcode (ready-made examples, including iOS simulators and an Android emulator,
are in [Runner image recipes](runner-images.md)):

```yaml
image: "tahoe-base"
images:
  - name: xcode
    base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
```

Build them with `kinhin image prepare --image xcode`, or `kinhin image prepare --all` to build `image:` and every
`images:` entry one after another (each bake is disk-heavy). A `--source` or `--target` names one image, so it cannot be
combined with `--all`; `--runner-version` pins the runner agents in every baked image. In the app, use **More images** in
the macOS card (**Advanced → Capacity**): each entry has its own base-image picker (including the Xcode images), a
status line, **Prepare** / **Rebuild…** and **Remove**, and **Add image** creates a new one. The block stays available
when tart's primary base image is a Linux one — a mixed macOS + Linux fleet is built from named images. Rebuilding an
image only discards the per-project images derived from that image.

Names must be letters, numbers, `.`, `_` or `-`, differ from `image:` and from each other, and must not start with
`kinhin-` or `orchard-`: those names are how kinhin recognises runner VMs, so it would clean them up. Removing an entry
leaves its prepared VM on disk (`tart delete <name>`).

#### Choosing the image per job

Give an entry `labels:` and a workflow picks it with `runs-on`, next to your usual labels:

```yaml
images:
  - name: xcode
    base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
    labels: [xcode]
```

```yaml
jobs:
  build:
    runs-on: [self-hosted, macos, arm64, xcode] # runs on the xcode image
```

An entry can also say how it follows its registry with `update:` (`off`, `notify`, `approve` or `auto`), overriding the
global `image_updates.mode`. See [Upgrading Xcode or macOS images](upgrading-xcode-macos-images.md#let-kinhin-follow-the-registry).

Jobs that ask for none of the extra labels run on `image:`. A runner cloned from an extra image registers with the fleet
labels plus the image's labels. Notes:

- Image labels must include at least one label that is not already in the fleet `labels:`, and two images cannot share
  the same labels. If a job requests the labels of several images, the one with the most labels wins.
- Prepare the image first. A job for an image that was never prepared cannot clone it and shows a clone error.
- A runner with extra labels can also pick up a plain job, because the forge only checks that a runner has every label
  the job asks for. Plain jobs are still counted against the main image.
- Label selection works for GitHub. Other forges register runners with the fleet labels only, so their jobs
  always run on `image:`.
- Per-project toolchain images (`projects:`) are derived from `image:` only, so a job routed to an extra image does not
  get one.
- Changing `images:` restarts the fleet's engine; running VMs are kept.
- `warm_pool` on an entry keeps booted VMs of that image ready, so its jobs skip the clone and boot. See
  [warm pool](scaling.md#warm-pool). Warm VMs are not registered, so the forge does not list them.
- `min_idle` on an entry keeps that many runners of the image registered and idle, so the forge always lists one for
  its labels (`image_min_idle:` does the same for the top-level `image:`). See
  [Idle runners per pool and image](scaling.md#idle-runners-per-pool-and-image), including how this shares Apple's
  limit of two macOS VMs. Every `min_idle` floor (this one, `image_min_idle`, `container.min_idle`, each pool's and
  `docker.min_idle`) applies on reload without restarting the engine.

```yaml
images:
  - name: xcode
    base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
    labels: [xcode]
    warm_pool: 1
```

For reproducible bakes, pin the image to a digest. A `:latest` tag can be republished at any time, and `kinhin doctor`
warns about mutable tags:

```bash
kinhin image digest ghcr.io/cirruslabs/macos-sequoia-base:latest
#   ghcr.io/cirruslabs/macos-sequoia-base:latest@sha256:…
#   pin it: base_image: "ghcr.io/cirruslabs/macos-sequoia-base:latest@sha256:…"
```

A pin never moves on its own: re-run `image digest` and re-prepare to update it.

A digest pin also passes `kinhin doctor` beyond the curated list — any digest-pinned `ghcr.io/cirruslabs/macos-*`
reference is accepted, because the pin names exact bits that serve every bake even when the tag itself is later retired
from the registry.

### Cancelling a build

A bake can take a long time, and you can stop it at any point: press **Ctrl-C** in `kinhin image prepare`, or the
**Cancel** button next to the busy line in the app (the macOS card, the setup wizard and the Toolchains tab's rebuild
all have one). The command exits with code 130.

Cancelling is safe by construction:

- The Tart and Docker bakes work in a temporary scratch VM or container named `kinhin-prepare-tmp-<timestamp>`. A
  cancelled bake stops it and deletes it, even when the cancel lands mid-download or mid-install. The Apple container
  bake has none: it is one `container build`, and cancelling stops the build and deletes its temporary build folder.
- The previous image is only replaced in the final commit (for Apple container, when the build succeeds), which
  cancellation cannot interrupt. A cancelled bake always leaves the image that was there before untouched — the app
  says so next to the busy line.

What is kept, on purpose: the downloaded base image in tart's registry cache (the expensive part — the next bake starts
from it), toolchain downloads written through the shared cache, and Docker's/container's own build cache (`container builder stop && container builder delete` empties the latter, and so does `kinhin image prepare --container --clean-builder` after a successful bake; the cache can reach about 100 GB for a 31 GB base). `kinhin
image prepare` also sweeps up `kinhin-prepare-tmp-*` VMs left by an earlier crashed bake before it starts, and
`kinhin cleanup --vms` lists and removes them as "image-build scratch VMs". It also removes leftover
[Bitbucket runners on this Mac](forges/bitbucket.md#how-strict-runs-a-step) with their VMs.

### Seeing and removing installed images

`kinhin image list` shows every image kinhin can find on this Mac, per runtime: the tart base image and any `images:`
entries (role, size), derived per-project images (size, last used), and the apple-container/Docker images. Each
runtime section opens with a count and total disk usage — image bloat at a glance — and the `--json` document carries
the same totals under `totalGB`, keyed by runtime. The diagnostics surface carries them too: `kinhin doctor --json`
reports the per-runtime totals under `imageTotalGB`, and plain `kinhin doctor` prints them as a single `images:` row.
It also
lists what is configured but not built yet, says why a runtime could not be listed, and marks the images runners are
using right now. A machine with a busy Docker daemon is the reason `--runtime` exists: it narrows the listing — and
the probes behind it — to one runtime, so only what you asked about is touched.

```bash
kinhin image list              # installed images, per runtime
kinhin image list --runtime docker       # just the Docker images (tart, container: same idea)
kinhin image list --json       # the same inventory as a document
kinhin image delete <name>     # report only: what would go, and how to re-bake it
kinhin image delete <name> --yes
kinhin image prune             # one pass: stale records + unused local images (report only)
kinhin image prune --yes
```

Deletion follows `kinhin cleanup`'s contract: without `--yes` nothing is touched, and an image that runners are using
is refused until you `kinhin stop` (a runner VM or a leftover bake scratch VM is refused outright — those belong to
`kinhin cleanup --vms`). Deleting a derived image also clears its index entry, and deleting a configured image means
`kinhin image prepare` again before the fleet can run from it.

`kinhin image prune` is the whole-machine sweep in one confirmed pass: it clears every stale derived-image record
(the index remembers an image tart no longer has) and deletes the local images nothing uses. It looks at every local
image of each runtime, not only the ones kinhin built. Configured images, every `base_image:`, anything a runner is
using, images any other container runs from (stopped ones too, whoever started them), and the images `isolation: strict`
needs (the firewall images at their current tags, Apple's init image) are never candidates — in-use images are listed as
kept and the rest of the sweep proceeds without them. The space estimate counts tart tags that link to one stored copy
once, and not at all while an image that stays holds that copy. A runtime whose images could not be listed is skipped and said so, never swept blind.

You don't have to remember that, though: when unused images are wasting disk, `kinhin doctor` says so — a `prune:` row
under its `images:` row with the count, the reclaimable space and the command, the app's Diagnostics tab shows the
same line, and `kinhin doctor --json` carries it under `imagePrune` (the selection is the prune plan's own, so the
doctor never offers a sweep the command would refuse).

### Isolating runner VMs from each other

By default Tart puts every VM on one shared network, so a job can reach other runner VMs and your LAN. If jobs can
include code you don't fully trust (fork PRs, outside contributors), turn on Softnet. `isolation: strict`, the default
when `isolation:` is unset (see [Isolation](isolation.md)), requires it for every Tart VM; with `shared` or
`none`, you choose:

```yaml
tart_softnet: true # boots runner VMs with `tart run --net-softnet`
```

The shared network can also get addresses that your local network has: macOS chooses them and does not always avoid those in use. While
a VM runs, the Mac then may not reach devices there. `tart_softnet: true` keeps VMs off that network; each then has one of
its own, with addresses picked at random.

With Softnet each VM can reach the internet but not its neighbours or your local network. It can still reach ports on this Mac
through its gateway. A `strict` VM cannot: kinhin adds Softnet rules that block the Mac and multicast, keeping DNS, DHCP
and the Mac's own connections. Those rules need a current Softnet (checked with 0.26.0); an older one does not boot the
VM, and `kinhin doctor` says to upgrade it. Softnet needs a one-time setup:

```bash
brew install openai/tools/softnet
sudo chown root "$(readlink -f "$(which softnet)")" && sudo chmod u+s "$(readlink -f "$(which softnet)")"
```

The second line makes Softnet run as root when Tart starts it, because Softnet needs root to filter each VM's network
traffic. It asks for your password once. [Installing Softnet](install.md#installing-softnet) explains the step in full.

Repeat the `chown`/`chmod` after `brew upgrade softnet`. (A passwordless-sudo rule for the resolved binary path also
works.) kinhin refuses to start with `tart_softnet: true` if `softnet` isn't installed, rather than silently using the
shared network. A `strict` VM likewise does not boot without it. Baked images also disable SSH password login; re-run `kinhin image prepare` to apply that to an existing
image.

### Pointing kinhin at a custom tart binary

`config.yaml` may name the exact tart binary kinhin runs — for a tart installed outside the usual directories, or
when several tarts coexist on one Mac:

```yaml
tart_path: "/opt/tart/bin/tart"
```

`tart_path:` is **authoritative for the whole app**: the CLI (`kinhin image prepare`, `kinhin toolchains`,
`kinhin cleanup`, the orphaned-VM scan in `kinhin status`), the daemon's fleet, `kinhin doctor`, the setup
checklist, and the app's probes (This Mac, Toolchains, Runtimes health) all run that exact binary — never a
different tart found on PATH.

- A configured path that is not executable reads as **not installed everywhere**, even when `which tart` finds one:
  the override is a decision, not a hint, and kinhin never falls back behind your back. The This Mac card says why
  — `not installed — tart_path: /opt/tart/bin/tart does not exist` — and `kinhin doctor` reports tart NOT FOUND
  until the path is fixed.
- Leave `tart_path:` unset and kinhin searches its fixed trusted directories first (`/opt/homebrew/bin`,
  `/usr/local/bin`, `/usr/bin`, …) and then `PATH`, so a writable directory a job or shell profile put early on
  `PATH` cannot shadow `tart`.
- Every tart action goes through the same binary — VM boots, `tart list`, the GB sizes in the Toolchains tab and
  `kinhin toolchains list-images` — so a probe and the action it describes can never disagree about which tart
  you have.

## Choosing a Linux runtime

Linux jobs can run three ways:

|                       | **apple/container** (recommended)   | **Docker**                               | **Tart Linux VM**                                  |
| --------------------- | ----------------------------------- | ---------------------------------------- | -------------------------------------------------- |
| One instance is       | A container in its own microVM      | A container in your provider's shared VM | A full Linux VM (linked clone)                     |
| Isolation             | Own kernel per container            | Shared kernel with every other slot      | Own kernel, disk and network                       |
| Density               | High                                | Highest (bounded by `max_slots`)         | Lowest (bounded by VM shapes)                      |
| Disk per instance     | 8 GB (`disk_gb` on `container:` or a pool) | 8 GB                                | 50 GB planning default (`disk_gb`); `vm.disk_gb` grows the real disk |
| amd64                 | Yes, under Rosetta (`platform`)     | Yes, emulated                            | No                                                 |
| Needs                 | The `container` CLI and its service | Docker Desktop, OrbStack or colima       | Tart, and Softnet under `strict`                   |
| Mixes with macOS jobs | Yes                                 | Yes                                      | Yes — a tart fleet can serve macOS and Linux VMs together when using named images with distinct labels |
| Best for              | The default for Linux CI            | Teams already running Docker             | Full control: your distro, system services, `sudo` |

- **Starting fresh?** Use **apple/container**: VM-grade isolation, no daemon, and it shares a fleet with macOS VMs.
  Install it with `kinhin setup repair container`.
- **Already run Docker Desktop, OrbStack or colima?** Use **Docker**.
- **Need a specific distro, kernel modules or long `sudo` provisioning?** Use a **Tart Linux VM**.

Container runners register with opt-in labels (`kinhin-container`, `kinhin-docker`), so a workflow can pick a pool with
`runs-on:` while the config routes the rest.

### apple/container

```yaml
container:
  image: "kinhin-ci-linux" # built by: kinhin image prepare --container --target kinhin-ci-linux
  base_image: "ubuntu:24.04" # optional: any Debian/Ubuntu-based image
  cpus: 4
  memory_gb: 8
  docker: true # optional: Docker inside each runner container (see below)
  flags: ["--shm-size", "2g"] # optional: extra `container run` arguments
  platform: "linux/arm64" # default; "linux/amd64" runs x86_64 under Rosetta (see below)
  provision_script: "~/kinhin/provision-linux.sh" # optional: run as root in each pool's image after the agents install
```

Need to build Android apps on a Linux pool? Bake the SDK and NDK into its image with a provision script; see
[Android SDK on Linux](toolchains.md#android-sdk-on-linux).

Install it with `kinhin setup repair container`, or by hand with `brew install container` and
`container system start --enable-kernel-install` (the flag installs the default Linux kernel; without it `container run`
fails). Then run `kinhin image prepare --container`. [Full install steps](install.md#installing-a-linux-runtime).
Keeping its data on an external volume? Use Apple's signed installer instead of Homebrew; see
[Keeping container data on an external volume](install.md#keeping-container-data-on-an-external-volume).
Once `container:` is configured, the setup checklist and `kinhin doctor` gain container rows with one-click fixes.
`kinhin runtimes` (or **Advanced → Routing**) shows the pool, its cap and its health.

Container runners register with the fleet `labels:` plus `kinhin-container` and any `container.labels:` — but **not**
with the fleet's `macos` label, because these guests run Linux: a macOS job would never finish there. Set
`fleet_labels: false` under `container:` to drop the inherited fleet labels entirely (replace-not-add): the pool then
registers with `kinhin-container` and `container.labels:` alone. `min_idle: N` under `container:` keeps `N` container
runners registered and idle, so one is always listed for these labels, even while another runs a job (see
[Idle runners per pool and image](scaling.md#idle-runners-per-pool-and-image)).

#### Docker inside container runners

Needs `isolation: shared`; `strict`, the default, refuses it. `docker: true` under `container:` gives every runner container its own Docker daemon, so jobs can run `docker run`,
`docker build` (with buildx), `docker compose`, published ports and networks. Each runner starts with every Linux
capability (`--cap-add ALL`), which dockerd needs for its iptables chains; before the runner registers, kinhin remounts
`/proc/sys` read-write (Apple container mounts it read-only, and dockerd writes `net.ipv4.ip_forward`), starts
`dockerd` in the background (log: `/var/log/dockerd.log` in the container) and waits up to 60 seconds for `docker info`
to answer. A runner whose daemon does not start fails registration with the end of that log. Jobs run as root, so no
`sudo` is needed. The daemon lives and dies with its runner container, so by default build cache is not shared between
jobs (see [Docker build cache](#docker-build-cache) to keep it); images pulled from Docker Hub come through kinhin's
[Docker Hub cache](#docker-hub-cache).

The image needs Docker: with `docker: true`, `kinhin image prepare --container` (and **Prepare** in the app) installs
`docker.io`, `iptables`, and `docker-buildx` and `docker-compose-v2` where the distribution has them, unless the base
image already has `dockerd`. Re-bake after turning it on. Every capability makes the container's root much closer to
root on its microVM; the microVM is still the isolation boundary, as without Docker.

##### Docker Hub cache

Every Docker runner starts with an empty Docker, so without help each job pulls its images (`services:` databases,
Docker actions, test images) from Docker Hub again, and every runner on the Mac counts against one IP's anonymous pull
limit. So with `docker: true`, kinhin runs a pull-through cache of Docker Hub and points each runner's dockerd at it:

- **The cache** is one Apple container, `registry-cache-kinhin`, running Docker's `registry:3` in proxy mode (1 vCPU,
  1 GB, entries kept 336 hours unless [`registry_cache_ttl_hours`](#expiry-and-broken-entries) says otherwise) with its
  data in `~/Library/Application Support/Kinhin/registry-cache/`. The first
  Docker runner that needs it starts it; a running cache is adopted as it is and a stopped one (after a reboot) is
  started again. It is not a runner: it takes no runner slot or capacity, recovery and the orphan sweep leave it
  alone, and `kinhin image prune` keeps `registry:3` while a pool uses the cache. Stop it with `container stop
  registry-cache-kinhin` and delete its data directory to empty it.
- **Each runner**: Apple container gives the cache a new address on every start and containers have no DNS names,
  so when a Docker runner registers, before dockerd starts, kinhin looks up the cache's current address, checks the
  runner can reach it (waiting up to 20 seconds for a cache that is still starting), and merges `"registry-mirrors":
  ["http://<address>:5000"]` into the image's `/etc/docker/daemon.json`. Every other setting in that file is kept;
  a mirror the image already lists is replaced.
- **If anything on that path fails** (the cache does not start, or takes more than 60 seconds to start because its
  first start may pull `registry:3`; the runner cannot reach it), the runner logs why and registers anyway, pulling
  straight from Docker Hub. A slow start goes on in the background for the next runners. An image whose daemon.json
  is not valid JSON is left as it is: dockerd fails on that file with or without the cache, and the runner does not
  register. The new daemon.json is written beside the old one and renamed over it, so a failed write leaves the image's
  file as it was. dockerd also falls back to Docker Hub by itself whenever the mirror stops answering.

It can be on by default, unlike the shared toolchain cache (`share_cache`), because jobs cannot write to it: a
pull-through cache only stores what Docker Hub serves, and Docker checks every layer against the digest it asked for,
so one job cannot plant an image for the next. The registry's debug port answers only inside its own container. Only Docker Hub images go through it; other registries (`ghcr.io`,
`quay.io`, …) are pulled directly. amd64 pools use it too (the cache stores every architecture an image has).

To keep Docker but skip the cache, give `docker:` a mapping: `docker: { cache: false }`, on `container:` or on one
pool. A pool that leaves `docker:` out inherits the section's whole value, cache setting included. `kinhin doctor`
shows whether the cache is running, its address, how much it holds, its TTL and whether its entries are intact.

###### Expiry and broken entries

`registry:3` forgets a cached layer or manifest once it is older than the proxy TTL, and asks Docker Hub again the next
time it is pulled. Set the TTL in hours with `registry_cache_ttl_hours:` under `container:` (one cache serves every
pool, so pools have no key of their own):

```yaml
container:
  docker: true
  registry_cache_ttl_hours: 0     # 0: nothing expires; default 336 (two weeks)
```

| TTL | Trade-off |
| --- | --- |
| `336` (default) | Tags such as `golang:1.25` move to new layers within two weeks; the data directory stays near the size of what jobs pulled recently. |
| longer (`720`, `2160`) | Fewer trips to Docker Hub and fewer expiries; a moved tag is still re-checked whenever its manifest expires. |
| `0` | Nothing expires: no expiry can break a pull, but the data directory only grows. Empty it by hand (stop the container, delete the directory) when it gets big. |

A running cache keeps the TTL it was started with: the new value applies when it next starts (`container stop
registry-cache-kinhin` with no job pulling; the next Docker runner starts it again, recreated with the new TTL, keeping
its data). `kinhin doctor` shows both while they differ.

When a layer expires, `registry:3` deletes the blob itself, but other repositories' links to the same blob (layers such
as the one-byte `4f4fb700…` are shared by many images) stay behind. A pull of one of those images then gets the layer
as an empty or cut-off response and fails with `unexpected EOF`. kinhin checks the data directory for such broken
entries (a link to a missing blob, an empty blob) before handing a runner the cache's address, at most every five
minutes, and deletes them, so the next pull fetches those layers from Docker Hub again. `kinhin doctor` reports the
cache as **UNHEALTHY** while it holds any, with examples; the next Docker runner repairs it.

##### Docker build cache

`docker: { build_cache: true }` (on `container:` or on one pool, off by default) keeps each Docker runner's Docker state
between jobs, so `docker build` reuses layers from earlier jobs and images are not pulled again:

```yaml
container:
  docker: { build_cache: true }       # with the Docker Hub cache: { cache: false, build_cache: true } turns that off
```

- **Volumes.** Each runner gets an Apple container volume of its own mounted at `/var/lib/docker` (dockerd's image
  store and BuildKit's cache), named `docker-cache-kinhin-<pool>-<n>` (`default` for a section without `pools:`). A
  runner takes the lowest-numbered volume of its pool that no container holds, so a pool has as many volumes as it has
  had runners at once. Volumes are created on first use as sparse ext4 disk images, 64 GB unless `build_cache_gb` says otherwise (dockerd's overlay2 needs a
  real file system, which a bind-mounted host directory is not) and take only the space dockerd writes. `container
  volume list` shows them; `container volume delete <name>` empties one while no runner holds it.
- **One writer per cache.** A volume belongs to one runner at a time (recorded as the container label
  `kinhin.docker-build-cache`), so two dockerds never share a data root or a BuildKit cache, which would corrupt it.
  Runners that run at the same time each warm their own volume.
- **Between jobs.** Before the runner registers, kinhin removes the containers, networks and volumes the last job left
  in dockerd (buildx's own builder state, `buildx_buildkit_*`, stays, so amd64 pools keep their build cache too), and
  prunes unused images and build cache once the volume is 80% full. Before a runner is deleted, kinhin stops its
  containers and dockerd so the volume is written out cleanly.
- **If anything fails** (the volumes cannot be listed or created), the runner logs why and starts with an empty
  Docker, as with the option off.

Like the shared toolchain cache (`share_cache`), this is a writable cache that later jobs trust: a job can leave an
image or a cache layer behind that a later job on the same pool then uses. Turn it on only for pools whose jobs you
trust alike, never on a pool that runs pull requests from forks. Apple container runners under `isolation: strict`, the
default, do not use the volume: set `isolation: shared` for pools that should ([Isolation](isolation.md)). Images baked into the runner image's own
`/var/lib/docker` are hidden by the volume.

#### The network under `strict`

A `strict` runner container (Apple `container`, or Docker on a Linux host) reaches public IPv4 addresses only: not this
machine, your LAN, a VPN or other containers, and it resolves names through public DNS. A self-hosted forge or a mirror
on a private address needs `isolation: shared`. kinhin builds the firewall image on first use (about 80 MB downloaded)
and needs Apple `container` 1.7 or later for it (checked with 1.7.1 only). Details and limits:
[Isolation](isolation.md#the-network-of-a-strict-container).

#### Extra `container run` flags

Under `strict`, the default, a flag that widens the container's access stops the pool from starting
([Isolation](isolation.md#what-strict-does-not-change)).

`flags:` under `container:` appends arguments to the `container run` that starts each runner container, after kinhin's
own flags and before the image. Give each flag and each value as its own list element (`["--shm-size", "2g", "--dns",
"1.1.1.1"]`, or `"--shm-size=2g"`); they are passed as arguments, never through a shell. The loader rejects the flags
kinhin sets itself, in any spelling (`--name`, `--rm`, `--detach`/`-d`, `--cpus`/`-c`, `--memory`/`-m`, `--platform`,
`--arch`/`-a` (both come from `platform`), `--os`, plus `--help` and `--version`), empty elements, and a first element
that is not a flag. Run `container run --help` for what the rest do.

#### x86_64 (amd64) container runners

`platform: "linux/amd64"` under `container:` (or on one pool) runs x86_64 runner containers: kinhin starts them with
`container run --platform linux/amd64`, and Apple container runs their code under Rosetta for Linux. `kinhin image
prepare --container` bakes the image as amd64 (a build on the amd64 base image, the x64 runner agents,
and the image tagged `linux/amd64`), so re-bake after changing `platform`, and give an amd64 pool an image of its own.
`--platform linux/amd64` on `kinhin image prepare --container` bakes for amd64 without changing the config.
If an amd64 container does not start on your Mac, install Rosetta with `softwareupdate --install-rosetta`.

An amd64 runner registers with `x64` in place of the fleet's `arm64` label, so `runs-on: [self-hosted, x64, linux]`
lands there and an `arm64` job never does. kinhin counts queued jobs that carry the fleet labels with `x64` in place of
`arm64` as demand, and a job that asks for `x64` goes to Apple container even when another runtime is the default.
Expect jobs to run slower than on arm64, and some software fails under Rosetta (JITs, certain Go/Java/.NET builds,
AVX-512). Prefer arm64 unless a job needs x86_64.

With `docker: true`, dockerd runs under Rosetta too, and its built-in builder cannot start a `RUN` step there
(`rosetta error: failed to open elf at -exec-root=/var/run/docker`: the network setup hook re-runs dockerd through
`/proc/<pid>/exe`, which is Rosetta). So once dockerd answers, kinhin creates a `docker-container` buildx builder
named `kinhin` (`default-load=true`, so built images land in the local store as usual) and selects it for every job
with `BUILDX_BUILDER=kinhin` in the runner's `.env` (and for login shells) and with a Docker context named `kinhin` on
the same local dockerd, which also reaches tools that run `docker build` with a cleaned environment. `docker build`
and `docker compose build` work unchanged; the first build on a runner also starts the builder's BuildKit container. A
job that switches back to the `default` builder hits the error again. The builder needs buildx 0.14 or later in the
image (Ubuntu 24.04's `docker-buildx` is 0.30; Debian 12 has none and Debian 13 has 0.13): without it the runner still
registers, and its log says builds will fail. `docker run`, `docker pull` and port mappings are unaffected.

#### Several container pools

`pools:` under `container:` splits Apple container into named pools, each with its own image, shape, labels, floor,
Docker, flags and platform. The keys at the top of `container:` are the defaults every pool inherits; a pool sets only what it
changes, plus an optional `max:` (at most that many of its runners at once) and `default: true` on the one that takes the
jobs no pool's labels claim:

```yaml
container:
  cpus: 2 # defaults for every pool
  memory_gb: 7
  docker: true
  pools:
    linux: { image: kinhin-ci-linux, labels: [linux], min_idle: 1, default: true } # takes the unclaimed jobs
    big:
      image: kinhin-ci-linux
      labels: [linux, big]
      cpus: 4
      memory_gb: 12
      flags: ["--shm-size", "2g"]
      max: 2
    linux-x64: { image: kinhin-ci-linux-x64, labels: [linux], platform: linux/amd64 }
```

- **Routing.** A job routed to Apple container (by a route, the `kinhin-container` label or the default runtime) lands
  in the pool whose labels it carries, the most specific one when several match, the same rule as
  [named Tart images](#choosing-the-image-per-job): `runs-on: [self-hosted, arm64, linux, big]` goes to `big`, `[...,
  linux]` to `linux`. A job no pool's labels claim goes to the **default pool**: the pool marked `default: true`, else
  the one with the fewest labels (a pool without labels catches everything else), then the first by name — mark the pool
  you mean when the fewest-labels choice is the wrong one. A pool that is `enabled: false` never takes them, by the mark
  or by the rule: the choice runs among the pools that take jobs, and the mark of an off pool waits until it is back on.
  Each pool's runners also register with `kinhin-container-<name>`, which targets that pool alone and routes the job to
  Apple container even without a route;
  `kinhin workflow route FILE appleContainer --pool NAME` adds it for you. A job that asks for `x64` or `arm64` only
  lands in a pool of that architecture (`[self-hosted, x64, linux]` goes to `linux-x64` above, `[self-hosted, arm64,
  linux]` to `linux`); when the default pool runs the other one, the same rule picks among the pools of the job's. No
  pool of that architecture: the job waits for one, since a runner of the other architecture cannot take it. On a
  [GitHub scale set](forges/github.md#scale-set-mode-in-kinhin), each pool gets its own set, `kinhin-container-<name>`.
- **Capacity.** The pools share Apple container's budget: its `runtimes.budget` share in a mixed fleet, else the Mac
  minus `reserve:`. A runner starts only if its pool's `cpus` and `memory_gb` fit in what the running containers (each
  at its own pool's size) leave of it, and the pool is under its `max:`. When the pool a job needs is full, kinhin does
  not start another pool's runner for it (that runner's labels could not take the job). A pool larger than the whole
  budget never starts: `kinhin doctor` and the log say so.
- **Floors.** Each pool's `min_idle` is its own (the top-level one is only their default), and an idle runner of one
  pool never counts for another's jobs (see [Idle runners per pool and image](scaling.md#idle-runners-per-pool-and-image)).
- **Images.** `kinhin image prepare --container --pool NAME` bakes one pool's image on its `base_image`;
  `--container --all` bakes every pool's image, each shared image once. A shared image gets Docker when any pool that
  runs it has `docker: true` (dockerd only starts in the pools that ask for it), and two pools sharing an image must
  name the same `base_image`, `platform` and `provision_script`. `kinhin image prune` keeps every pool's image. A pool whose image is not built yet is
  left out (logged once, and `kinhin doctor` says so): its jobs wait and its `min_idle` is skipped, instead of failed
  starts holding every pool back. kinhin rechecks the local images every minute, so a pool starts within a minute of
  its bake.
- **Restarts.** Each instance remembers its pool. One adopted without a record, or from a pool you since removed, runs
  as the default pool (`default: true`, else the fewest labels).
- **In the app.** **Advanced → Routing** has a **Container pools** group with a card per pool: its labels (with
  `kinhin-container-<name>`), CPUs and memory, `max:`, `min_idle`, Docker, image, whether that image is built (with
  the `kinhin image prepare --container --pool NAME` command when it is not) and which pool takes unmatched jobs —
  the marked one, or with no mark the one with the fewest labels, and the card says which of the two.
  **Default** on a card, and the checkbox in the pool sheet, sets the pool's `default:` mark and clears it again;
  marking one pool clears the mark on any other. A card whose pool is `enabled: false` shows **Off** and says that it
  takes no jobs (its `default:` mark, if it has one, waits until the pool is back on). **Add Container Pool…**, **Edit…** and **Remove** write
  `container.pools:`; in the sheet, a blank field leaves the key out so the pool inherits the `container:` value its
  placeholder shows, and **Run flags** takes one argument per line. The edit is validated like any config edit and
  rewrites only the `container:` section (comments inside it are
  not kept); a change to a pool's `min_idle` applies on reload, and any other change restarts the engine, which keeps the
  runners it has. The Fleet tab's instance rows and
  **Advanced → Containers** show the pool each container runner belongs to.

Pool names are lowercase letters, digits and inner `-`, up to 32 characters (they end up in a label). The loader also
rejects two pools with the same labels and platform, two pools marked `default: true`, a `max:` below the pool's
`min_idle`, a `platform` other than `linux/arm64` or `linux/amd64`, and each pool's `flags` by the rules above. There is no `container.default_pool:` key: the mark sits on the pool, so it cannot
dangle, and the loader refuses the key as unknown. Without `pools:`, the `container:` section is one pool and behaves
exactly as before.

### Docker

```yaml
docker:
  image: "ghcr.io/acme/kinhin-ci-linux" # built by: kinhin image prepare --docker --target <name>
  base_image: "ubuntu:24.04" # optional: any Debian/Ubuntu-based image
  cpus: 2
  memory_gb: 4
  max_slots: 8 # hard cap on concurrent container slots
  platform: "linux/arm64" # default; "linux/amd64" runs under emulation
  provision_script: "~/kinhin/provision-linux.sh" # optional: run as root in the image after the agents install
  disk_gb: 50 # optional: the step folders' disk of a strict Bitbucket runner on a Linux host
```

`disk_gb` sizes only the disk of a Bitbucket runner that `strict` keeps on a Linux host, outside its Docker steps
([Docker steps on a Linux host](forges/bitbucket.md#docker-steps-on-a-linux-host)). It must be at least 1.

On a Mac this runtime needs `isolation: shared` (or `none`): `strict`, the default, refuses it there, because every container
shares your Docker provider's one Linux VM. On a Linux host `strict` accepts it.

Install a provider with `kinhin setup repair docker` (Docker Desktop by default; `--method orbstack` or `--method colima`
for the others), see [Installing a Linux runtime](install.md#installing-a-linux-runtime). kinhin never starts or configures
your Docker provider; it only runs containers in it. Run `kinhin image prepare --docker` to bake the agents. Docker slots register with `kinhin-docker`, so jobs opt in with
`runs-on: [kinhin-docker]`. They also inherit the fleet `labels:` minus `macos` (Linux guests); `fleet_labels: false`
trims the pool to `kinhin-docker` (plus the architecture label) alone. `min_idle: N` under `docker:` keeps `N` slots
registered and idle (at most `max_slots`; see [Idle runners per pool and image](scaling.md#idle-runners-per-pool-and-image)).

Prefer a CI-built image? Write a Dockerfile that installs the GitHub Actions runner at `/opt/actions-runner` (with an
executable `config.sh`) and the Gitea runner at `/opt/gitea-runner/gitea-runner`, push it, and set `docker.image:`. Bake
any toolchains into it yourself; kinhin bakes none for Docker.

**amd64 runs under emulation** (Rosetta if enabled in Docker Desktop, otherwise QEMU). Expect slower jobs, and some
software (JITs, certain Go/Java/.NET builds) fails under emulation. Prefer arm64 unless a job needs x86_64. amd64 slots
register with an `x64` label instead of `arm64`, and you must rebuild the image after changing `platform`.

#### Windows containers

> Only in the Rust engine, which is not released, and new there. A container and GitHub's runner start on Windows
> Server in our tests, but no real job has run yet, and nobody has tried Windows 10 or 11.

On a Windows host, `platform: "windows/amd64"` runs jobs in Windows containers instead of Linux ones:

```yaml
isolation: shared # strict refuses Windows containers
docker:
  image: "mcr.microsoft.com/windows/servercore:ltsc2022"
  platform: "windows/amd64"
  cpus: 4
  memory_gb: 8
```

You need Windows with Hyper-V, and a Docker that runs Windows containers. In Docker Desktop, choose **Switch to Windows
containers** in its menu. One Docker runs one kind of container at a time, so a fleet has Linux or Windows ones.

- **Isolation.** Every container runs with Hyper-V isolation (`docker run --isolation hyperv`): a small VM with a kernel of
  its own. kinhin has no firewall for Windows containers yet, so a job can reach the PC's network. That is why `strict`
  refuses them.
- **Forge.** GitHub only, with one runner in each container. Other forges, `runners_per_vm` above 1 and `runner_sandbox` are
  refused by name.
- **Labels.** The runners have `windows`, `x64` and `kinhin-docker`, and the fleet `labels:` without `macos`, `linux` and
  `arm64`. A job opts in with `runs-on: [self-hosted, windows, x64]` or `runs-on: [kinhin-docker]`.
- **Image.** It needs Windows PowerShell, so Server Core or Server, not Nano Server. kinhin builds no Windows images:
  `base_image`, `provision_script`, `toolchains`, `runtime_sandbox` and `kinhin image prepare --docker` are refused. Run
  `docker pull` for the image before the first job, because it has several GB.
- **Tasks and benchmarks** run in Linux containers, so they are refused in Docker here.

If the image has no GitHub runner in `C:\actions-runner`, each container downloads the newest one and compares its SHA-256
with the one GitHub publishes. That costs time for every job, and GitHub answers only 60 such questions an hour for each IP
address. An image of your own saves both, and is the place for the tools that your jobs need, such as Git:

```dockerfile
# escape=`
FROM mcr.microsoft.com/windows/servercore:ltsc2022
SHELL ["powershell", "-NoProfile", "-Command", "$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue';"]
# Both are in the notes of the release: https://github.com/actions/runner/releases
ARG RUNNER_VERSION
ARG RUNNER_SHA256
RUN $url = 'https://github.com/actions/runner/releases/download/v{0}/actions-runner-win-x64-{0}.zip' -f $env:RUNNER_VERSION; `
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile C:\runner.zip; `
    if ((Get-FileHash C:\runner.zip).Hash -ne $env:RUNNER_SHA256) { throw 'wrong checksum' }; `
    Expand-Archive C:\runner.zip C:\actions-runner; `
    Remove-Item C:\runner.zip
```

Build it again at least once a month: GitHub refuses runners that are too old.

#### Hyper-V VMs

> Only in the Rust engine, which is not released, and new there. Hyper-V makes and removes the VMs in our tests, but
> nobody has run one with a Windows in it yet, nor a job.

On a Windows PC, a `hyperv:` section runs each job in a VM of its own, with a full Windows. The VM stores only what
differs from a base disk, and is removed with the job:

```yaml
isolation: shared # strict refuses Hyper-V VMs
hyperv:
  image: 'C:\VMs\windows.vhdx' # the base disk
  user: kinhin # who scripts and jobs run as in the VM
  switch: Default Switch
  cpus: 4
  memory_gb: 8
  max_slots: 2
```

You need an x64 PC with Windows 10 or 11 Pro, Enterprise or Education, or with Windows Server, and Hyper-V turned on with
its management tools. Add the user that runs kinhin to the group **Hyper-V Administrators**, then sign out and in again.
Windows Server has no **Default Switch**: make a switch and name it in `switch`.

- **Base disk.** kinhin makes one from an installer of Windows for x64, which you download from Microsoft. Run this in an
  elevated terminal; it takes about half an hour:

  ```powershell
  kinhin image prepare --hyperv --windows-iso C:\ISO\windows.iso --edition "Windows 11 Pro" --target C:\VMs\windows.vhdx
  ```

  Without `--edition` it lists the editions that the installer has. The disk gets the administrator `user`, GitHub's runner,
  and what your `--provision-script` installs, such as Git. It cannot be changed afterwards: make a new one under another
  name, and name it in the config. GitHub refuses runners that are older than about a month, so make a new disk as often.
- **Your own disk.** Any `.vhdx` of a generation 2 VM with Windows works, if it has an administrator with a password. Shut the
  VM down and change the disk no more. Without GitHub's runner in `C:\actions-runner`, each VM downloads the newest one.
- **Password.** `image prepare` makes one and stores it with your tokens. For your own disk, store the one of `user` with
  `kinhin auth set --hyperv`. It never goes into the config file. The fleet does not start without it.
- **License.** Windows in a VM needs a license of its own. kinhin neither comes with Windows nor activates it.
- **Isolation.** A job shares no kernel with the PC, but it can reach the PC's network. That is why `strict` refuses these
  VMs.
- **Forge.** GitHub only, with one runner in each VM. Other forges, `runners_per_vm` above 1 and `runner_sandbox` are
  refused by name.
- **Labels.** The runners have `windows`, `x64` and `kinhin-hyperv`, and the fleet `labels:` without `macos`, `linux` and
  `arm64`. `fleet_labels: false` leaves those of the fleet out. A job opts in with `runs-on: [kinhin-hyperv]`.
- **With Docker.** Jobs go to Docker when the config has both. A [route](#per-repo-and-per-workflow-routing) to `hyperV` or
  `runtimes.default: hyperV` changes that.
- **Size.** All the memory of a VM is taken while it runs, so kinhin never starts more than fit, whatever `max_slots` says.
  `min_idle` keeps VMs ready for the next job.

### Start at login

kinhin does not start either container runtime, so after a reboot Linux jobs queue until it is running again. Set
it to start at login. On a headless Mac, also turn on automatic login (see
[Keep it running unattended](rented-mac.md#keep-it-running-unattended)), because both need a login session.

**apple/container.** `container system start` launches the API server as a launch agent, but it registers that
agent from a plist in the container app data directory, not from `~/Library/LaunchAgents`, so nothing starts it at
the next login. Add your own LaunchAgent. Use the path from `which container` (Homebrew on Apple silicon puts it at
`/opt/homebrew/bin/container`):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>local.container-system-start</string>
    <key>ProgramArguments</key>
    <array>
        <string>/opt/homebrew/bin/container</string>
        <string>system</string>
        <string>start</string>
        <string>--disable-kernel-install</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
```

Save it as `~/Library/LaunchAgents/local.container-system-start.plist`. The `--disable-kernel-install` flag stops the
command from prompting at login, so install the kernel first by running `container system start --enable-kernel-install`
once by hand. To test, log out and back in, then run `container system status`. To remove it, run
`launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/local.container-system-start.plist` and delete the file.

**Docker.** Use the start-at-login setting of your provider:

- **Docker Desktop:** Settings → General → turn on **Start Docker Desktop when you sign in to your computer**
  (off by default).
- **colima:** `brew services start colima` runs colima as a service that starts at login (see the
  [colima FAQ](https://github.com/abiosoft/colima/blob/main/docs/FAQ.md)).
- **OrbStack:** see the [OrbStack documentation](https://docs.orbstack.dev) for its start-at-login setting.

### Tart Linux VMs

Choose **Tart (Linux VM)** under **This Mac → Linux jobs** in the app, or point `base_image:` at a Linux VM. A tart
fleet can serve macOS and Linux VMs at the same time when you use named images with distinct labels — each VM clones
from its own image and advertises only the labels that image is configured with. To make a Linux base VM:

```bash
# from a published image (pick from the menu, or pass --from <ref>)
kinhin image prepare --linux --target <name> --from
# or from an install ISO: creates a bare VM; you install the OS by hand in its window
kinhin image prepare --linux --target <name> --iso <arm64.iso>
# then bake the runner agents into it
kinhin image prepare --source <name> [--target <runner-image>]
```

Guests need an apt-based distro with passwordless `sudo` (the published Cirrus Labs images have both). macOS-only
toolchain entries (Homebrew, CocoaPods) are skipped on Linux guests.

#### Mixing macOS and Linux Tart VMs in one fleet

Give each named image its own distinct labels so jobs select the right OS. A Linux-named image's runners strip the
fleet's `macos` label automatically, so they will not attract macOS jobs:

```yaml
image: "tahoe-base"
labels: [self-hosted, macos, arm64]
images:
  - name: xcode
    base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
    labels: [xcode]
  - name: linux
    base_image: "ghcr.io/cirruslabs/ubuntu:latest"
    labels: [linux]
```

Jobs that ask for `[self-hosted, macos, arm64]` run on `image:` (macOS VMs); jobs that ask for `[self-hosted, linux]`
run on the `linux` image (Linux VMs). The fleet `labels:` may still include `macos` — you do not need to remove it.

Runners of the top-level `image:` itself can carry labels too: set top-level `image_labels:`. That is how a Linux
default base answers a label:

```yaml
image: "tahoe-base"
base_image: "ghcr.io/cirruslabs/ubuntu:latest"
labels: [self-hosted, macos, arm64]
image_labels: [linux]
```

A Linux default — whether from `base_image:` or a named image — strips the fleet's `macos` automatically, so macOS
jobs stay on macOS runners. `image_labels:` follows the same rules as a named entry's `labels:` (at least one label
outside the fleet `labels:`, and no label set shared with a named entry); the top-level `warm_pool:` keeps covering
these runners.

## Instance size

Show or change the CPUs and memory each instance gets:

```bash
kinhin runtimes size
kinhin runtimes size tart --cpu 6 --memory 12
kinhin runtimes size docker --cpu 4 --memory 8
kinhin runtimes size appleContainer --pool big --cpu 8 --memory 16
```

These write `vm.cpu` / `vm.memory_gb`, `docker.cpus` / `docker.memory_gb`, `container.cpus` / `container.memory_gb` or
the pool's own keys. With named pools, `appleContainer` needs `--pool`. Running instances keep their size; new ones use the new one, and an idle warm VM of the old size
is replaced (one started before beta 9 has no recorded size, so it stays until it expires).
Tart VM disks are set with `vm.disk_gb`. It grows each VM's virtual disk with `tart set --disk-size` when a clone is created and when a stopped VM is recovered. Tart cannot shrink a disk, so a larger disk is left alone. Running and warm VMs keep their size until they are recycled.

```yaml
vm:
  disk_gb: 120
```

Top-level `disk_gb` is only the disk kinhin expects a new instance to use. It resizes nothing. When `disk_gb` is unset, `vm.disk_gb` sets that planning footprint too.

### Container disk planning

An Apple container's root filesystem is not capped: it reports a large sparse disk, and the real limit is the host volume holding `container_app_root`. So `disk_gb` on `container:` or on a pool sizes nothing. It changes how many containers the scaler plans to start. Precedence: the top-level `disk_gb` wins; otherwise a pool's own `disk_gb` (or, with no pool named, the largest enabled pool's); otherwise 8 GB.

```yaml
container:
  image: kinhin-ci-linux
  pools:
    linux: { labels: [linux] }                 # plans 8 GB per runner
    big: { labels: [linux, big], disk_gb: 40 } # plans 40 GB per runner
```

### Build cache size

Each Docker build cache volume is 64 GB (sparse) unless `build_cache_gb` says otherwise:

```yaml
container:
  docker: { build_cache: true, build_cache_gb: 128 }
```

The size applies to volumes created afterwards. To resize one, delete it (`container volume delete <name>`) while no
runner holds it. It is created again, empty and at the new size, when a runner next needs it; a runner takes the
lowest-numbered free volume of its pool, which may be another one.

## How usage is measured

The app and `kinhin status` show live CPU and RAM per instance (see
[Live CPU and RAM usage](app.md#live-cpu-and-ram-usage)):

| Runtime              | Source                                   | CPU                                        | RAM                             |
| -------------------- | ---------------------------------------- | ------------------------------------------ | ------------------------------- |
| **Tart** (macOS, Linux VMs) | `ps` on the VM's `tart run` process | Percent of one core, from the change in CPU time between samples (can exceed 100%) | Memory used inside the guest or, when that cannot be read, resident memory of that process. Against the configured `vm.memory_gb` |
| **Docker**           | `docker stats --no-stream`               | Percent of one core                        | Used / limit                    |
| **apple/container**  | `container stats`                        | Not shown (the CLI only exposes a cumulative counter) | Used / limit         |

For tart, CPU is the host's view of the VM process. CPU appears from the second sample. Samples are cached for about 2 seconds, so several readers (the app, the CLI) share one stats command. Only
active instances are measured.

## Per-repo and per-workflow routing

One fleet can mix runtimes. Add a `runtimes:` section to route by repo, and override per workflow with labels:

```yaml
runtimes:
  default: tart # repos with no route
  budget: { tart: 0.6, appleContainer: 0.4 } # host-budget split; can never overcommit
  routes:
    - pattern: "acme/ios-app" # whole repo → Tart VMs
      runtime: tart
    - pattern: "acme/api" # whole repo → Linux containers
      runtime: appleContainer
    - pattern: "acme/web@Nightly" # one workflow → containers
      runtime: appleContainer
```

```mermaid
flowchart TB
    %% kinhin: view=flat title="How kinhin picks the pool for a job"
    job["Queued job"] --> workflow{"Workflow route?"}
    workflow -- no --> repo{"Repo route?"}
    repo -- no --> label{"Pool label in runs-on?"}
    label -- no --> fallback["The default pool"]
    workflow -- yes --> match["The pool it names"]
    repo -- yes --> match
    label -- yes --> match
    %% kinhin: job role=forge icon=queue
    %% kinhin: workflow role=neutral
    %% kinhin: repo role=neutral
    %% kinhin: label role=neutral
    %% kinhin: match role=kinhin icon=check
    %% kinhin: fallback role=host icon=box
```

Two kinds of job differ. A GitHub scale-set job goes to the pool its scale set belongs to, whatever the routes say. A job
that asks for `x64` and reaches the end goes to a pool with x64 runners if the default pool has none. With `placement:` on,
[general names](scaling.md#general-names-run-a-job-wherever-there-is-room) such as `kinhin` are turned into one pool first.

Precedence: **workflow route → repo route → `runs-on:` label → default**. Capacity is split by the `budget` weights —
each runtime gets its share of the host's CPU cores and of its RAM, and may only run what both allow, counted at that
runtime's own slot shape (a small Docker slot is not charged as a Tart VM). The fleet's capacity cap is the sum of those
counts, and `kinhin status` shows the result. If a split would leave a configured route with zero capacity, the app warns you
before you can save it.

Manage routes in **Advanced → Routing** (pools with a live health chip, the named
[container pools](#several-container-pools), routes, the default pool, and labels) or with
`kinhin runtimes route add|remove`. The capacity split lives in **Advanced → Capacity**: a budget slider per runtime —
drag it or type a percent, and lock a pool to keep its share fixed while the others rebalance. `kinhin runtimes` prints the same summary. Changes edit only the relevant
part of `config.yaml`, must pass full validation, and reach a running fleet without a restart.

### Borrow idle share

kinhin starts as many containers of one image as there are queued jobs and room for. In a mixed fleet the room is
each runtime's share, even while another share sits idle. `borrow_idle` lets Apple container and Docker use it:

```yaml
max_runners: 8 # counts VMs and containers; the default of 2 would leave nothing to borrow
runtimes:
  default: tart
  budget: { appleContainer: 0.4 }
  borrow_idle: true # default false
```

- A runtime keeps its running and warm instances and, up to its share, room for its queued jobs and `min_idle`
  floors. Only what is left over is borrowed. Tart never borrows.
- Nothing is stopped to give room back. A job that arrives after its room was borrowed waits for a runner to finish.
- Every start, Tart included, must fit in what the Mac has left after the reserve. A warm VM no job claims is removed
  when its room is needed.
- `max_runners`, the capacity cap (the sum of each runtime's own count at its own slot shape; see
  [Capacity](scaling.md#capacity)), a container pool's `max:`, `docker.max_slots` and free disk still apply.
- `kinhin status` keeps showing the shares, so more containers than the share is expected.
- A fleet with one runtime has no shares, so the setting does nothing there.

## Turning a pool off

Every pool can be turned off, so you can keep its settings without it taking jobs. In **Advanced → Routing** each
runtime card has a switch; a container pool is turned off in `config.yaml` with `enabled: false` on `container:` (or on
one entry of `container.pools`), and its card says **Off** until it is back on. The same key sits on `docker:`, and
`runtimes.tart.enabled: false` turns Tart off:

```yaml
docker:
  image: kinhin-ci-linux
  enabled: false # kept, but off
runtimes:
  default: tart
  tart:
    enabled: true
```

A disabled pool is out of routing: its labels are no longer served or counted as demand, no GitHub scale set listens
for it, it spawns nothing (no `min_idle` or `warm_pool` floor either), its budget share falls to the default pool,
and it disappears from the Fleet page once its last instance is gone. Instances already running **drain**: they
finish their current job and are not replaced. Turning the pool back on restores it exactly as it was.

The default pool, a pool a route names, and the last enabled pool cannot be turned off (the config would not load and
the switch is disabled). A budget share on a disabled pool is ignored, so you do not need to edit Capacity first.

## Route one workflow with the CLI

`kinhin workflow route` moves a single workflow's jobs to a runtime without hand-editing YAML:

```bash
kinhin workflow route ".github/workflows/deploy.yml" appleContainer  # or just the workflow name: "Deploy"
kinhin workflow route ci.yml docker --job build # one job
kinhin workflow route ci.yml tart --dry-run --json # plan only, machine-readable
```

It:

- rewrites each job's `runs-on:` **comment-preservingly** — appending the pool's marker (`kinhin-container`,
  `kinhin-docker`, `kinhin-host`, and `kinhin-container-<name>` with `--pool NAME` for a
  [named container pool](#several-container-pools)), replacing GitHub-hosted labels the fleet's runners can never
  satisfy with the target pool's exact labels, and stripping stale markers when targeting tart (tart is markerless);
- **reconciles the config route only when precedence requires it** — a repo route that outranks the marker, or a
  markerless target off the default — through the same validated editor `runtimes route add` uses; a running
  daemon reloads it live;
- refuses what it can't safely edit (<code v-pre>${{ … }}</code> expressions, `{group:, labels:}` mappings, reusable-workflow jobs)
  and points at `kinhin runtimes route add <owner/repo>@<Workflow> <runtime>` for those;
- refuses a runtime whose pool isn't configured, printing its setup commands and [the comparison above](#choosing-a-linux-runtime).

`--consent` is required for `host`, and `kinhin runtimes --json` reports the per-runtime `availability` sweep
(`ready` / `missing:<tool>` / `broken:<reason>`), so scripts can pick a runtime this Mac can actually run.

### Route a workflow with kinhin in Rust

The [early version in Rust](plans/rust-flutter/README.md) has the same command, options, texts and exit codes. What differs:

- It finds a job however the file is written: with other indentation, in braces, with a comment after `jobs:` or with the line ends of Windows. It changes the value of `runs-on:` and nothing
  else, and keeps the line ends. A job whose `runs-on:` comes from an alias or has an anchor is skipped.
- It writes only when the new file says the same as the old one except for those labels. A file that a link leads out of the repository to is refused, and so is one that changed meanwhile.
- `host` gets a route whenever there is none, because its runners are only there with one.
- Labels that lead to a named image or container pool are kept, not only those of the default one.
- For `tart` it removes only the markers of kinhin, not every label that begins with `kinhin-`, and never leaves an empty list.
- Routes are compared without a look at the case, as when a job is routed. With `--job` it says that a route is about every job of the workflow.
- A workflow name of 200 characters or more gets no route.
- With `--json` nothing follows the document on standard output. A daemon that does not take the new route is a warning on standard error.
- On Linux and Windows `tart` and `appleContainer` are refused: they need a Mac.

## Windows (not available as a local runtime on Mac)

Windows CI jobs cannot run locally on a Mac through kinhin's container runtimes, and **Windows containers are not an option on macOS at all**.

- **`microsoft/windows` / `mcr.microsoft.com/windows` are Windows Server containers.** They share the Windows NT kernel with the host and need a Windows host kernel (and, for process isolation, a matching host build). Docker Desktop on macOS runs a Linux VM and has no Windows container mode, so it cannot pull or run these images. There is no way to switch Docker Desktop on a Mac into Windows-container mode.
- **"Windows in a container" projects (e.g. `dockur/windows`) are not Windows containers.** They are full VMs (QEMU/KVM) packaged to run inside a Linux Docker container, using `/dev/kvm` from the Linux host. Docker Desktop on macOS does not expose `/dev/kvm` to containers. Apple's `container` CLI has no KVM with its stock kernel; `container run --virtualization --kernel <Image>` with a KVM-enabled arm64 kernel does expose `/dev/kvm`, but only for arm64 guests, strict isolation refuses both flags, and kinhin has not run a Windows guest that way (see [iOS on Linux](https://github.com/RabinApps/kinhin/blob/main/docs/plans/ios-on-linux.md) for the probe). An x86 Windows guest would still be fully emulated. Even where KVM is available, the result is a full Windows VM, not a lightweight Windows container.

**If you need Windows CI on a Mac fleet, the realistic local path is a Windows VM on Apple Silicon**, driven by kinhin as a fleet runtime — see [Windows VMs on Apple Silicon](https://github.com/RabinApps/kinhin/blob/main/docs/plans/windows-vms-apple-silicon.md). That plan is substrate-probed and not yet implemented; the gating question is a bootable Windows ARM guest source (Parallels template/ISO, or a scripted hypervisor backend) and the per-forge Windows runner install/registration story.

**If you do not need to run Windows locally**, route Windows jobs to GitHub-hosted Windows runners instead. GitHub Actions now has Windows ARM64 hosted runners (`windows-11-arm` label, public repositories) and standard Windows hosted runners — add the appropriate `runs-on` label and kinhin's fleet (macOS + Linux) stays where it is.


## Host mode: run jobs directly on your Mac

Host mode runs a job as an ephemeral runner process **on your Mac itself**: no VM, no container. It's fast and sees
your real toolchains, but has **no isolation**: the job runs with your user's privileges and can read your files and
reach your network. Use it only for repositories you fully trust, never a public repo that accepts pull requests from
strangers. kinhin does not sandbox host jobs, and `isolation: strict` on the project or fleet refuses to start a host
runner ([Isolation](isolation.md#ci-jobs-on-host-routes)).

It is opt-in per route and needs explicit consent:

```yaml
runtimes:
  default: tart # `default: host` is rejected; host is never a fallback
  routes:
    - pattern: "acme/scripts"
      runtime: host
      consent: true # required for host routes
```

- **Consent is enforced everywhere.** Config validation, `kinhin runtimes route add <pattern> host --consent`, and the
  app's Add Route sheet all refuse without it. Host routes show an _unisolated_ warning in the route list.
- **Install the agent once.** Run `kinhin setup repair host-agent` (or use the one-click fix in the setup checklist). The
  runners are installed, SHA-256 verified, under `~/Library/Application Support/Kinhin/host-runner`.
- **Workflows can opt in** with `runs-on: [kinhin-host]`. Only opted-in workflows can ever land on your Mac.
- **The machine isn't reset between jobs.** Each runner is ephemeral and gets a work directory that is scrubbed
  afterwards, but anything a job installs outside it persists.
- Host routes work for GitHub, Gitea, Forgejo and GitLab (the last three run live in the e2e suite).

### Host mode on a Linux host

> Only in the new engine, which is not released yet. The released kinhin runs the jobs of a Linux host in Docker and has no
> agent for host mode there.

Docker stays the default. Jobs run on the machine itself only where a route says so, with the same rules as on a Mac:
`consent: true` for each route, and one repository for each account.

```yaml
runtimes:
  default: docker
  routes:
    - pattern: "acme/scripts"
      runtime: host
      consent: true
      isolation: none # says that you know the job is not isolated
```

**The job runs as the user that runs kinhin, and nothing holds it in.** On Linux that is more than on a Mac:

- **It can read kinhin's tokens.** A Mac keeps them in the Keychain. On Linux they are in a file of your user, in
  `~/.local/share/Kinhin`. Encrypting that file does not help here: whatever kinhin can use to open it, a program of the same
  user can use too.
- **It can use Docker if that user can,** and whoever can use Docker's socket is `root` on the machine.
- **It can talk to kinhin itself,** for example to change its config.
- **It can read and change every other file of that user,** such as `~/.ssh`, and what it installs there stays.

kinhin takes its own variables (`KINHIN_*`) out of the job's environment, gives every runner an empty work folder, and ends
every process the job started when the job is over, also those that detached themselves. That keeps jobs tidy. It does not stop a
hostile one.

So allow it only for repositories where everyone who can change a workflow may have that user's rights. To limit what such a job can
reach, run kinhin as a user of its own, with no other files and with tokens for those repositories only. Do not run it as `root`.
If a job needs no access to the machine, leave it in Docker.

Install the agent once with `kinhin setup repair host-agent`. A restart of the service leaves running jobs alone
(`KillMode=process` in the systemd unit). A unit from an older version does not have that line: run `kinhin daemon install` again.

A `strict` account gets a host runner only when its server limits a runner to one job, because the job can read the runner's
credential: Gitea 1.24, Forgejo 15 or later. Until the server has said so, the job waits and `kinhin status` says why.
