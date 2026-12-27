# 05 Runtimes and images

> **Phase:** P2 · **Status:** In progress: Docker, Apple container, Tart, host mode, images and the outside runner are ported; tries on real machines and servers are open · **Blocked by:** 03, 09 · **Blocks:** 06 · **Gate:** feeds G2
> **Primary sources:** `Sources/KinhinKit/Runtimes/` (13.1k), `Sources/KinhinKit/Images/` (12.9k), `firewall/`, `docs/runtimes.md`
> **Destination:** `kinhin-runtimes`, `kinhin-images`, `kinhin-bootstrap`, `kinhin-outside`

## Goal
Port the `Runtime` abstraction, the four existing providers and image preparation so Rust provisions, watches and tears down instances exactly as Swift does.

**Non-goals:** new providers (Linux KVM in [13](13-linux-host.md), Windows VMs and Windows guests on Apple Silicon later). Docker and host must not assume macOS: [14](14-windows-host.md) extends both to Windows.

## Keep / replace
| Swift | Fate | Destination |
|---|---|---|
| `Runtimes/Runtime.swift` (protocol, `RuntimeID`, `RuntimeHealth`, `InstanceState`) | Replace; the trait is the extension point for later providers | `kinhin-runtimes` |
| Tart runtime and controller (`TartControlling`) | Replace; wraps the `tart` CLI | `kinhin-runtimes::tart` |
| `AppleContainerRuntime*`, `AppleContainerInstall` | Replace; wraps `container` | `::apple_container` |
| `DockerRuntime`, `DockerDaemonConfig`, registry and build caches | Replace | `::docker` |
| `HostRuntime/` (per-forge host agents) | Replace | `::host` |
| `ContainerManager*`, pools, routing, networks, hardening, `InstanceLedger`, `Capacity+Config` | Replace | `kinhin-runtimes` |
| `Runtimes/GuestFirewall/` wrapper | Replace; `firewall/` Go binary kept | `kinhin-runtimes` |
| `Runtimes/OutsideRunner/` (4.4k), `Runtimes/StepEnvironment/` (0.7k): Bitbucket under `isolation: strict` | Replace | `kinhin-outside` |
| `Images/RunnerBootstrap/` (5.2k), `RunnerAgentSpec` | Replace the code that builds the scripts; the script text stays identical | `kinhin-bootstrap` |
| `Images/` preparers, baked store, inventory, bootstrap, project detection | Replace logic | `kinhin-images` |
| Runner bootstrap shell scripts and image specs | Keep as embedded assets | `kinhin-images` |

## Interfaces and contracts
Trait methods mirror `Runtime`: `health`, `provision`, `await_ready`, `exec_registration`, `stream_exec`, `existing_instance_ids`, `state(s)`, `registration_script`, `teardown`. Compatibility: instance IDs, ledger files and baked-image digests are readable by both engines. Failed listings must error, never read as "no instances".

