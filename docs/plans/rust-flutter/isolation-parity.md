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
| `docker.disk_gb`: the disk of a strict Bitbucket runner, never the plan | `OutsideRunnerDiskLimit` | Accepted, and waits for that runner | L | no |
| No host mount, no Docker socket | `DockerRuntime` | Same | L M W | no |
| gVisor (`docker.runtime_sandbox`) | `ContainerSandbox` | Same, `runtimes/sandbox.rs` | L | no |
| Warnings for old Docker and runc | `DockerVersions` | Same, `runtimes/docker/versions.rs` | L M W | no |
| Strictest level wins, one runner each, no sudo | `IsolationPolicy` | Same, `domain/{isolation,route}.rs` | all | no |
| One job for each strict container | `Fleet/FleetEngine+Isolation` | Same, `fleet/lifecycle.rs` | L | no |
| Private forge under strict | `StrictRefusal`, not with a host route | Only Docker refused with a host route: `fleet/refusals.rs` | L | no |
| `isolation` of `projects` | `IsolationPolicy` | Same, `config/isolation.rs` | all | no |
| Toolchain cache and images of `projects` | Only for Tart VMs: `FleetEngine+ProjectImages`. Docker ignores them | By name, `fleet/settings/unsupported.rs` | M | yes |

By forge, under strict in Docker: GitHub, Gitea, Forgejo, GitLab, Azure DevOps and Buildkite have the rules of Swift
(one job, and a credential the job cannot read). The scripts are tested against `crates/kinhin-bootstrap/tests/golden/`.
Bitbucket is refused by name.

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
| Bitbucket under strict | Yes, on M only: its job can read the secret | By name, `fleet/settings/unsupported.rs` | all | no |
| Buildkite, Azure DevOps | Refused: the account has many repositories | The same | all | no |
| A sandbox around the agent | None | None | all | - |

