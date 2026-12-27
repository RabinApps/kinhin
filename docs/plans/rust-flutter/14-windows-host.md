# 14 Windows host

> **Phase:** P8 · **Status:** Started ahead of 12: the daemon as a task, the MSI, host mode in part, Windows containers, and Hyper-V VMs without a Windows in them so far · **Blocked by:** 12 · **Blocks:** none · **Gate:** G7
> **Primary sources:** none in Swift for the platform; `Runtimes/HostRuntime/` (per-forge host agents) and `Runtimes/Docker*` for the behavior; [windows-vms-apple-silicon.md](../windows-vms-apple-silicon.md) is separate and out of scope
> **Destination:** `kinhin-runtimes` providers (`::docker`, `::host`), `kinhin-daemon` service and named-pipe RPC, MSI

## Goal
Run the fleet on a Windows host in **Docker**, with Linux or Windows containers, and in **host mode**, and ship the Flutter app, daemon and CLI on Windows.

**Next, not needed for G7:** [Hyper-V VMs](#hyper-v-vms), behind the same `Runtime` trait.

**Non-goals:** a WSL2 provider, Windows guests on Apple Silicon.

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
H. [Hyper-V VMs](#hyper-v-vms), in the four steps of that section. Steps 1 and 2 are written. Test: `hyperv` in the tests of `kinhin-runtimes`: the logic with a stand-in, the scripts in a real PowerShell on Windows CI with stand-ins for Hyper-V's commands, and `hyperv::live` with a real Hyper-V, which passes on GitHub's Windows Server machine for a VM without a Windows in it.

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

## Hyper-V VMs
The step after Windows containers: a full Windows for each job, as Tart gives on a Mac. The user's side is in [runtimes.md](../../runtimes.md#hyper-v-vms).
**Written so far:** `HyperVMachines` in `kinhin-runtimes`, which makes, starts, lists and removes the VMs and runs scripts in them, the fleet that runs
GitHub's jobs in them, rules that keep a VM off the network, and `kinhin image prepare --hyperv`, which makes a base disk. **No VM with a Windows in it has run yet**, so no job has either.

**What the host needs**
- Windows 10 or 11 Pro, Enterprise or Education, or Windows Server, with Hyper-V and its PowerShell module. Windows Home has no Hyper-V.
- A user in the group *Hyper-V Administrators*, so that the daemon needs no elevation. The membership counts after the next sign-in.
- A virtual switch. Windows 10 and 11 make the *Default Switch*; on Windows Server one has to be made.
- Memory for each VM as long as it runs, and a base disk with an installed Windows.

**Provider interface**
- `HyperVMachines` is a `Runtime` with the id `hyperV`, and it passes the shared conformance suite. The RPC schema comes from Swift, which has no such id. Clients
  get it as an unknown runtime, which both sides of the protocol pass on as text.
- Everything goes through Windows PowerShell: the Hyper-V module for the VMs, and PowerShell Direct for scripts in them, which needs no network and no SSH.
  Calling Hyper-V's own API would need unsafe code.
- The scripts are fixed texts in `crates/kinhin-runtimes/src/hyperv/scripts/`. Names, paths, the password and the script for the VM go beside them as JSON on
  standard input. So nothing needs quoting, and no secret is in an argument or in a script that Windows may log.
- No VM listed must mean that there is none. Some versions of `Get-VM` are said to list nothing for a user without the rights, so every script checks them first.

**Throwaway VMs**
- Each has a differencing disk, which holds only what the job changes. Making one copies nothing. The base disk must not change while such disks exist.
- No checkpoints, no saved memory, fixed memory, and no start with the PC.
- A VM is kinhin's when its files are in kinhin's folder. The name alone does not count: another tool can use it.
- `Remove-VM` leaves the disk, so the folder of the VM goes after it. What a crash leaves is a stopped VM, which gets its settings again or is removed, or a folder
  without a VM, which `sweep_leftovers` removes once it is old enough.

**In a fleet**
- `hyperv:` in the config names the base disk and the size. Only the Rust loader knows it, and only on Windows.
- The password of the Windows in the VMs is with the tokens, as `hyperv:guest`. `kinhin auth set --hyperv` stores it in this process, not through the daemon, whose
  method for tokens knows only forges and webhooks. Every script reads it anew, so a fleet that runs needs no restart.
- The runner starts as a scheduled task in the VM, because what a PowerShell Direct session starts may end with it. The task has no limit on its time and runs as the
  same user without a password (S4U). The JIT config goes through a file that is deleted before the runner starts.
- A VM takes all its memory, so the pool never has more VMs than fit, and it does not borrow from others.
- Refused by name: other forges, several runners in a VM, `runner_sandbox`, `strict`. Benchmarks and tasks do not know these VMs, and of `kinhin image` only `prepare`.

**Rules that keep a VM off the network** (step 3; `strict` stays refused)
- They are extended port ACLs in the Hyper-V switch, which is on the PC. An administrator in the VM cannot change them.
- Closed in both directions: the ranges that strict containers close (`firewall/main.go`), the PC's own networks, which can be public, and all of IPv6.
  Open: names and DHCP at the PC's address on the switch, and the public internet over IPv4.
- `walls.ps1` unplugs the adapter, removes old rules, adds the new ones and counts them. Only then the VM is connected and started. Any error means no VM. The
  adapter also gets the guards against forged MAC addresses, DHCP servers and routers.
- The VM's notes say that it is strict, so a later kinhin knows it too. Before anything runs in it, a script inside tries ports 135 and 445 of the gateway and the PC.
  An answer, also a refusal, means that the VM is not used. A PC whose firewall drops these packets looks the same as rules that hold, so the probe is a second
  look and no proof.
- Only a setting that the tests use turns this on (`HyperVSettings::tries_strict`). The fleet and the runtime both refuse `strict`.
- The attack test (`hyperv::attack`) runs in CI on GitHub's Windows machine: a small Linux guest tries TCP, UDP and ping to the PC, a second VM and IPv6, first without
  the rules. A target that it cannot reach then would prove nothing.
- Not covered by CI: the Default Switch, which Windows Server does not have and whose address changes at a restart; the probe, which needs a Windows in the VM.
- **A known gap: a strict VM can pose as the PC to other VMs on the switch.** The rules see addresses, not ARP claims. In CI the guest claimed the PC's address,
  and for a few seconds a second VM sent what was meant for the PC to it. The rules should drop what arrives from that VM, which leaves it without a network. A
  claim to the other VM's address could also bring its answers from the internet to the attacker; nobody has tried that. The guards of the adapter do not help.
  This has to be closed before `strict` is allowed. The first idea to try is a switch of its own for each strict VM, so that it has no neighbours.

**Building images** (step 4)
1. The user gives a Windows ISO for x64 and says which edition: `kinhin image prepare --hyperv --windows-iso … --edition … --target ….vhdx`. kinhin does not
   download or hand out Windows. It takes an elevated terminal, because only an administrator may attach disks.
2. `unpack.ps1` makes a `.vhdx`, unpacks the edition onto it, makes it start with `bcdboot`, and adds an `unattend.xml`, which skips the questions and makes the
   administrator `hyperv.user`. That cannot be `Administrator`, which Windows 10 and 11 keep locked.
3. The password is the stored one, or a random one that is stored then. All disks share it, so a fleet goes on with its old disk until the config names the new one.
4. Windows starts once in a VM of the same code that runs jobs. Over PowerShell Direct it removes the file with the password, allows local scripts, turns off sleep and
   updates, gets GitHub's runner and runs the user's `--provision-script`. Then it shuts down.
5. `finish.ps1` merges the VM's changes into the disk, makes it read-only and moves it to `--target`. Until then all of it is in a folder beside, which goes whatever
   happens. An existing disk is never replaced, because VMs can depend on it.
- *Changed from the first design:* one password instead of one for each image, and no digest in the name, because the config names the disk by its path.
- Not there yet: looking for old disks, and making one from the app.

**Steps**

| # | Step | Exit |
|---|---|---|
| 1 | The VMs, as above. Written | `hyperv::live` passes on a Windows PC, also with a Windows in the VM |
| 2 | `RuntimeId`, a `hyperv:` section in the config, routes, budget, doctor, and GitHub's runner with the scripts of the Windows containers. Written | A GitHub job runs in a VM and nothing stays |
| 3 | Rules that keep the VMs off the PC and its network. Written, and refused outside tests | An attack test holds on a Windows 11 Pro PC. Only then `strict` may run |
| 4 | Building images. Written | `kinhin image prepare` makes a base disk that step 2 can use |

**Not known until somebody tries a VM with a Windows in it**
- Whether the scheduled task starts in a PowerShell Direct session, and goes on when that ends.
- Whether the `unattend.xml` answers every question of the editions that people have, and whether the account in it has all its rights over PowerShell Direct.
- Whether *Hyper-V Administrators* is enough for all of it. The sources disagree about PowerShell Direct.
- How long a VM takes until it runs a script, which decides whether warm VMs are needed.

**License, still open.** Alex reads the Windows license so that CI counts as test and development use (2026-12-26). Nobody has checked the full text. A Windows in a VM
also has terms of its own, apart from those of the container images: as far as we know Windows 11 needs a subscription for that, and Windows Server Standard covers two
VMs. Check both before a release offers this.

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
| The license of Windows may not allow CI in a VM | The same check, for the VMs and what runs in them |
| A forge has no Windows runner | Step 1 lists it; host mode refuses that forge with a clear message |
| Antivirus and SmartScreen friction | Signing plan from [11](11-packaging-release.md) |

## Definition of done
- [ ] G7 criteria in [README.md](README.md#7-gates) shown in CI.
- [ ] Every Windows cell of the e2e matrix in [test-strategy.md](test-strategy.md) passes, happy and unhappy.
- [ ] Docs for Windows hosts written, with host mode's lack of isolation stated.

**Open questions:**
- Does the license of the Windows container images allow CI on Windows 10 and 11? Alex says yes; confirm it in the full text ([Windows containers](#windows-containers)).
- The same question for Windows in [Hyper-V VMs](#hyper-v-vms), and which editions may run there.
- Docker Engine without Docker Desktop.
