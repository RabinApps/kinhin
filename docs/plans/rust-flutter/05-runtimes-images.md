# 05 Runtimes and images

> **Phase:** P2 · **Status:** Started: steps 1 to 3, the Gitea scripts and host mode, in part · **Blocked by:** 03, 09 · **Blocks:** 06 · **Gate:** feeds G2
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
3. Port Docker. Exit: conformance suite plus e2e on Linux CI. Test: `scripts/e2e.sh` Docker path. The runtime is ported with its strict firewall and passes the conformance suite on a real daemon. Still to do: the shared toolchain cache and the outside runner, which it refuses, the registry and build caches, and the image queries.
4. Port Apple container. Exit: conformance suite plus e2e on a Mac runner. Test: e2e container path. The runtime is ported with its pools and `isolation: strict`, and tested with a fake `container` and, with `scripts/rust/container-test.sh`, on a Mac on 2026-12-24 ([what is refused](isolation-parity.md#6-tart-and-apple-container)). Still to do: a real job on a Mac, its images, the Docker caches and the outside runner.
5. Port Tart and image preparation. Jobs run in VMs, tested with stand-ins for `tart` and `ssh`; no Mac has run it ([what is left](#tart-in-rust)) (`ImagePreparer`, baked store, scratch VMs). Exit: baked digest and image selection equal Swift. Test: image parity suite and Tart e2e.
6. Port host runtime and the guest firewall wrapper. Exit: host runner registers per forge. Test: host e2e per forge. Host mode is ported for Gitea, Forgejo, GitHub and GitLab on macOS, Linux and Windows and for Bitbucket on macOS and Linux, tested with real processes that stand in for the runner, and on Linux with real jobs of a real Gitea (`scripts/rust/live-test.sh`). No runner of GitHub, GitLab or Bitbucket has run a job of a real server this way. `kinhin setup repair host-agent` installs the agent. Buildkite and Azure DevOps cannot run there, in Swift neither ([why](04-forges.md#the-other-forges-in-rust)). Still to do: a real job on macOS and Windows, and the firewall wrapper for the other runtimes.
7. Port pools, routing, networks, ledger and capacity config. Exit: placement inputs equal Swift on traces. Test: trace comparison.
8. Port step environments and the outside runner: helper process, broker, sandbox (Seatbelt, bubblewrap and Landlock), step disk. Needs the `outside-runners/` contract from [01](01-contracts.md) step 3. Exit: a Bitbucket job runs under `strict`, and each engine stops a helper the other started. Test: ported outside-runner tests, `BitbucketStrict*` e2e, `OutsideRunnerHostileLiveTests`.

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
- The engine remembers a newer version over a restart, in the file `image-update-check`, and notices within a minute when someone made the image again.
- An automatic bake that fails is tried again after the next check, not every minute.

### Apple containers in Rust

- The archive of an init image is read in this process. Swift runs `tar`.
- An answer of `container stats` that cannot be read is an error, which the engine logs. In Swift nothing is measured then.
- The networks that strict containers left are removed by the same sweep as the containers, and only after the containers were listed.
- A `container` that the config does not use is only asked for what an earlier config left. When it is not installed, nothing is said.

### Tart in Rust

On a Mac jobs run in Tart VMs with `runtimes.tart.enabled`, or when the config has neither `container:` nor `docker:`. Stand-ins
for `tart` and `ssh` tested the whole way from a waiting job to the removed VM
(`crates/kinhin-fleet/tests/engine/tart_program.rs`). **No Mac has run it**, nor `scripts/rust/tart-test.sh`. On Linux and Windows
Tart is refused by name.

- **Pools:** one, from `image` and `vm`. A fleet has two macOS VMs at most, as many as macOS runs. VMs of others are not counted.
- **Scripts:** `kinhin-bootstrap` has those of every forge for macOS and Linux guests, compared with the text of Swift's. Several
  runners in a VM (`runners_per_vm`) are separate users there, as in Swift.
- **A missing image** holds the VMs, not the other runtimes: the alert `tart-image` and the doctor's row `image` say to prepare it with
  the Swift engine. An image with a `/` in its name comes from its registry with the first VM.

Refused by name, or held to less than in Swift:

- Several strict runners in one VM. Swift parts them on the network of a macOS VM; here each strict VM has one runner.
- Bitbucket under `strict`, whose runner has to stay outside the VM.
- Strict Gitea and Forgejo on a server that does not hold a runner to one job: a job in a VM can be root.
- `images`, the images and the cache of `projects`, `toolchain_cache`, `tart_cache`, `warm_pool`, `vm.ephemeral: false`,
  `placement`, and the keys of `storage` but for `tart_home`.
- Making images. `base_image`, `toolchains` and `tart` load, with a note that this version does not use them.

What it does otherwise than Swift:

- `tart run` writes its errors to `tart-runs/<VM>.log` in the state folder and not into a pipe, and has a process group of its own.
- A start behind Softnet that fails at once is an error at once, and not only after the wait for an address.
- `ssh` is tried again only when `ssh` itself failed. There is no look at port 22 before.
- The folder of the Softnet that was found comes first on the `PATH` of `tart run`.
- `tart_home` on a disk that is not connected is an error. Tart would make the folder on the start disk.
- VMs lend their places to other runtimes with `borrow_idle`, and never borrow.

## Suspected bugs in the Swift runtimes

The Rust code behaves the same until Alex decides, except where the table says otherwise. Rust has none of the bugs about images.

| Where | What |
|---|---|
| `LinuxContainerCLI.swift:212` | Teardown takes any "not found" in the error output as "already gone", so "context not found" leaves the container behind |
| `Runtime.swift:200` | Docker uses the default `states(of:)`, which counts a stopped container as running, while `state` says stopped |
| `StrictRefusal.swift` | The list of flags that widen a container (`wideningLong`) lacks `-e NAME` and `--env NAME` without a value. If `container` then takes the value from the daemon, a strict job gets a variable of the daemon. Not tried on a Mac. Rust has the same list |
| `RuntimeCapacity+Config.swift` (`partitionedCaps`) | Docker without a share in `runtimes.budget`, beside another default, ignores its `max_slots`. Rust applies it |
| `HostAddresses.swift:33` | When the machine's addresses cannot be read, its public LAN ranges are not blocked, and nothing says so. Rust logs a warning, and does not start a strict Tart VM |
| `TartRuntime.swift:243` | A registration script that fails and prints "Connection refused" itself is run again until the time is up, because the exit code of `ssh` is not looked at. Rust looks at it |
| `Tart.swift:210` | The folder of the Softnet that was found goes last on the `PATH`, so another `softnet` earlier on it is run. Rust puts it first |
| `GuestHostKeyPinning.swift:189` | A stored host key that was changed is ignored with a warning. A VM that is not strict is then connected to without a check. Rust refuses |
| `Tart+Launch.swift:20` | The errors of `tart run` go into a pipe to the daemon. After the daemon ended, the next word may end the VM. Not tried on a Mac |
| `RunnerBootstrap.swift:37` | `shellQuote` may leave a `'` unescaped when a combining accent follows it, because Foundation compares whole characters. That would allow shell injection. Try `shellQuote("'\u{301}")` on a Mac. Rust always escapes it |
| `HostRuntime+Gitea.swift:78` | Removing an instance ends only the agent, with one `SIGTERM`, and does not wait. Processes of the job can live on, and their folder goes under them. Rust ends all of them first |
| `HostRuntime.swift:108` | A folder that cannot be removed, such as Go's read-only module cache, is only logged. Rust makes it writable, tries again and reports an error |
| `HostRuntime.swift:77` | An instance on the host counts as running while its folder exists, also after a reboot ended its processes. Rust looks at the processes |
| `HostRuntime+Gitea.swift:36` | The work folder is written into the YAML without quotes, so a path with ` #` or `: ` breaks it. Rust quotes it |
| `Shell.swift:163` | The agent inherits the daemon's environment. Where tokens come from `KINHIN_TOKEN_*`, a job on the host can read them. Rust removes them |
| `ImageInventory.swift:302` | `kinhin image prune` offers every Docker image that nothing uses, also those that are not kinhin's |
| `RunnerBootstrap+Toolchains.swift:355` | A toolchain that fails its check does not stop the bake |
| `ToolchainCatalog+Resolution.swift` | On Linux, `brew:` entries that are npm or gem tools are checked but never installed |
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