## Work breakdown
1. Define the `Runtime` trait and error types; port `RuntimeHealth`, `InstanceState`. Exit: trait compiles with a fake. Test: fake-provider conformance suite.
2. Port the shared process runner and CLI wrappers with output parsing. Exit: parsing matches Swift on recorded CLI output. Test: CLI-output fixtures.
3. Port Docker. Exit: conformance suite plus e2e on Linux CI. Test: `scripts/e2e.sh` Docker path. The runtime is ported with its strict firewall and passes the conformance suite on a real daemon. The [images](#docker-images-in-rust) are done. Still to do: the shared toolchain cache, which it refuses, and strict Bitbucket, which only a debug build serves ([what is left](isolation-parity.md#what-is-left-of-package-6)).
4. Port Apple container. Exit: conformance suite plus e2e on a Mac runner. Test: e2e container path. The runtime is ported with its pools and `isolation: strict`, and tested with a fake `container` and, with `scripts/rust/container-test.sh`, on a Mac on 2026-12-24 ([what is refused](isolation-parity.md#6-tart-and-apple-container)). Its images are made, and real `shared` jobs ran on a Mac on 2026-12-25 ([results](macos-windows-test-plan.md#513-results-of-tart-and-apple-container-with-the-rust-engine)). Still to do: a real `strict` job, and the Docker caches, which it refuses.
5. Port Tart and image preparation. Jobs run in VMs, tested with stand-ins for `tart` and `ssh`; a Mac has run it since ([what is left](#tart-in-rust)) (`ImagePreparer`, baked store, scratch VMs). Exit: baked digest and image selection equal Swift. Test: image parity suite and Tart e2e.
6. Port host runtime and the guest firewall wrapper. Exit: host runner registers per forge. Test: host e2e per forge. Host mode is ported for Gitea, Forgejo, GitHub and GitLab on macOS, Linux and Windows and for Bitbucket on macOS and Linux, tested with real processes that stand in for the runner, and on Linux with real jobs of a real Gitea (`scripts/rust/live-test.sh`). No runner of GitHub, GitLab or Bitbucket has run a job of a real server this way. `kinhin setup repair host-agent` installs the agent. Buildkite and Azure DevOps cannot run there, in Swift neither ([why](04-forges.md#the-other-forges-in-rust)). Still to do: a real job on macOS and Windows, and the firewall wrapper for the other runtimes.
7. Port pools, routing, networks, ledger and capacity config. Exit: placement inputs equal Swift on traces. Test: trace comparison.
8. Port step environments and the outside runner: helper process, broker, sandbox (Seatbelt, bubblewrap and Landlock), step disk. Needs the `outside-runners/` contract from [01](01-contracts.md) step 3. Exit: a Bitbucket job runs under `strict`, and each engine stops a helper the other started. Test: ported outside-runner tests, `BitbucketStrict*` e2e, `OutsideRunnerHostileLiveTests`. Written for Linux and macOS; the live runs are [still to do](isolation-parity.md#what-is-left-of-package-9).

### Host mode in Rust

- There is no shell on any system. `kinhin-bootstrap` gives the registration as data, and the runtime runs the agent itself.
- Each runner has a supervisor: kinhin's own binary, run as `__host-runner`. It outlives the daemon, so a job goes on while the daemon restarts, and a new daemon adopts it.
- `kinhin-processes.json` in the folder of a runner names its processes by number and start time, so a number that the system gave to another process is never ended. `daemon.pid` stays, so that Swift can end a runner Rust started. Rust ends one that Swift started.
- Removing an instance ends every process of the job, then the folder. The folder stays as long as a process does. On Windows the processes are in one job object, on Linux orphans go to the supervisor. On macOS an orphan that made its own session gets away, as in Swift.
- On Linux and Windows the refusal of a route without consent, the warning of the runtime and `kinhin doctor` say that a job can read kinhin's
  tokens and use Docker (`HostOs::host_job_rights`). On a Mac the texts are those of Swift.
- Looked for on Linux: protection that needs no root and breaks no job. There is none. A job has the user of the daemon, so it can read what the daemon can:
  the token file, its key, a systemd credential and the daemon's socket. Landlock and user namespaces could hide them, but both take `sudo` and
  other set-user-id programs away from the job, Landlock can only allow, so a new folder in the home folder could not be used, and Ubuntu 24.04
  refuses user namespaces to ordinary programs. A job could also leave with `systemd-run --user`, which has none of it. A user of its own for
  the jobs would help and needs root once. That is a decision for later.
- A strict account's runner registers with `--ephemeral`, which Swift does not ask for on the host. When the server ignores it, the runner does not start.
- The jobs do not get kinhin's own variables (`KINHIN_*`, `CREDENTIALS_DIRECTORY`). They have the rights of the user kinhin runs as, and no limits of memory or processors, as in Swift.
- Isolation on the host is refused: the fleet starts no runner there and says so in an alert, and the runtime refuses too.
- Live output works on the host. In Swift it does not.
- Nothing installs the agent by itself: healing asks first, as in Swift, or the user runs `kinhin setup repair host-agent`. The version is Gitea's newest, or 3.5.0 when its
  feed does not answer. The SHA-256 comes from the `checksums.txt` of the same release, so a release that was tampered with at its source passes, as in
  Swift. Without a digest nothing is installed. An agent that is there is never replaced.
- Rust takes the plain program of Gitea's runner instead of the `.xz` that Swift takes, so it unpacks nothing. Gitea has none for Windows on ARM: the command says so.
- GitHub's runner is an archive (`.tar.gz`, for Windows `.zip`). Its SHA-256 comes from the notes of the release, so there is no pinned version: without an answer of the feed nothing is installed.
  Nothing in an archive gets out of its folder: names that lead elsewhere, hard links and devices are refused, a link may only lead to a file of the archive, and no more than 2 GB come out of it.
- Each runner of GitHub gets a copy of the agent (420 MB, which takes no space where the disk can share files), because it keeps its registration beside its program. In Swift the first runners of all instances share one folder.
- GitHub's runner registers with `Runner.Listener configure`, without `config.sh`. The registration token and the config of a scale set's runner are in its environment, never in its arguments. Other users cannot read that, but jobs that run at the same time can: they are the same user.
- GitLab's runner is a single program. Its SHA-256 comes from the `release.sha256` of the same release. The version is the newest, or 19.4.1 when the feed does not answer. After its job the supervisor removes it from the server, up to five times when the server has trouble.
- Bitbucket's runner is a Java program. As in Swift, kinhin installs a JDK of Eclipse Temurin (25.0.4.1+1) beside it and never looks for one of the machine. The JDK is checked against the checksum of its release. Atlassian publishes none, so
  version 6.0.8 of the runner is pinned with its SHA-256. Its archive for Windows is another one that nothing vouches for, so Windows is refused by name.
- Rust starts Java itself, without `start.sh`, and gives it the OAuth secret on standard input. The secret stays good for later jobs and a job can read it in the memory of the runner, so `strict` is refused by name. The runner is watched for five seconds before it counts as started, and one that ends in them is an error with the end of its log.
- That runner stays connected after a job. The runtime reads in its log whether it had one, as the script does in a container.
- An update can remove the program of the daemon that runs, which each new runner needs. The runtime then takes the one that took its place (`opt/<formula>` of Homebrew, `kinhin/current` of the install script). Where there is none, the error says to restart the daemon, and no runner is registered.
- Only the agents of the forges in the config are installed. Swift always installs those of Gitea and GitHub.

`kinhin-bootstrap` has the registration scripts of Gitea, Forgejo, GitHub, GitLab and Buildkite for Linux containers and the scripts that install their agents in the image. Any other forge or guest is an error that names it. The golden scripts were derived from the Swift source without running Swift. On 2026-12-24 all 68 were compared with real Swift output on a Mac: 67 are the same byte for byte, and `gitea-shared-two-with-toolchains` in its parts.

### Docker images in Rust

`kinhin-images` makes, follows, lists and removes the images of Docker. Names, records and the text of the scripts are those of Swift. What differs:

- A toolchain that does not pass its check stops the bake.
- The scratch container starts as root, without the entrypoint of its base, and ends by itself after a while when kinhin was killed. It has no shared cache.
- Every bake records the version of its base when it is known, and the image it replaced is removed.
- `prune` offers only what kinhin made. Swift offers every image that nothing uses.
- The engine remembers a newer version over a restart, in the file `image-update-check` (a date, then a line `KEY REFERENCE DIGEST` for each image), and notices within a minute when someone made the image again.
- An automatic bake that fails is tried again after the next check, not every minute.

### Tart images in Rust

`kinhin image prepare` makes the image of the VMs on a Mac, `image list`, `delete` and `prune` know the images of every runtime, and
`image update` and the notices of the engine follow them too. A Mac has run it since: [the results](macos-windows-test-plan.md#513-results-of-tart-and-apple-container-with-the-rust-engine). Stand-ins for `tart` and `ssh` tested it
(`crates/kinhin-images/tests/images/tart.rs`, `crates/kinhin-cli/tests/cli/vm_image.rs`). `KINHIN_TART_BAKE=1
scripts/rust/tart-test.sh` tries it on a Mac.

- **A bake** clones the base into the scratch VM `kinhin-prepare-tmp-*`, installs kinhin's key through Tart's guest agent, turns off the
  login with a password over SSH, pins the VM's host key, and runs the scripts over SSH and standard input. A script never stands in
  arguments, which every user of the Mac can read.
- **The scratch VM** always goes, also after a failure or a cancel. One that a killed kinhin left goes with the next bake or the
  next start of the engine. A lock in the state folder lets one bake run at a time.
- **The image from before** stays until the new one is finished. It is renamed first, and gets its name back when the new one cannot take it.
- **Records** are in `state/baked-images.json`, which Swift reads too. The key of an image of Tart is its plain name.

What it does otherwise than Swift:

- A `base_image` without a `/` that is not the short name of a published image is a VM on this Mac, as the guide says. Swift takes the
  default macOS image.
- `toolchains` in an image with macOS are installed with mise, Homebrew, npm and gem, as in Swift. A tool of npm or a gem that `brew:`
  names is installed too, a failed check ends the bake, and Flutter comes without a mounted cache.
- `image prepare --project OWNER/NAME` makes the image of one project; the engine also makes those itself ([below](#images-for-single-projects-in-rust)).
- `prepare` pulls the version of the base that the registry has at that moment and records it. When the registry does not answer it takes the tag, says
  so in the log, and records no version.
- `image prepare --linux` needs `--from` or `--iso`. Swift also makes a VM without a system. `--from` without a name shows the same menu of images as there.
- With `--iso` the VM has a window, and the command waits until it is shut down.
- The size of an image counts blocks in full that it shares with others, so removing one can free less.
- `image prepare --image NAME` and `--all` make the images of `images:`, from which the engine starts VMs ([below](#tart-in-rust)).
- An image that is not on this Mac is looked for a second time, with a new list, before an alert says so: it may just have been replaced.

There is no `--runner-version`: in Swift it does nothing ([bugs](swift-bugs.md)).

### Images for single projects in Rust

`projects[].toolchains` gives the VMs of some repositories an image of their own: a clone of the default image with these toolchains
(`kinhin-images/src/project.rs`, `tart/project.rs`, `kinhin-fleet/src/project_images.rs`). No Mac has run it yet. Stand-ins tested it.

- **Name and record** are those of Swift: `IMAGE-p` and 16 hex digits of a hash over the base and the toolchains, so two repositories
  with the same toolchains share one, and `state/project-images.json`. Swift and Rust find each other's images.
- **A job** gets that image when it would run in a VM of the default image. An image of `images:` has what its own `toolchains:` say.
  Until the image is made, its jobs run in the default one. `status` says so in `imageNotice`, also why one could not be made.
- **One is made at a time**, and there is no list of those that wait: each look at the queue says which is wanted. One that failed is
  tried again after 10 minutes.
- **It is removed** when `max_project_images` has no place for it, or nobody asked for it in 30 days: once a day, and after each bake. The one
  used last stays longest. One that a VM was cloned from always stays, and so does any image without a record or a name of this form.
- `kinhin image list` shows them, `image delete NAME` removes one, `image prune` leaves them to the engine, and `reset --scope all`
  removes them with the other images that kinhin made.

**The file of a repository.** With `repo_file: true` a job gets what `.kinhin/config.yml` of its repository asks for, else what
`toolchains:` of the project says (`kinhin-fleet/src/project_files.rs`, `kinhin-config/src/project_file.rs`). Anybody who can push writes
that file, so:

- It may hold `toolchains:` with `specs:` and `stacks:` only, tools of the catalog, and versions of letters, digits and `. _ + -`. It has at
  most 16 KB and 2000 nodes. Nothing in it becomes a path, and each word is quoted in the script. There is no approval step, in Swift neither.
- It is read at the commit of the job. A job from a fork, or one whose forge does not say, gets the file of the default branch.
- That of a commit is read once, that of a branch again after 2 minutes, and so is one that could not be read. 256 files are remembered,
  and one pass asks for 32 at most, 4 at a time.
- One that cannot be used does not stop the job. `imageNotice` and the log say why, in one line of 300 characters.
- Whoever pushes different sets of tools can still make kinhin make image after image, one at a time, and push others out of the
  `max_project_images`. That is so in Swift too. Turn it on only for repositories whose writers you trust.

**The cache of a project.** With `share_cache: true` what a bake downloads stays on the Mac, in `toolchain-cache/<KEY>` of the support
folder, one folder for each repository (`kinhin-runtimes/src/toolchain_cache.rs`, `tart/cache.rs`). A VM gets it by `tart run --dir`:

| Isolation of the job | What its VM gets |
|---|---|
| `none` | `<KEY>-jobs`, writable, shared by the jobs of this repository. Bakes never read it |
| `shared` | A copy of `<KEY>` of its own, writable, removed with the VM |
| `strict` | Nothing |

- A job from a fork, or one whose forge does not say, never makes an image that fills the cache.
- When the folder cannot be prepared, the VM starts without it and the log says so.
- Once a day, and as the repair `prune_toolchain_cache`, files go that are older than `max_age_days`, then those used longest ago until
  `max_gb` is kept. A file younger than an hour stays, and no link is followed. `toolchain_cache.auto_prune: false` turns that off.
- `kinhin toolchains prune [--dry-run]` does it at once. It exits with 1 when a file could not be removed.
- `kinhin doctor` shows the folder and its size, and says when no project uses it.
- Under `none` the jobs of a repository can change what its later jobs read there. That is so in Swift too.

What it does otherwise than Swift:

- Swift does not remember a failed read and asks again with every pass, and it asks for the files of all jobs that wait.
- An image whose base was made again since is not used any more, and is made again. Swift does that only after `kinhin image prepare` and
  `image update`, not when the engine makes the base again.
- macOS runs two VMs at once, and a bake needs one of them. The image that is wanted keeps a place free and waits for it. In Swift the
  bake fails while two jobs run.
- A job that names the label of the default image itself gets the image of its project too.
- The cache is pruned daily, not after each bake too. Copies that a VM left behind go at the same time.
- `kinhin toolchains prune` leaves the images for projects to the engine, and prints sums for each folder and no names of files: guests chose those.
- A default image with a `/` in its name comes from a registry and cannot have such clones. Its jobs run in it.

### Apple container images in Rust

`kinhin image prepare --container` makes the image that Apple's `container` runs jobs from, and with it the image that guards
`isolation: strict`. `--pool NAME` makes the image of a pool with its own `base_image` or `provision_script`, and `--all` makes every
image that the config names. `list`, `delete`, `prune`, `update` and the notices of the engine know them too. A Mac has run it since: [the results](macos-windows-test-plan.md#513-results-of-tart-and-apple-container-with-the-rust-engine).
Stand-ins tested it (`crates/kinhin-images/tests/images/apple.rs`, `crates/kinhin-cli/tests/cli/container_image.rs`), and a bake was
tried on Linux with Docker behind a small `container` script. `KINHIN_CONTAINER_BAKE=1 scripts/rust/container-test.sh` tries it on a Mac.

- **A bake** is one `container build`, so no container has to be cleaned up. The scripts are those of a Docker image and come from the same code. They are
  mounted into the steps of the build, so they leave no layer in the image, and no script stands in arguments.
- **The folder of the build**, `state/container-bake-*`, holds the user's provision script. It always goes, also after a failure or a
  cancel. One that a killed kinhin left goes with the next bake or the next start of the engine. The lock `state/container-image.lock`
  lets one bake run at a time.
- **The image from before** stays until the new one is finished: only a build that worked takes the name.
- **Records** are in `state/baked-images.json`, with the key `container:NAME`. `update` pins the version of the base and records it.
  A plain `prepare` builds from the tag and records none, as in Swift.
- **A missing image** holds its pool, not the others: the alert `container-image:POOL` and the doctor's row `container-image` say to
  make it with `kinhin image prepare --container`.

What it does otherwise than Swift:

- The provision script has a folder of its own in the build. A change of it does not repeat the installs, and they cannot read it.
- The layers of an image that was replaced stay until `container image prune`.
- `prune` offers only what kinhin made.

### Rollback in Rust

`kinhin image rollback [--image NAME]` makes an image again from the version of its base before the current one, for Docker, Tart and
Apple's `container`. Swift has it for Tart alone. It needs two recorded versions, so without an earlier one it refuses. It does not
change the config, and says which `base_image` to write there to stay on that version.

### Apple containers in Rust

- The archive of an init image is read in this process. Swift runs `tar`.
- An answer of `container stats` that cannot be read is an error, which the engine logs. In Swift nothing is measured then.
- The networks that strict containers left are removed by the same sweep as the containers, and only after the containers were listed.
- A `container` that the config does not use is only asked for what an earlier config left. When it is not installed, nothing is said.

### Tart in Rust

On a Mac jobs run in Tart VMs with `runtimes.tart.enabled`, or when the config has neither `container:` nor `docker:`. Stand-ins
for `tart` and `ssh` tested the whole way from a waiting job to the removed VM
(`crates/kinhin-fleet/tests/engine/tart_program.rs`). A Mac has run it since, and `scripts/rust/tart-test.sh`: [the results](macos-windows-test-plan.md#513-results-of-tart-and-apple-container-with-the-rust-engine). On Linux and Windows
Tart is refused by name.

- **Pools:** one for `image` and one for each of `images:`, all with the size in `vm`. A job goes to the image whose labels it asks for.
  Demand, `min_idle` and pins count for each image. A fleet has two macOS VMs at most, whatever images they are from, and VMs of Linux
  images take none of these places. One that is being removed has its place until it is gone. VMs of others are not counted.
- **After a restart** a VM keeps its image. When the config has that image no more, the VM is removed once it is idle.
- **The warm pool** (`warm_pool`, of the fleet and of each image) has VMs that are booted and that no forge knows, so none is an idle
  runner. A job claims one of its image, once. The VM is built as for the strictest account that may use VMs, and only an account
  whose own new VM would be the same can claim it. It goes when a job needs its place, when it is older than `warm_max_age_minutes`,
  when it stops, when its image was made again, when an idle fleet gives it back, and with every restart or reload of the config. A short disk
  keeps none.
- **Scripts:** `kinhin-bootstrap` has those of every forge for macOS and Linux guests, compared with the text of Swift's. Several
  runners in a VM (`runners_per_vm`) are separate users there, as in Swift.
- **Several strict runners** share a VM only when it runs macOS, which Tart is asked in each pass, and when every account is one of
  GitHub (without `scale_set`), Gitea or Forgejo. All others get one runner, also in containers and on the machine itself. In the
  VM `pf` sends each local connection to a gatekeeper that runs as root and drops those between runners. The script tries that as
  each user before any runner starts, and fails otherwise. When a job is over while others go on, its user is removed with
  all it left; after three failures the VM is deleted. Only stand-ins have tested this. On a Mac,
  `scripts/rust/tart-test.sh runners_that_share_a_strict_vm` tries it.
- **A missing image** holds the VMs, not the other runtimes: the alert `tart-image` and the doctor's row `image` say to make it with
  `kinhin image prepare`. One of `images:` holds its own jobs only: the alert `tart-image:NAME` and the row `image-NAME`. An image with
  a `/` in its name comes from its registry with the first VM.
- **A record without a runtime** belongs to the runtime that has its instance, and to Tart when none has.

- **Bitbucket under `strict`** keeps its runner on the Mac, in a sandbox, and runs each step in a new VM, or in a new Apple container.
  Nobody has tried that on a Mac with Rust ([what is left](isolation-parity.md#what-is-left-of-package-9)).

Refused by name, or held to less than in Swift:

- Strict Gitea and Forgejo on a server that does not hold a runner to one job: a job in a VM can be root.

Without Tart, `tart_home`, `toolchain_cache_path`, `images`, `tart_cache`, `warm_pool`, `warm_max_age_minutes`, `max_project_images`, `toolchain_cache`, and `toolchains`, `repo_file` and
`share_cache` of `projects` are refused by name too. So are `container_app_root` and `registry_cache_path` without Apple containers.

### Folders on another disk

`tart_home`, `toolchain_cache_path` and `container_app_root` work as in Swift, and nothing is ever written below `/Volumes/NAME` while that disk is
not mounted: the folder would end up on the start disk. `kinhin-core` (`storage.rs`) has the check, which also refuses a disk that ignores
ownership and a path with a file in it. In these points Rust differs:

- Swift's daemon does not start while a folder is not ready. Here only what needs the folder fails: no VM is cloned, no image is made, no download is
  shared, no container starts. It all goes on by itself once the disk is back. `kinhin doctor` has a row and the section `storage`, and is not `ready` until then.
- `container_app_root` is given to `container system start`. While the service runs with another folder, no container starts, and the message says how to
  start it anew. kinhin does not stop it: that would end every container.
- `registry_cache_path` is accepted and does nothing yet: there is no Docker Hub cache here, and `docker:` with one is still refused.

### Instances that take more than one job

`vm.ephemeral: false` weakens isolation: a job finds the files and processes that the last one left. As in Swift it is for GitHub, Buildkite and Azure DevOps
runners that are not `strict`. A Gitea or Forgejo runner still takes one job wherever its server can hold it to that. A `strict` instance, a runner on the machine itself and one of a scale set still take one job, and GitLab is refused when the
config loads. The config note and the doctor warn about it. In Swift nothing watches such an instance once it is ready. Here it is watched: it stays while it is idle and needed,
without a limit of time, and goes when its runner or the instance is gone, or when the fleet is too large. After a change back to `true`, an idle one is replaced.

What it does otherwise than Swift:

- `tart run` writes its errors to `tart-runs/<VM>.log` in the state folder and not into a pipe, and has a process group of its own.
- A VM that ends before it is ready is an error within seconds, with the last lines of its `tart run`. Swift waits for `boot_timeout`. The
  end is only believed when `tart list` says too that the VM does not run: one that an earlier daemon started can have another `tart run`. For
  such a VM, whose process belongs to nobody here, the list is asked every 10 seconds.
- The doctor warns when a network that macOS made for VMs shares addresses with another one of the Mac, unless every VM is behind Softnet. It sees that only while a
  VM runs, and cannot tell a network of Tart from one of Apple's `container`.
- `ssh` is tried again only when `ssh` itself failed. There is no look at port 22 before.
- The folder of the Softnet that was found comes first on the `PATH` of `tart run`.
- VMs lend their places to other runtimes with `borrow_idle`, and never borrow.
- The plan knows the limit of two macOS VMs. In Swift it starts more, and those wait.
- A strict warm VM is for strict accounts. Swift gives it to others too, although it reaches the internet only.
- Warm VMs do not outlive the engine that made them. Swift takes them over.
- An image was made again when `config.json` of its VM is another one. One from a registry, or whose file cannot be read, only ages. A change inside the
  same VM is not noticed.
- The disk that a VM of `images:` needs counts as the size in the config, also with a `disk_gb` in `placement.sizes`: every clone is made at least that large. Swift asks `tart list`, so an image
  with a larger disk than that counts for more there.

- What parts strict runners in a VM fails in more cases: in a Linux VM, without an address on `en0`, without a tool it needs, and
  when a listener it tries ends too early. Swift warns, or does not notice.

## Suspected bugs in the Swift runtimes

The Rust code behaves the same until Alex decides, except where the table says otherwise. Rust has none of the bugs about images.

| Where | What |
|---|---|
| `LinuxContainerCLI.swift:212` | Teardown takes any "not found" in the error output as "already gone", so "context not found" leaves the container behind |
| `ScalePlan.swift:278` | With images that differ in runners per VM, the jobs of every image are counted at the density of the base image too, and the larger number wins. VMs start that no job waits for. Rust counts each image by itself |
| `Runtimes/InstanceSlots.swift:14` | Only the start of a VM knows the limit of two macOS VMs. The plan goes past it, and the starts wait while their records count as runners on their way |
| `Runtime.swift:200` | Docker uses the default `states(of:)`, which counts a stopped container as running, while `state` says stopped |
| `StrictRefusal.swift` | The list of flags that widen a container (`wideningLong`) lacks `-e NAME` and `--env NAME` without a value. If `container` then takes the value from the daemon, a strict job gets a variable of the daemon. Not tried on a Mac. Rust has the same list |
| `RuntimeRouting.swift` (`RuntimeRouter.assign`) | A job without a route or a marker goes to the default runtime, also when only a pool of another one has its labels: an instance starts that never gets it. Rust sends it to that pool, and starts nothing when no pool has all of them. For a label that only a switched-off container pool has, Swift takes the default pool, and Rust starts nothing. A label that no pool has is ignored, as the forge may know it, and a job that mixes labels of the default runtime's own pools still goes to the default pool |
| `RuntimeCapacity+Config.swift` (`partitionedCaps`) | Docker without a share in `runtimes.budget`, beside another default, ignores its `max_slots`. Rust applies it |
| `HostAddresses.swift:33` | When the machine's addresses cannot be read, its public LAN ranges are not blocked, and nothing says so. Rust logs a warning, and does not start a strict Tart VM |
| `TartRuntime.swift:243` | A registration script that fails and prints "Connection refused" itself is run again until the time is up, because the exit code of `ssh` is not looked at. Rust looks at it |
| `Tart.swift:210` | The folder of the Softnet that was found goes last on the `PATH`, so another `softnet` earlier on it is run. Rust puts it first |
| `GuestHostKeyPinning.swift:189` | A stored host key that was changed is ignored with a warning. A VM that is not strict is then connected to without a check. Rust refuses |
| `RunnerBootstrap+StrictGuestNetwork.swift:91` | In a Linux VM the script that has to part the runners only warns, and goes on. The engine asks for one runner there, so this matters only when the image changes in between. Rust fails |
| `RunnerBootstrap+StrictGuestNetwork.swift:33`, `:168` | `set -e` is on, so a missing user, or no address on `en0`, ends the script before its own message. The warning in line 169 never appears. Rust names the problem |
| `RunnerBootstrap+StrictGuestNetwork.swift:160` | The listeners that the check needs end after 40 seconds. With many runners the check can take longer, and a listener that is gone looks like one that is out of reach. Rust gives them 5 minutes and tries each own listener again afterwards |
| `Tart+Launch.swift:20` | The errors of `tart run` go into a pipe to the daemon. After the daemon ended, the next word may end the VM. Not tried on a Mac |
| `RunnerBootstrap.swift:37` | `shellQuote` may leave a `'` unescaped when a combining accent follows it, because Foundation compares whole characters. That would allow shell injection. Try `shellQuote("'\u{301}")` on a Mac. Rust always escapes it |
| `HostRuntime+Gitea.swift:78` | Removing an instance ends only the agent, with one `SIGTERM`, and does not wait. Processes of the job can live on, and their folder goes under them. Rust ends all of them first |
| `HostRuntime.swift:108` | A folder that cannot be removed, such as Go's read-only module cache, is only logged. Rust makes it writable, tries again and reports an error |
| `HostRuntime.swift:77` | An instance on the host counts as running while its folder exists, also after a reboot ended its processes. Rust looks at the processes |
| `HostRuntime+Gitea.swift:36` | The work folder is written into the YAML without quotes, so a path with ` #` or `: ` breaks it. Rust quotes it |
| `Shell.swift:163` | The agent inherits the daemon's environment. Where tokens come from `KINHIN_TOKEN_*`, a job on the host can read them. Rust removes them |
| `ImagePreparer+ScratchVM.swift:267` | The old image is deleted before the new one is cloned. When the clone fails, for example on a full disk, there is none. Rust renames it first |
| `ImagePreparer.swift:222` | A bake removes every scratch VM, also that of another bake that runs. Rust lets one run at a time |
| `TartBaseImage.swift:253` | A `base_image` that is no published short name silently means the default macOS image, not the local VM that the guide promises |
| `TartController+GuestSetup.swift:43` | `--linux --iso` starts the VM with `--no-graphics`, and then asks to finish the installation in its window |
| `RunnerBootstrap.swift:200`, `RunnerBootstrap+TartLinux.swift:126` | `installdependencies.sh` of GitHub's agent wants root and does not get it, so on Linux the libraries are not installed. On macOS, where a failure ends the bake, it was not tried |
| `ImageInventory.swift:302` | `kinhin image prune` offers every Docker image that nothing uses, also those that are not kinhin's |
| `RunnerBootstrap+Toolchains.swift:355` | A toolchain that fails its check does not stop the bake |
| `ToolchainCatalog+Resolution.swift:88` | `brew:` entries that are npm or gem tools are checked but never installed, on Linux and on macOS |
| `ProjectImageBuilder.swift` | A bake of an image for a project does not count towards the two VMs of macOS, so it fails while two jobs run |
| `ImageCommand.swift:350`, `ImageUpdateCommand.swift:81` | Only the command drops the images for projects when their base is made again. When the engine does it, jobs go on with the old runner agents |
| `CleanupPlan.swift:91` | `kinhin cleanup --image` and `reset --scope all` forget the images for projects. The reset deletes their records too, so nobody removes them later. In Rust `cleanup` takes them too |
| `RegistryDigestResolver.swift:77` | A registry with a port, such as `localhost:5000/runner:1`, is misread |
| `LinuxImageBaker.swift` | A Docker base with an entrypoint or another user than root cannot be used, each bake leaves the old image without a name, and `prepare` records no version of the base |
| `ImageCommand.swift` | `image prepare --docker` without `docker:` in the config makes an arm64 image, also on x86 |
| `FleetEngine+ImageUpdates.swift` | A restart forgets a newer version until the next daily check, and an automatic bake that fails is tried again every minute |

## Test migration
`KinhinKitTests/Runtimes*`, `Images*`, `Container*`, `Tart*`; fakes from `KinhinTestSupport`.

## Shadow, cutover and rollback
Rust lists and reads runtime state in shadow ([06](06-fleet-engine.md)) and compares to Swift; provisioning is enabled per runtime behind `KINHIN_ENGINE=rust`: Docker first, then Apple container, then Tart. Rollback: flag; instances remain adoptable.

## Risks
| Risk | Mitigation |
|---|---|
| CLI output formats of tart, container and docker drift | Fixture corpus plus a version-gated health check |
| Orphaned VMs on a failed switch | Adoption test: kill the Rust daemon mid-provision, Swift adopts |

## Definition of done
- [ ] Conformance suite green for all four providers where the OS allows.
- [ ] e2e green with `KINHIN_ENGINE=rust` for each runtime, happy and unhappy ([test-strategy.md](test-strategy.md)).
- [ ] Adoption both ways tested.

**Open questions:** Whether `FoundationModels`-based healing needs any runtime hooks (see [07](07-features.md)).