On macOS a program that starts its own session and loses its parents gets away, in both. On Linux a host job runs as
kinhin's user, so it can read the token file and use Docker. A Mac has the Keychain for this. The consent, the
warnings and [the guide](../../runtimes.md#host-mode-on-a-linux-host) say so.

## 3. Tasks

| `isolation` and `runtime` | Swift (`Tasks/`) | Rust (`features/tasks/placement.rs`) | On | Mac |
|---|---|---|---|---|
| `none` on the host | `HostTaskExecutor` | Same on L, M. On W with PowerShell in a job object, see `features/tasks/host/powershell.rs` | L M W | no |
| `shared`, no runtime or `sandboxed` | `SandboxTaskExecutor` | L: `features/tasks/sandbox.rs`. M by name | L M | try on M |
| `strict` and `sandboxed` | `EphemeralUserTaskExecutor`, M only | L refused as in Swift, M by name | M | build, try |
| `shared` and `docker` | `VMTaskExecutor`, hardened | Same | L M W | no |
| `tart`, `container` | `VMTaskExecutor` | By name on M, unavailable on L | M | try |
| `strict` and `docker` | L only | Same. On W by name | L | no |
| `profile`, `inspect_tls`, `allow_read`, hosts | `ConfigLoader+Tasks` | Checked and applied the same, L only | L M | no |
| Secrets in private files, clean-up | `TaskSecretFiles` | Same | L M W | no |

Both accept `profile` together with `docker` or a VM and ignore it without a word. Better: refuse it in both.

## 4. The task sandbox and sandbox users

The rules are in `features/sandbox/`, for both systems. Only Linux runs tasks with them so far. The attacks of
`crates/kinhin-features/tests/sandbox_live` ran on 2026-12-24 as `nobody` on Ubuntu 24.04, in a cloud container, with
bubblewrap 0.9.0 and `srt` 0.0.83. All 18 tests passed: no decoy was read, nothing outside the run was written, reached
or left running. A listed and an unlisted host on the internet were not tried, because that machine only reaches it
through a proxy. A physical Linux machine was not attacked.

| Rule | Swift (`Sandbox/`) | Rust | On | Mac |
|---|---|---|---|---|
| What a task may write and read | `SandboxPolicy`, `SandboxReadRules` | Same, `policy.rs` | L M | no |
| Settings for `srt`, hosts, TLS | `SrtSettings` | Same, `settings.rs` | L M | no |
| `srt` 0.0.83, Node, `rg`, `bwrap`, `socat` found | `SandboxRequirements` | Same, with versions, `requirements.rs` | L M | no |
| Clean start, own IPC, refuses root | `SrtLauncher` | Same, `launch.rs` | L | no |
| A look from the inside before each run | None | Stronger: `self_check.rs` | L | no |
| What is left behind is ended | `SandboxReaper` | L: also `srt` and `socat`, `reaper.rs`. M missing | L M | try on M |
| Seatbelt, no shared memory | `SrtLauncher` | Missing | M | build, try |
| launchd jobs of a task end | `SandboxLaunchdKeeper` | Missing | M | build, try |
| Consent to the sandbox of the own user | `OwnUserSandboxPolicy` | Missing | M | build, try |
| Environment hidden from other programs | `ProcessHardening`, `CKinhinSandbox` | **Missing**, see W2 | M | build, try |
| A new user for each strict task | `SandboxUser/` | Missing | M | build, try |

Windows has no sandbox in Swift, and none is planned.

## 5. `runner_sandbox` and the runner outside

| Rule | Swift | Rust | On | Mac |
|---|---|---|---|---|
| `runner_sandbox` scripts | `Images/RunnerBootstrap/` | Same, `bootstrap/` | L M | try |
| In Docker it has no `SYS_ADMIN`, so it fails | `DockerRuntime` | Same | L M W | no |
| Strict Bitbucket: runner outside the guest | `Runtimes/OutsideRunner/` | Made for L in `outside/`, but nothing uses it: still refused by name | L M | try on M |
| Linux: bubblewrap, Landlock, disk, systemd | `OutsideRunnerLandlock` and others | Same, `outside/linux/`. Landlock was tried, the others only with stand-ins | L | no |
| Steps in a guest of their own | `Runtimes/StepEnvironment/` | Docker: `outside/docker.rs`, `runtimes/docker/step.rs`. Tart and Apple missing | L M | try on M |
| Only pairs that were tried live | `StepPairings` | Same, `domain/step.rs`. The fleet does not ask it yet | all | no |

A Swift release refuses strict Bitbucket in Docker too: `StepPairings` has no live run of it. So Rust loses nothing in
use on Linux. On a Mac it does: Tart and Apple container are on the list.

## 6. Tart and Apple container

Rust refuses both by name, in `fleet/settings/unsupported.rs`.

| Rule | Swift (`Runtimes/`) | Rust | On | Mac |
|---|---|---|---|---|
| Tart strict: sealed network, only DNS, DHCP | `TartNetwork` | Missing | M | try |
| Tart strict: pinned SSH host key | `TartRuntime` | Missing | M | try |
| Tart strict: runners as separate users | `FleetLifecycle+StrictGuest` | Missing | M | try |
| Apple: firewall in the init image | `GuestFirewall/` | Missing | M | try |
| Apple: kernel arguments, own network | `StrictKernelSurface` | Only `runtimes/networks.rs`, unused | M | try |
| Apple strict: no `docker: true`, no wider flags | `StrictRefusal` | Missing | M | try |

## 7. App, command line and doctor

| Part | Swift | Rust and Flutter | On | Mac |
|---|---|---|---|---|
| Isolation page | `kinhin-app/UI/SwiftUI/Isolation` | `app/`: made, with `isolation_status` | all | try |
| `isolation_status` in RPC | In the app itself | Made, `daemon/service/isolation.rs` | all | no |
| Own-user consent in RPC | In the app itself | By name | M | consent |
| `kinhin sandbox status` | M only, about the users | On all, about the task sandbox | all | no |
| The other 5 `kinhin sandbox` commands | `Sources/kinhin` | By name | M | build, try |
| `kinhin reset --scope sandbox` | `Sources/kinhin` | By name, `daemon/reset.rs` | M | try |
| Doctor: sandbox, security, host mode | `kinhin doctor` | Same, `daemon/doctor/isolation.rs` | all | no |
| Doctor: tasks that cannot run | None | Stronger: `blockedTasks` | all | no |
| A wizard learns that `strict` refuses | `StrictRefusal` | Same, `strictRefusal` of `forge_probe` | all | no |
| Doctor: sandbox user, Tart, Apple container | `kinhin doctor` | Only named in `notChecked` | M | try |

## Weaker than Swift

Fix these first. No setting was found that Rust ignores silently and Swift does not.

- **W1. A strict account could get a host runner that keeps its credential. Done.** `crates/kinhin-fleet/src/refusals.rs` refuses it until the
  server has shown that it limits a runner to one job, with the words of Swift in the status and the log. A server that was never read counts as
  one that does not. It is read again every ten minutes, and right before each such runner registers. The runner registers with `--ephemeral`, and does not
  start when the server ignores that. Swift never passes `--ephemeral` on the host (`HostRuntime+Gitea.swift:13`), so there the hole is still open.
  Left: an idle host runner that an older build registered without `--ephemeral`, on a server that could limit it, stays until its next job is over.
- **W2. On a Mac other programs of the user can read the daemon's environment.** Swift prevents it
  (`Sources/kinhin/KinhinCLI.swift:43`), Rust has nothing. It matters when a token is in the environment.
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
| 3 | Doctor sections and `isolation_status`: made (W3). The app client is missing | S | 2 | `app/` | Yes |
| 4 | Host mode for GitLab and Bitbucket. **Done**, with stand-ins only. Buildkite and Azure DevOps cannot have it | M | 1 | `bootstrap`, `runtimes`, `fleet` | Needs accounts |
| 5 | `docker.disk_gb` and the isolation of `projects`. **Done**. Their images and cache come with Tart, package 8 | M | 1 | `runtimes`, `images`, `fleet` | Yes |
| 6 | Outside runner on Linux: the crate is made, [its wiring](#what-is-left-of-package-6) is missing | L | 2 | `outside`, trait in `runtimes`, `fleet`, `cli` | All but Bitbucket |
| 7 | Mac: task sandbox, users, `kinhin sandbox`, W2 | L | 2 | macOS helper, `features`, `cli` | Pure parts |
| 8 | Apple container, then Tart | L | 5 | `runtimes`, `images`, `fleet` | Pure parts |
| 9 | Outside runner on a Mac | L | 6, 8 | `outside`, macOS helper | No |
| 10 | Windows: tasks with `isolation: none`. **Done**, not tried on a real Windows | S | - | `features` | Windows CI |

- `fleet` may not use `outside` ([rust-core](rust-core.md)). It reaches it through the trait in `runtimes`.
- Package 6 stays refused under strict until a real Bitbucket run, as in Swift.
- Package 7 keeps to the closed list of methods in [09](09-macos-helper.md). It is X6 in [open work](rust-open-work.md).
- [13](13-linux-host.md) and [14](14-windows-host.md) stay the plans for those hosts.

### What is left of package 6

1. The hidden commands `__outside-runner`, `__outside-runner-relay` and `__outside-runner-exec` in `kinhin-cli`. Their
   work is in `outside/linux/{helper,sockets,confine}.rs`. The first one also needs its own session, its end on SIGTERM,
   and a log.
2. The trait in `runtimes`, and the runner of an instance behind it: start, health, log, teardown, and adoption when the
   daemon starts again. `outside/linux/control.rs` does each of these for one instance.
3. The refusal in `fleet/refusals.rs`, with the words of `Config/OutsideRunners.swift` and by `StepPairings`. Today
   `fleet/settings/unsupported.rs` refuses the config as a whole.
4. Doctor: the programs and settings of `missingDockerPrerequisite` (`Runtimes/OutsideRunning.swift`).
5. A try with real bubblewrap, `fuse2fs`, systemd and Docker, then attacks from a hostile step, then a real Bitbucket
   run. Only that run may put the pair on the list.

## What this Linux machine can try

- Tried by hand as the user `nobody`: `srt` 0.0.83 from npm with bubblewrap 0.9.0 and socat 1.8.0.0. A command wrote in
  its folder. It could not write beside it, read a denied file, connect directly, or open a Unix socket.
- Not installed: `bwrap`, `socat`, `srt`, `fuse2fs`, `swift`. The first three were unpacked in `/tmp` and removed.
- The session is root, and the task sandbox refuses root. `scripts/rust/sandbox-test.sh` attacks it as an ordinary user.
  The tools were unpacked in a folder of their own for that.
- Landlock (version 7), user namespaces and Docker are here. `/dev/kvm` is not, so no VM can start.
