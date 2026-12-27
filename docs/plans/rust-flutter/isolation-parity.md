# Isolation: Swift and Rust, rule by rule

> **Status:** compared on 2026-12-24 by reading the code of both sides, with other Rust work uncommitted in the tree.
> Nothing here was run, except what [the last section](#what-this-linux-machine-can-try) says.

How to read the tables:

- Swift files are in `Sources/KinhinKit/`. Rust files are in `crates/kinhin-<first folder>/src/`.
- **On**: L Linux, M macOS, W Windows. **Mac**: whether a Mac is needed, to *build* it or only to *try* it.
- *Same* means the same rule in both. *By name* means Rust refuses the setting and says which one it is.

## 1. Docker jobs

| Rule | Swift | Rust | On | Mac |
|---|---|---|---|---|
| Strict: few capabilities, no new privileges | `ContainerHardening` | Same, `runtimes/hardening.rs` | L | no |
| Strict: firewall, probe, DNS, seccomp check | `Runtimes/GuestFirewall/` | Same, `runtimes/firewall.rs` | L | no |
| Strict on a Docker VM | `DockerRuntime`: refused on M | Refused on M, W: `fleet/refusals.rs` | M W | no |
| Shared: no hardening, jobs are root | `DockerRuntime` | Same, `runtimes/docker.rs` | L M W | no |
| CPU, memory and process limits | `LinuxContainerCLI` | Same, `runtimes/docker.rs` | L M W | no |
| `docker.disk_gb`: the disk of a strict Bitbucket runner, never the plan | `OutsideRunnerDiskLimit` | Same, `outside/disk.rs` | L | no |
| No host mount, no Docker socket | `DockerRuntime` | Same | L M W | no |
| gVisor (`docker.runtime_sandbox`) | `ContainerSandbox` | Same, `runtimes/sandbox.rs` | L | no |
| Warnings for old Docker and runc | `DockerVersions` | Same, `runtimes/docker/versions.rs` | L M W | no |
| Strictest level wins, one runner each, no sudo | `IsolationPolicy` | Same, `domain/{isolation,route}.rs` | all | no |
| One job for each strict container | `Fleet/FleetEngine+Isolation` | Same, `fleet/lifecycle.rs` | L | no |
| Private forge under strict | `StrictRefusal`, not with a host route | Only Docker refused with a host route: `fleet/refusals.rs` | L | no |
| `isolation` of `projects` | `IsolationPolicy` | Same, `config/isolation.rs` | all | no |
| Images of `projects` | Only for Tart VMs: `FleetEngine+ProjectImages`. Docker ignores them | Same, `fleet/project_images.rs`. Without Tart refused by name | M | no |
| `repo_file` of `projects` | Read at the commit; for a fork or an unknown origin from the default branch | Same, `fleet/project_files.rs` | M | no |
| Toolchain cache of `projects` | Only for Tart VMs: shared under `none`, a private copy under `shared`, nothing under `strict` | Same, `runtimes/tart/cache.rs`. Without Tart refused by name | M | no |

By forge, under strict in Docker: GitHub, Gitea, Forgejo, GitLab, Azure DevOps and Buildkite have the rules of Swift
(one job, and a credential the job cannot read). The scripts are tested against `crates/kinhin-bootstrap/tests/golden/`.
Bitbucket is [refused by name](#5-runner_sandbox-and-the-runner-outside), account by account.

## 2. Host routes

| Rule | Swift | Rust | On | Mac |
|---|---|---|---|---|
| Needs consent, one repository, no default | `FleetEngine+HostScope` | Same, `fleet/lifecycle/register.rs` | all | no |
| Fleet `strict` refuses, else a warning | `HostSandboxMode` | Same, `domain/host_sandbox.rs` | all | no |
| Strict account on an old Gitea or Forgejo | `FleetReconcile+StrictRefusal` | Stronger: `fleet/refusals.rs`, see W1 | all | no |
| Token never an argument, all register first | `Runtimes/HostRuntime/` | Same, `bootstrap/host.rs` | all | no |
| Whole process tree ends | Process group | Stronger: `runtimes/host_mode/processes.rs` | all | try |
| Environment of a job | All of the daemon's | Without `KINHIN_*`: stronger | all | no |
| GitHub, GitLab, Gitea, Forgejo | Yes, on M only | Yes, `bootstrap/{github,gitlab,gitea}/host.rs` | all | try |
| GitLab under strict | Yes, on M only: its job can read a token that is good for more jobs | By name, `fleet/settings/unsupported.rs` | all | no |
| Bitbucket | Yes, on M only, its secret as an argument | Yes, `bootstrap/bitbucket/host.rs`, the secret on standard input. Refused on W: no checksum | L M | try |
| Bitbucket under strict | Yes, on M only: its job can read the secret | By name, `fleet/refusals.rs`. The other accounts run | all | no |
| Buildkite, Azure DevOps | Refused: the account has many repositories | The same | all | no |
| A sandbox around the agent | None | None | all | - |

On macOS a program that starts its own session and loses its parents gets away, in both. On Linux a host job runs as
kinhin's user, so it can read the token file and use Docker. A Mac has the Keychain for this. The consent, the
warnings and [the guide](../../runtimes.md#host-mode-on-a-linux-host) say so.

## 3. Tasks

| `isolation` and `runtime` | Swift (`Tasks/`) | Rust (`features/tasks/placement.rs`) | On | Mac |
|---|---|---|---|---|
| `none` on the host | `HostTaskExecutor` | Same on L, M. On W with PowerShell in a job object, see `features/tasks/host/powershell.rs` | L M W | no |
| `shared`, no runtime or `sandboxed` | `SandboxTaskExecutor` | Same, `features/tasks/sandbox.rs`. On M with the [helper](09-macos-helper.md) | L M | attacks tried on M 2026-12-24 |
| `strict` and `sandboxed` | `EphemeralUserTaskExecutor`, M only | L refused as in Swift. M: `features/tasks/sandbox_user.rs`, refused by name until the helper is there | M | try |
| `shared` and `docker` | `VMTaskExecutor`, hardened | Same | L M W | no |
| `tart`, `container` | `VMTaskExecutor` | By name on M, unavailable on L | M | try |
| `strict` and `docker` | L only | Same. On W by name | L | no |
| `profile`, `inspect_tls`, `allow_read`, hosts | `ConfigLoader+Tasks` | Checked and applied the same | L M | no |
| Secrets in private files, clean-up | `TaskSecretFiles` | Same | L M W | no |

Both accept `profile` together with `docker` or a VM and ignore it without a word. Better: refuse it in both.

## 4. The task sandbox and sandbox users

The rules are in `features/sandbox/`, for both systems. The attack tests passed on a Mac (a VM) on 2026-12-24. The code for a Mac is
there and tested with stand-ins, and every such run is refused by name until `kinhin-macos-helper` is beside kinhin: only
that can end what a run leaves behind and take `launchd` from it. How a Mac proves the rest is in
[09](09-macos-helper.md#the-sandbox-tests-on-a-mac). On Linux the attacks of `crates/kinhin-features/tests/sandbox_live` ran on 2026-12-24 as `nobody` on Ubuntu 24.04, in a cloud container, with
bubblewrap 0.9.0 and `srt` 0.0.83. All 18 tests passed: no decoy was read, nothing outside the run was written, reached
or left running. A listed and an unlisted host on the internet were not tried, because that machine only reaches it
through a proxy. A physical Linux machine was not attacked.

| Rule | Swift (`Sandbox/`) | Rust | On | Mac |
|---|---|---|---|---|
| What a task may write and read | `SandboxPolicy`, `SandboxReadRules` | Same, `policy.rs` | L M | no |
| Settings for `srt`, hosts, TLS | `SrtSettings` | Same, `settings.rs` | L M | no |
| `srt` 0.0.83, Node, `rg`, `bwrap`, `socat` found | `SandboxRequirements` | Same, with versions, `requirements.rs` | L M | no |
| Clean start, own IPC, refuses root | `SrtLauncher` | Same, `launch.rs` | L | no |
| A look from the inside before each run | None | Stronger: `self_check.rs` | L M | try on M |
| What is left behind is ended | `SandboxReaper` | L: also `srt` and `socat`, `reaper.rs`. M: the helper does it, and a run that it cannot clean up fails | L M | try on M |
| Seatbelt, no shared memory | `SrtLauncher` | Same, `seatbelt.rs` | M | try |
| launchd jobs of a task end | `SandboxLaunchdKeeper` | Same, `launchd.rs`. A run without `launchd` goes through the helper, or not at all | M | try |
| Consent to the sandbox of the own user | `OwnUserSandboxPolicy` | Same, `own_user.rs` | M | try |
| Environment hidden from other programs | `ProcessHardening`, `CKinhinSandbox` | Not hidden: a task as the own user is refused instead, see W2 | M | try |
| A new user for each strict task | `SandboxUser/` | Same, `users/`, see [below](#sandbox-users-in-rust) | M | try |

Windows has no sandbox in Swift, and none is planned.

### Sandbox users in Rust

`sudo kinhin sandbox install` makes the same users, files and rule for `sudo` as Swift, in the same places, and each reads
what the other wrote. What differs:

- Every strict run gets a user of its own. The older kind of run, which shares a few users (`KINHIN_SANDBOX_POOLED_USERS=1`), is not ported.
- Each slot has its own user number, so that two starts at the same time cannot get the same one. A slot is free again only when the user, its processes and its home were seen to be gone.
- A user whose kinhin has died is removed by the next one. Uninstalling removes the users of runs too, and refuses while one runs.
- Installing needs the helper beside kinhin. It does not copy Node, `rg` and `srt` into `/usr/local`, as Swift does: `kinhin sandbox status` names the command.
- Without a terminal, `reset --scope sandbox` uses `sudo -n`, and does not ask for a password in a window.

## 5. `runner_sandbox` and the runner outside

| Rule | Swift | Rust | On | Mac |
|---|---|---|---|---|
| `runner_sandbox` scripts | `Images/RunnerBootstrap/` | Same, `bootstrap/` | L M | try |
| In Docker it has no `SYS_ADMIN`, so it fails | `DockerRuntime` | Same | L M W | no |
| Strict Bitbucket: runner outside the guest | `Runtimes/OutsideRunner/` | Same, `outside/`, wired in `daemon/workshop/outside.rs`. On L it runs only in a trial | L M | try on M |
| Linux: bubblewrap, Landlock, disk, systemd | `OutsideRunnerLandlock` and others | Same, `outside/linux/`. Tried with `scripts/rust/outside-test.sh`. A new runner, sandbox and disk for each step, where Swift keeps the runner | L | no |
| Mac: Seatbelt profile, APFS disk | `OutsideRunnerSandbox` and others | Same rules, `outside/seatbelt.rs`, `outside/mac/`. What is left of a runner is found by what its sandbox may read, which `kinhin-macos-helper` asks macOS. A new runner, sandbox and disk for each step, as on L | M | try |
| Steps in a guest of their own | `Runtimes/StepEnvironment/` | Same: `outside/docker.rs`, `outside/tart.rs`, `outside/apple.rs`, and the guests themselves in `runtimes` | L M | try on M |
| Only pairs that were tried live | `StepPairings` | Same, `domain/step.rs`, asked by `fleet/refusals.rs` | all | no |

A Swift release refuses strict Bitbucket in Docker too: `StepPairings` has no live run of it. So Rust loses nothing in
use on Linux. On a Mac both serve it in Tart VMs and Apple containers. Those pairs are on the list because of live runs with
the Swift engine. The Rust engine has had none: [what is left](#what-is-left-of-package-9).

## 6. Tart and Apple container

Rust runs jobs in Apple containers on a Mac, with one or several pools. Fakes test the commands and the order of the checks,
and `scripts/rust/container-test.sh` passed on a Mac on 2026-12-24. A real `shared` job ran this way on 2026-12-25; no `strict` one has yet. On Linux and Windows
`container:` stays refused.

It runs them in Tart VMs too, macOS and Linux ones. Stand-ins for `tart` and `ssh` tested that. A Mac has run it since, with real `shared` jobs,
`scripts/rust/tart-test.sh` is there for that. Some keys are refused by name
([which](05-runtimes-images.md#tart-in-rust)). Also refused are, for Apple containers: `docker:` with a
cache, and `scale_set` together with `container.pools`. Rust
makes their images with `kinhin image prepare --container`, which a Mac has run since.

| Rule | Swift (`Runtimes/`) | Rust | On | Mac |
|---|---|---|---|---|
| Tart strict: sealed network, only DNS, DHCP | `TartNetwork` | Same, `runtimes/tart/network.rs`. Stronger: no start when the addresses of the Mac cannot be read | M | try |
| Tart strict: pinned SSH host key | `TartRuntime` | Same, `runtimes/tart/pins.rs`. Stronger: a stored key that was changed stops the connection, also when not strict | M | try |
| Tart strict: several runners in a macOS VM as separate users, without `sudo`, the Docker group and Tart's guest agent | `RunnerBootstrap+StrictGuest`, `StrictSharing` | Same, `bootstrap/vm.rs`, `bootstrap/vm/strict.rs`, `fleet/settings/density.rs`. A Linux VM, or one whose system is not known, gets one runner, as in Swift. Stronger: the script itself fails in a Linux VM | M | try |
| Tart strict: those runners reach no socket of each other, over IPv4 and IPv6 | `RunnerBootstrap+StrictGuestNetwork`, `Netgate.pl` | Same rules and gatekeeper, tried before any runner starts. Stronger: a VM without an address on `en0` or without a tool is an error | M | try |
| Tart strict: a finished runner's user goes while others work, else the VM goes | `FleetLifecycle+StrictGuest` | Same, `fleet/lifecycle/leavers.rs` | M | try |
| Tart: no clipboard and no sound of the Mac | `TartHostDevices` | Same, `runtimes/tart/provision.rs`. A strict VM never starts without these options | M | try |
| Tart strict: server that does not hold a runner to one job is refused | `StrictRefusal` (`oneJobServerInVM`) | Same, `fleet/refusals.rs`, asked again before a runner registers | M | no |
| Tart: a warm VM gets the job of an account whose own VM would be the same | `FleetEngine+Isolation` | `fleet/warm.rs`. Stronger: used once, by such an account only, and gone after a restart. Swift gives a strict one to others too | M | no |
| Tart and Apple strict: Bitbucket's runner outside the VM, each step in a new one | `TartRuntime+OutsideRunner`, `AppleContainerRuntime+OutsideRunner` | Same, `runtimes/tart/outside.rs`, `runtimes/apple/outside.rs` | M | try |
| Apple strict: firewall in the init image, probed from inside before a job | `GuestFirewall/` | Same, `runtimes/firewall/init_image.rs`, `runtimes/firewall.rs` | M | try |
| Apple strict: kernel arguments, own network | `StrictKernelSurface` | Same, `runtimes/firewall/kernel.rs`, `runtimes/networks.rs` | M | try |
| Apple strict: no `docker: true`, no wider flags | `StrictRefusal` | Same, `runtimes/apple/refusal.rs`, asked by the fleet and again by the runtime | M | try |

## 7. App, command line and doctor

| Part | Swift | Rust and Flutter | On | Mac |
|---|---|---|---|---|
| Isolation page | `kinhin-app/UI/SwiftUI/Isolation` | `app/`: made, with `isolation_status` | all | try |
| `isolation_status` in RPC | In the app itself | Made, `daemon/service/isolation.rs` | all | no |
| Own-user consent in RPC | In the app itself | Made, `allow_own_user_sandbox` | M | try |
| `kinhin sandbox status` | M only, about the users | On all, about the task sandbox, and on M the users | all | no |
| The other 5 `kinhin sandbox` commands | `Sources/kinhin` | Same, `cli/commands/sandbox/` | M | try |
| `kinhin reset --scope sandbox` | `Sources/kinhin` | Same, `daemon/reset/sandbox.rs` | M | try |
| Doctor: sandbox, security, host mode | `kinhin doctor` | Same, `daemon/doctor/isolation.rs` | all | no |
| Doctor: tasks that cannot run | None | Stronger: `blockedTasks` | all | no |
| A wizard learns that `strict` refuses | `StrictRefusal` | Same, `strictRefusal` of `forge_probe` | all | no |
| Doctor: Apple container | `kinhin doctor` | Same, `daemon/doctor/container.rs`. Not its Docker Hub cache, which is not there, nor its kernel and how it was installed | M | try |
| Doctor: sandbox user | `kinhin doctor` | Same, `sandboxUser` | M | try |
| Doctor: command line tools (`clt`) | `kinhin doctor` | A row, which is only bad while Tart is missing | M | try |

## Weaker than Swift

Fix these first. No setting was found that Rust ignores silently and Swift does not.

- **W1. A strict account could get a host runner that keeps its credential. Done.** `crates/kinhin-fleet/src/refusals.rs` refuses it until the
  server has shown that it limits a runner to one job, with the words of Swift in the status and the log. A server that was never read counts as
  one that does not. It is read again every ten minutes, and right before each such runner registers. The runner registers with `--ephemeral`, and does not
  start when the server ignores that. Swift never passes `--ephemeral` on the host (`HostRuntime+Gitea.swift:13`), so there the hole is still open.
  Left: an idle host runner that an older build registered without `--ephemeral`, on a server that could limit it, stays until its next job is over.
- **W2. On a Mac other programs of the user can read the daemon's environment.** Swift prevents it
  (`Sources/kinhin/KinhinCLI.swift:43`) with calls that need unsafe code. In Rust a task that runs as the own user is refused while kinhin was started with a
  variable that is not known to be harmless, and the reason names it (`features/sandbox/own_user.rs`). So no task can read a token there. Other programs of the user
  still can. [09](09-macos-helper.md#the-environment-of-kinhin-itself) says how to hide it.
- **W3. Doctor could say `ready` though a sandboxed task cannot run.** Done: `ready` is false while a task or an
  account cannot run, and `blockedTasks` and `security` say why.
- **W4. A container without a record counted as `shared`. Done:** it counts as `none` when an account asks for `none`.
- **W5. Strict Docker on macOS and Windows was tried at each start. Done:** it is refused in the plan, and named once.

## Work packages

In this order. "Tried here" means on this Linux machine. Sizes: S, M, L.

| # | Package | Size | After | Crate | Tried here |
|---|---|---|---|---|---|
| 1 | W1, W4, W5: refusals in the plan. **Done** | S | - | `fleet` | Yes, really |
| 2 | Task sandbox on Linux: done, and attacked | M | - | `features` | Yes, really |
| 3 | Doctor sections and `isolation_status`: made (W3), with the app's client. **Done** | S | 2 | `app/` | Yes |
| 4 | Host mode for GitLab and Bitbucket. **Done**, with stand-ins only. Buildkite and Azure DevOps cannot have it | M | 1 | `bootstrap`, `runtimes`, `fleet` | Needs accounts |
| 5 | `docker.disk_gb` and the isolation of `projects`. **Done**. Their images and cache come with Tart, package 8 | M | 1 | `runtimes`, `images`, `fleet` | Yes |
| 6 | Outside runner on Linux: made and wired, for a trial only. [What is left](#what-is-left-of-package-6) | L | 2 | `outside`, trait in `runtimes`, `fleet`, `cli` | All but Bitbucket |
| 7 | Mac: task sandbox, users, `kinhin sandbox`: made, with the helper, and its tests passed in a VM with macOS (2026-12-24). Left: W2 | L | 2 | macOS helper, `features`, `cli` | With stand-ins |
| 8 | Apple container, then Tart: made. Left: [real strict jobs](macos-windows-test-plan.md#59-apple-container-and-tart) | L | 5 | `runtimes`, `images`, `fleet` | Pure parts |
| 9 | Outside runner on a Mac: made and wired. [What is left](#what-is-left-of-package-9) | L | 6, 8 | `outside`, macOS helper | With stand-ins |
| 10 | Windows: tasks with `isolation: none`. **Done**, not tried on a real Windows | S | - | `features` | Windows CI |

- `fleet` may not use `outside` ([rust-core](rust-core.md)). It reaches it through the trait in `runtimes`.
- Package 6 stays refused under strict until a real Bitbucket run, as in Swift.
- Package 7 keeps to the closed list of methods in [09](09-macos-helper.md). It is X6 in [open work](rust-open-work.md).
- [13](13-linux-host.md) and [14](14-windows-host.md) stay the plans for those hosts.

### What is left of package 6

A Bitbucket account under strict is refused by name, with the code `outsideRunner`, and the other accounts run. A debug build
with `KINHIN_TRIAL_BITBUCKET_DOCKER=1` serves it on Linux, for the live run.

`scripts/rust/outside-test.sh` ran on 2026-12-24 on Ubuntu 24.04, with the real bubblewrap 0.9.0, Landlock, `fuse2fs` 1.47
and Docker, and stand-ins for Bitbucket's server and runner. Its 5 tests passed as root and as `nobody`, each with and
without a real `systemd --user`:

- The output and the exit code of a step arrive. `docker.disk_gb` is the size of its disk, and a full disk fails the step.
- Of three steps one failed, one was cancelled and one passed. None found a file, process or variable of the one before.
- A daemon that starts again finds the runner. After a killed helper the next removal takes everything away.

**One step per runner.** The sandbox mounts each folder of the runner onto itself, so that none can become a link. The runner
then cannot delete and remake it between two steps, and a second step was refused. Now the helper ends the runner after each
step, deletes its container and disk, and starts another with the same registration. The instance stays, because Bitbucket
fails a step at once when no runner is online. The next step started about 5 seconds later in the trial. If anything cannot
be deleted, the helper ends and the fleet replaces the instance. Swift still refuses the second step.

**Rules of the unit** (`outside/systemd.rs`), which `systemd-run --user --collect` makes for each instance:

- Its name is `kinhin-outside-<id>.service`, with `KillMode=control-group`, so nothing of a helper outlives it. It has a
  control group of its own, so a restart of the daemon does not end it.
- The credential comes over a FIFO as its standard input, never in the unit, a variable or the journal. Its output is dropped
  and its errors go to the helper's log. Of the daemon's variables it gets a fixed list.
- No `NoNewPrivileges`: an ordinary user mounts the disk with `fusermount3`, which is setuid.
- An ordinary user needs `loginctl enable-linger`, else systemd ends the units at logout, and may use Docker.
- Ubuntu 23.10 and later need the AppArmor profile for bubblewrap in [tasks](../../tasks.md). Without it the start fails
  with what bubblewrap said.

Left, in this order:

1. A real Bitbucket run with Atlassian's runner. Only that run may put the pair on the list. It has to show that the runner
   accepts folders it cannot remove, that Bitbucket has the result before `Finished executing step.` is logged, and that no
   step is lost that Bitbucket hands over just before the runner ends.
2. ~~Attacks from a hostile step and from a runner that was taken over.~~ Done (2026-12-26, approved to run in the cloud
   container against a fake Bitbucket). `crates/kinhin-cli/tests/outside/hostile.rs` has eight of them, run by
   `KINHIN_OUTSIDE_ATTACKS=1 scripts/rust/outside-test.sh`: root in a step cannot reach the machine, links and special
   files lead nowhere, a taken-over runner stays in its sandbox, the way to Bitbucket leads nowhere else, the runner's
   own calls get it nothing else, a flood stays small, what a step leaves does not stop the next one, and a clinging
   runner ends with the instance. Each pairs the attack from inside the sandbox against the same attack from an
   unconfined control container, so a pass means the sandbox held, not that the attack was impossible. The one real
   finding was the relay: it would dial RFC 5737 TEST-NET addresses. `address.rs` now refuses them. (Strict mode still
   stays refused by name on every host; this only verifies the isolation that mode would use.)
3. A run on a machine that booted with systemd, with a restart of the daemon and a logout, and with AppArmor's limit on.

### What is left of package 9

Everything was tested with stand-ins for `tart`, `ssh`, `container`, `hdiutil`, `sandbox-exec` and Atlassian's runner, on Linux
and in GitHub's macOS check. Nobody has tried it on a real Mac. Left, in this order:

1. A real step on a Mac against Bitbucket, in a macOS VM, a Linux VM and an Apple container: M78 and M79 in the
   [test plan](macos-windows-test-plan.md#59-apple-container-and-tart).
2. The attacks of `crates/kinhin-cli/tests/outside/hostile.rs` against the Seatbelt sandbox. They only run on Linux so far.
3. Whether a helper that Swift started is stopped by Rust, and the reverse. Both read the same `spec.json` and `state.json`.

## What this Linux machine can try

- Tried by hand as the user `nobody`: `srt` 0.0.83 from npm with bubblewrap 0.9.0 and socat 1.8.0.0. A command wrote in
  its folder. It could not write beside it, read a denied file, connect directly, or open a Unix socket.
- Not installed: `bwrap`, `socat`, `srt`, `fuse2fs`, `swift`. The first three were unpacked in `/tmp` and removed.
- The session is root, and the task sandbox refuses root. `scripts/rust/sandbox-test.sh` attacks it as an ordinary user.
  The tools were unpacked in a folder of their own for that.
- Landlock (version 7), user namespaces and Docker are here. `/dev/kvm` is not, so no VM can start.
