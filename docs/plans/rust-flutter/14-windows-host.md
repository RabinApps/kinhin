# 14 Windows host

> **Phase:** P8 · **Status:** Started: host mode, in part, and Windows containers · **Blocked by:** 12 · **Blocks:** none · **Gate:** G7
> **Primary sources:** none in Swift for the platform; `Runtimes/HostRuntime/` (per-forge host agents) and `Runtimes/Docker*` for the behavior; [windows-vms-apple-silicon.md](../windows-vms-apple-silicon.md) is separate and out of scope
> **Destination:** `kinhin-runtimes` providers (`::docker`, `::host`), `kinhin-daemon` service and named-pipe RPC, MSI

## Goal
Run the fleet on a Windows host in **Docker**, with Linux or Windows containers, and in **host mode**, and ship the Flutter app, daemon and CLI on Windows.

**Non-goals:** any Windows VM provider for now (Hyper-V VMs, which come after Windows containers, a WSL2 provider, Windows guests on Apple Silicon). VMs are a later sub-plan behind the same `Runtime` trait.

## Keep / replace
| Item | Fate |
|---|---|
| Docker provider (from [05](05-runtimes-images.md)) | Reused, running Linux containers through Docker Desktop, or [Windows containers](#windows-containers) |
| Host provider (from [05](05-runtimes-images.md)) | Extended: Windows runner agents, process tree and paths |
| Credential backend: Credential Manager | From [03](03-core-config-state.md), done. It is closed to a network logon, so the daemon runs while the user is signed in |
| Windows service and named-pipe RPC | New in `kinhin-daemon`. The service is a task of the Task Scheduler for the signed-in user ([08](08-cli.md#the-daemon-on-windows)) |

## Interfaces and contracts
- RPC is identical. The transport is a named pipe whose ACL equals the Unix socket's `0600` rule. Config lives under `%LOCALAPPDATA%`.
- Host mode keeps today's rules: opt-in per route, `consent: true`, repo-scoped accounts, never a default or a fallback, refused under `isolation: strict`.
- Host mode runs no shell of its own ([05](05-runtimes-images.md#host-mode-in-rust)). What a step runs in is up to the workflow.
- Docker on Windows means Linux containers unless `docker.platform` is `windows/amd64`. WSL2 is only what Docker Desktop runs on, not a kinhin provider.
- A config that asks for a runtime Windows does not have (`tart`, `container`) is refused with a message that names the ones it has.

## Work breakdown
1. Support matrix (Windows 10, 11, Server; x64, arm64; Docker Desktop versions; which forges ship a Windows runner) and CI machines, including one that can run Linux containers. Exit: documented, CI on one client and one server. Test: CI.
2. Named-pipe RPC (written, [rpc-protocol.md](../../rpc-protocol.md#the-named-pipe-on-windows)) and Windows service. Exit: contract suite green on Windows; another user is refused on the pipe. Test: contract suite.
3. Process and path handling differences (shell, signals, file locking, long paths). Exit: core parity suites green. Test: `kinhin-core` suite on Windows.
4. Docker-backed fleet on Windows. Exit: provider conformance green and jobs run for every forge that Docker serves on Linux. Test: conformance suite, Windows Docker e2e.
5. Host agents: install and verify each forge's Windows runner by SHA-256, register, run one job, scrub the work folder. Exit: a job runs per supported forge. Test: Windows host e2e per forge. Bitbucket is refused: nothing vouches for its archive for Windows. `kinhin setup repair host-agent` installs the runners of Gitea, Forgejo, GitHub and GitLab; the one of Gitea registers and starts. No real job ran on Windows yet. Gitea publishes no runner for Windows on ARM, so host mode is refused there; GitHub does.
6. Host teardown: every process a job starts belongs to one Job Object and ends with it, on finish, cancel, timeout and daemon restart. Exit: no process is left behind. Test: host e2e with a job that starts detached children. Written and tested with real processes; tried with a real job on Linux only.
7. `kinhin doctor` and setup on Windows (Docker missing, stopped or in Windows-container mode; agent missing). Exit: each state has a message and a fix. Test: unit tests with fakes, e2e for Docker stopped.
8. MSI, winget and the Flutter Windows app. Exit: clean install, upgrade and uninstall; a failed upgrade rolls back; app runs. Test: packaging smoke tests, app `integration_test`.
9. [Windows containers](#windows-containers). Exit: a GitHub job runs in one on Windows 11 and on Windows Server. Test: unit and engine tests with stand-ins, the scripts in a real PowerShell on Windows CI, `windows_live` with a real Docker. `scripts/rust/windows-container-test.sh` runs real jobs of a Gitea. Written. Both pass on GitHub's Windows Server machine; no job of GitHub has run, and no Windows 10 or 11 PC has tried it.

## Windows containers
The first step towards jobs on Windows that are kept from the PC. Swift has nothing like it. The user's side is in [runtimes.md](../../runtimes.md#windows-containers).

- **Where the code is.** `DockerPlatform` in `kinhin-domain` says which kind of container it is. `crates/kinhin-runtimes/src/docker/windows.rs` has the arguments for Docker, and `crates/kinhin-bootstrap/src/windows.rs` with `scripts/windows/*.ps1` starts the runner.
- **Always `--isolation hyperv`**, also on Windows Server, where Docker's default shares the kernel of the host. Microsoft calls only Hyper-V isolation a security boundary.
- **Refused by `strict`**: nothing keeps a job from the PC and its network, as the firewall for containers is for Linux.
- **Every forge but Bitbucket, one runner in a container.** Bitbucket publishes no checksum of its runner for Windows. Several runners in one container need users and a sandbox, which are for Linux.
- **Images.** `kinhin image prepare --docker` starts a container, runs the scripts of `kinhin-bootstrap/src/windows_image.rs` in it, stops it and commits it: Docker cannot commit a Hyper-V container that runs. Server Core has no Git and no Node.js, so they are added.
- **In the app** the Docker card and the wizard offer the platform on an x64 PC. A change between Linux and Windows resets the image and its base, because an image is of one system.
- **Scripts go in as base64 on standard input**: arguments can be read by every user of the PC, and PowerShell reads standard input in the code page of the console.
- **The runner is the newest release, checked by its published SHA-256.** GitHub refuses old ones, so no version is pinned.
- **Not there:** managed toolchains in the image, tasks, benchmarks, live logs of a runner outside, ARM64 containers (Docker has none).
- **License, still open.** Alex reads Microsoft's terms so that CI counts as the test and development use that they allow on Windows 10 and 11 (2026-12-26). Nobody has confirmed that in the full license text. Do it before a release offers this.

## Test migration
Windows variants of the contract, conformance and packaging suites are new. Coverage and the happy and unhappy e2e cases follow [test-strategy.md](test-strategy.md); the Windows columns there are this plan's.

## Shadow, cutover and rollback
New platform; beta first. Rollback is not shipping.

## Risks
| Risk | Mitigation |
|---|---|
| Hosted Windows CI runners may be unable to run Linux containers | Settle it in step 1; plan for a self-hosted Windows machine with Docker Desktop |
| Host jobs have no isolation and the machine is not reset | Same consent and scoping rules as on macOS; Job Objects end leftovers; documented in the Windows guide |
| The license of the Windows images may not allow CI on Windows 10 and 11 | Confirm it before a release; Windows Server has terms of its own |
| A forge has no Windows runner | Step 1 lists it; host mode refuses that forge with a clear message |
| Antivirus and SmartScreen friction | Signing plan from [11](11-packaging-release.md) |

## Definition of done
- [ ] G7 criteria in [README.md](README.md#7-gates) shown in CI.
- [ ] Every Windows cell of the e2e matrix in [test-strategy.md](test-strategy.md) passes, happy and unhappy.
- [ ] Docs for Windows hosts written, with host mode's lack of isolation stated.

**Open questions:**
- Does the license of the Windows container images allow CI on Windows 10 and 11? Alex says yes; confirm it in the full text ([Windows containers](#windows-containers)).
- Docker Engine without Docker Desktop.
