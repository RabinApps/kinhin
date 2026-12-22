# Task isolation: tiers, and the `srt` (sandbox-runtime) spike for tier B

> **Status:** Spike run, plan drafted. Nothing here is implemented in `Sources/`.
> **Decision:** Adopt `srt` as the tier B engine **with caveats** (section 6). Do not write our own Seatbelt generator yet.
> **How to read claims:** every result is marked **verified** (run on this Mac, 2026-12-09) or **unverified** (not run, or
> inferred from the README). Nothing marked unverified may be written into user-facing docs as fact.
> **Spike environment:** macOS 27.0 (build 26A428), `arm64`, Xcode 27.2 (Swift 6.4.2), Node v24.14.1, ripgrep installed,
> `@anthropic-ai/sandbox-runtime` **0.0.83** installed into a scratch directory (not globally). No Tart VMs exist on this Mac.

## 1. Goal

Run CI jobs, scheduled tasks and ad-hoc/agent tasks on a Mac with each task isolated from the others and from the user's
secrets, without paying for a VM per task. Tier B is "a sandboxed process inside a guest or host user". This doc records
the tiers, the threat model, and whether Anthropic's open-source `srt` is a sound tier B engine.

Non-goals: kernel or hypervisor escapes (a tier B task shares the kernel, so a kernel exploit defeats it; tier A is the
answer for hostile code), and defending against a malicious `srt` or Node binary on the host.

## 2. Tiers

| Tier | Boundary | Shares | Use |
|---|---|---|---|
| A. VM or microVM per task | Tart VM (macOS/Linux), Apple `container` microVM (Linux) | read-only base image (APFS clone / image layers) | untrusted code, default for `strict` |
| B. Sandboxed task in a guest or host user | per-task user (optional) + `srt`/Seatbelt + private HOME/TMPDIR/workdir | read-only toolchain store, kernel | density, agent tasks, trusted-ish repos |
| C. None | shared user | everything | explicit opt-in only (host mode today) |

Tier B is a weaker boundary than A. Apple deprecated `sandbox-exec`, but it is still the mechanism behind Chromium's, Nix's
and Bazel's macOS sandboxes. `srt` generates Seatbelt profiles and runs the command under `/usr/bin/sandbox-exec`.

## 3. What was tested and how

`srt` is a Node CLI: `srt --settings <file> [-c '<command string>' | command...]`. One process and one settings file per
task is the model kinhin would use. All runs used a scratch directory outside the repo with a task dir per task
(`work/`, `home/`, `tmp/`). Real paths below are written as `<REAL_HOME>` (the user's home).

### Results table

| # | Question | Result | Status |
|---|---|---|---|
| 1 | macOS version, Apple Silicon | Ran on macOS 27.0 / `arm64`. `package.json` engines: `node >=22.12.0`, license Apache-2.0. The package ships no macOS native binary (only Linux seccomp and Windows helpers), so macOS support rests on `/usr/bin/sandbox-exec` being present. Neither the README nor `package.json` states a minimum macOS version. | Apple Silicon + macOS 27.0: **verified**. Any older macOS: **unverified** |
| 2 | Concurrent `srt` processes, per-task settings | 2 tasks, then 8 tasks at once (each with its own settings file): all ran in parallel (8 tasks with a 3 s sleep finished in 4 s), each wrote only to its own dir, and every cross-task write got `Operation not permitted`. | **verified** |
| 3 | Per-task HOME / TMPDIR via env; writes outside `allowWrite` fail | `HOME` set in the caller's env reaches the command and is writable when listed. **`TMPDIR` set in the caller's env is overridden by srt to `/tmp/claude`** (a directory that does not exist, so `$TMPDIR/x` fails). Exporting `TMPDIR` inside the sandboxed command (`srt ... -c 'export TMPDIR=...; cmd'`) works. Writes to `/Users/<user>/`, `/private/var/tmp` and a sibling task's dir fail with `Operation not permitted`. | **verified** (with the TMPDIR workaround) |
| 3b | `/tmp/claude` is shared between tasks | srt makes `/tmp/claude` writable for every command without it being listed. Task A wrote a file there and task B read it. Listing `/tmp/claude` and `/private/tmp/claude` in both `denyWrite` and `denyRead` closes the channel. | **verified** |
| 3c | `~` in settings uses whose HOME? | Not isolated: with `HOME` changed in the shell, `~/.ssh` resolves under the task home. Whether srt expands `~` using its own process HOME was not tested separately. Use absolute paths in generated settings. | Absolute paths: **verified**. `~` expansion rule: **unverified** |
| 4 | `denyRead` of `~/.ssh` and `~/Library/Keychains` | With absolute paths in `denyRead`, `ls` of both fails with `Operation not permitted`. `~/.zshrc` stays readable (reads are allow-by-default). | **verified** |
| 5 | Network allow-list | Allowed domain (`github.com`) returned HTTP 200. Other domains failed (`example.com` returned no response). An empty `allowedDomains` blocked everything, including a plain-HTTP request to an IP address (the proxy answered 403 `Connection blocked by network allowlist`). Raw TCP (`nc 1.1.1.1 443`) and `curl --noproxy '*'` also failed. Filtering is by domain through a per-process local HTTP/SOCKS proxy that the command is pointed at with `*_PROXY` env vars. | **verified** |
| 6a | `git clone` | **Superseded: works since `allowGitConfig` and an empty `GIT_TEMPLATE_DIR`.** The spike saw: srt hard-denies writes to `.git/config` and `.git/hooks` (and shell rc files, `.gitconfig`, `.gitmodules`), and there is no opt-out. `git clone` and `git init` abort (`cannot copy ... hooks/commit-msg.sample`, `could not write config file .git/config`). `GIT_TEMPLATE_DIR` pointing at an empty dir does not help. A repo cloned **outside** the sandbox works inside it: `git log`, `git add`, `git commit` succeed, `git fetch` over an allow-listed host succeeds; `git config` writes fail. | **verified** |
| 6b | SwiftPM (`swift build`) | Needs `--disable-sandbox` (SwiftPM's own manifest sandbox is a nested `sandbox-exec`, which fails with `sandbox_apply: Operation not permitted`) and write access to the per-user `DARWIN_USER_TEMP_DIR` and `DARWIN_USER_CACHE_DIR` (`getconf`). With those, `swift build` and running the product worked. SwiftPM ignores `HOME` and warns that `~/Library/org.swift.swiftpm` and `~/Library/Caches/org.swift.swiftpm` are not writable (non-fatal for `swift build`). No registry/network was needed for a dependency-free package; remote SwiftPM dependencies were not tested. | Build with no deps: **verified**. Remote deps: **unverified** |
| 6c | `xcodebuild` (macOS destination) | `BUILD SUCCEEDED` for a SwiftPM package scheme with `-destination platform=macOS`, `-derivedDataPath` and `-clonedSourcePackagesDirPath` inside the task dir, `-IDEPackageSupportDisableManifestSandbox=1 -IDEPackageSupportDisablePluginExecutionSandbox=1`, and write access to `~/Library/Caches/org.swift.swiftpm` and `~/Library/org.swift.swiftpm` (without them xcodebuild fails on `manifests`). The login Keychain is denied by profile, so code signing with a login-keychain identity was **not** tested and is expected to conflict. | macOS build: **verified**. Code signing, `xcodebuild test`, `.xcodeproj` apps: **unverified** |
| 6d | iOS Simulator | xcodebuild logs `Connection refused` / `not connected to CoreSimulatorService`: the sandbox blocks the mach lookup, so Simulator device support is disabled. Simulator builds and tests were not run. Expect them to be blocked. | Blocked connection: **verified**. Simulator builds/tests: **unverified** |
| 6e | npm | `npm i left-pad` plus `require` worked with `registry.npmjs.org` allow-listed and `HOME`/`TMPDIR` in the task dir (also `npm view`). | **verified** |
| 6f | mise | `mise` is not installed on this Mac. | **unverified** |
| 7 | `srt` inside a Tart macOS guest | `tart list` shows no VMs on this Mac, so this was not run. Expectation (not evidence): the same `sandbox-exec` path runs in the guest, Node must be baked into the image, and the guest macOS version is the version that matters. | **unverified** |
| 8 | launchd / no TTY | A LaunchAgent (`gui/<uid>` domain, no controlling TTY: `tty` printed `not a tty`) ran `srt` with network allow-list and write rules enforced as in a terminal. `srt` starts with `#!/usr/bin/env node`, so the launchd `PATH` must contain the Node directory: without it the job died with `env: node: No such file or directory`. A root LaunchDaemon (`system` domain) was not run (needs sudo). Commands that allocate a pty need `"allowPty": true` (README, not run). | LaunchAgent: **verified**. LaunchDaemon as root: **unverified** |

### Other findings

- **Settings schema is strict** (**verified**): `network.deniedDomains` is required even when empty, and on any validation
  error srt refuses to run rather than falling back to defaults (good: fail closed). Generated settings must always write
  `deniedDomains: []`.
- **Arguments starting with `-` go to srt's own parser** (**verified**): `srt --settings f curl -m 5 url` fails with `-m does
  not exist`. kinhin must invoke tasks as `srt --settings <file> -c '<command>'` (or put `--` first; `--` was not tested).
- **Environment is inherited** (**verified** for HOME; scrubbing is kinhin's job): srt injects proxy variables
  (`HTTP_PROXY`, `ALL_PROXY`, `GIT_CONFIG_PARAMETERS`, `CLOUDSDK_*`, `DOCKER_*`...) with a per-process credential in the URL.
  Anything else in the caller's env reaches the task, so kinhin must pass an allow-listed env.
- **Per-user shared directories** (**verified**): `DARWIN_USER_TEMP_DIR` and `DARWIN_USER_CACHE_DIR` belong to the macOS
  user, not the task. Tasks that need them (SwiftPM, xcodebuild) share them with every other task of the same user and
  with the real user. A per-task macOS user (`EphemeralUser`, phase 2) gives each task its own; plain tier B on the host user
  does not.
- **Supply chain** (**verified**): `npm audit` in the install reports a high-severity advisory in the transitive `zod`
  dependency (`zod <4.6.6`, memory exhaustion on oversized input, "no fix available" at install time). It runs in the host-side
  `srt` process validating our own generated settings, not in the sandbox, so exposure is low. Pin the version and re-check.
- **Beta status** (README, **verified** by reading): "Beta Research Preview", API may change. Pin `0.0.83` and test each bump.
- **Startup cost**: not measured separately; 8 concurrent sandboxed shells with a 3 s sleep finished in 4 s in total.

## 4. Settings profiles that worked

These are the exact shapes that were run, with paths substituted. Placeholders: `<TASK>` is the per-task root
(contains `work/`, `home/`, `tmp/`), `<REAL_HOME>` is the real user's home, `<DARWIN_TEMP>` and `<DARWIN_CACHE>` are the
output of `getconf DARWIN_USER_TEMP_DIR` and `DARWIN_USER_CACHE_DIR`. All paths must be absolute (no `~`).
Common to all three: the task command is run as
`env HOME=<TASK>/home srt --settings <TASK>/srt.json -c 'export TMPDIR=<TASK>/tmp; cd <TASK>/work; <cmd>'`, with the source
already cloned into `work/` outside the sandbox and the caller's environment scrubbed.

### `generic` (verified)

Shell, scripts, tests with no network. Tested for concurrency, write confinement, secret denial and no-network.

```json
{
  "network": { "allowedDomains": [], "deniedDomains": [] },
  "filesystem": {
    "denyRead": ["<REAL_HOME>/.ssh", "<REAL_HOME>/Library/Keychains", "/private/tmp/claude"],
    "allowRead": [],
    "allowWrite": ["<TASK>/work", "<TASK>/home", "<TASK>/tmp"],
    "denyWrite": ["/tmp/claude", "/private/tmp/claude"]
  }
}
```

(The `/tmp/claude` entries were tested as a pair in a second settings file; the first file proved the shared-directory
leak.) Add `denyRead` entries for other secret stores per route (`~/.aws`, `~/.config/gh`, browsers); only `~/.ssh` and
`~/Library/Keychains` were tested.

### `node` (verified)

`generic` plus the registry. Tested with `npm i` and `require`.

```json
{
  "network": { "allowedDomains": ["registry.npmjs.org"], "deniedDomains": [] },
  "filesystem": {
    "denyRead": ["<REAL_HOME>/.ssh", "<REAL_HOME>/Library/Keychains", "/private/tmp/claude"],
    "allowRead": [],
    "allowWrite": ["<TASK>/work", "<TASK>/home", "<TASK>/tmp", "<DARWIN_TEMP>"],
    "denyWrite": ["/tmp/claude", "/private/tmp/claude"]
  }
}
```

Other registries (pnpm, yarn, GitHub Packages) need their domains added; not tested. `<DARWIN_TEMP>` was in the tested file
but may not be needed for npm; test dropping it before shipping.

### `xcode` (verified for macOS builds only)

Tested with `xcodebuild -scheme <s> -destination platform=macOS -derivedDataPath <TASK>/dd
-clonedSourcePackagesDirPath <TASK>/dd/SP -IDEPackageSupportDisableManifestSandbox=1
-IDEPackageSupportDisablePluginExecutionSandbox=1 build` and `swift build --disable-sandbox`.

```json
{
  "network": { "allowedDomains": [], "deniedDomains": [] },
  "filesystem": {
    "denyRead": ["<REAL_HOME>/.ssh", "<REAL_HOME>/Library/Keychains", "/private/tmp/claude"],
    "allowRead": [],
    "allowWrite": [
      "<TASK>/work", "<TASK>/home", "<TASK>/tmp", "<TASK>/dd",
      "<DARWIN_TEMP>", "<DARWIN_CACHE>",
      "<REAL_HOME>/Library/Caches/org.swift.swiftpm", "<REAL_HOME>/Library/org.swift.swiftpm"
    ],
    "denyWrite": ["/tmp/claude", "/private/tmp/claude"]
  }
}
```

Add `github.com` (and any other SwiftPM remote host) to `allowedDomains` for remote dependencies; not tested.
Unverified and expected to need more work: code signing (needs the signing identity's Keychain, which this profile denies),
`xcodebuild test`, `.xcodeproj` app targets, `~/Library/Developer` (DerivedData default, Xcode logs; the spike redirected
DerivedData into the task dir so the host's `~/Library/Developer` was not opened for writing), and anything using the iOS
Simulator (CoreSimulatorService is unreachable).

Trade-off to record: the two `org.swift.swiftpm` entries and the Darwin temp/cache dirs are shared across tasks and with the
real user, so a hostile task can poison the SwiftPM manifest cache for the next one. Mitigation: per-task macOS user
(phase 2), or accept for trusted repos only.

## 5. Blockers and gaps

1. **`git clone`/`git init` in the sandbox** (resolved): with `filesystem.allowGitConfig` and an empty `GIT_TEMPLATE_DIR`,
   `git clone` and `git commit` work. Hooks stay denied, but renaming a `.git` inside `work/` bypasses that, so nothing
   outside the sandbox should run git there.
2. **`TMPDIR` env is overridden** (verified): set it inside the command, not on the caller.
3. **`/tmp/claude` is a shared writable path** (verified): must be denied in every profile or tasks can talk to each other.
4. **SwiftPM and xcodebuild need nested-sandbox opt-outs** (verified): `--disable-sandbox` and the `IDEPackageSupport*` flags.
   That is expected (Seatbelt cannot nest) but means SwiftPM's own plugin/manifest isolation is off inside tier B.
5. **No Keychain, so no code signing and no Simulator** under the `xcode` profile (Simulator blocked: verified; signing: not
   tested). Signing/UI-test jobs must use tier A or an explicit, narrower `none` route.
6. **Distribution**: Node >= 22.12 and an installed `srt` per host and per guest image. Not yet verified inside a guest.
7. **Beta API, deprecated primitive**: pin 0.0.83; `sandbox-exec` is deprecated by Apple and could change per macOS release.
   Only macOS 27.0 was exercised.
8. **Domain-level network filtering only** (README + verified allow/deny): it is not a firewall for a hostile process that
   speaks to an allow-listed host; and it is not isolation from other local processes.

## 6. Recommendation: **adopt with caveats**

Adopt `srt` as the tier B engine, behind a `SandboxPolicy` to `SrtSettings` generator in kinhin, because:

- It enforced everything we need on this Mac: write confinement, secret-path denial, a real default-deny network allow-list
  (raw TCP and `--noproxy` bypasses failed), concurrent per-task settings with no cross-leak, and it works from a
  no-TTY LaunchAgent.
- Real tooling ran: npm, SwiftPM and a macOS `xcodebuild` build all succeeded under a profile of a few path entries.
- Writing our own Seatbelt generator would re-implement the same profile logic plus the HTTP/SOCKS allow-list proxy
  (the larger piece), for a deprecated interface we would then own.

The caveats that must be designed in, not discovered later:

1. Never run git outside the sandbox in a directory the task could write (blocker 1).
2. Generate settings with absolute paths, `deniedDomains: []`, and the `/tmp/claude` deny pair; set `TMPDIR` inside the command.
3. Pass a scrubbed, allow-listed environment; never rely on srt to strip env.
4. Pin `@anthropic-ai/sandbox-runtime` 0.0.83, and add a `kinhin doctor` check for Node >= 22.12, `rg`, `srt`, `sandbox-exec`.
5. Per-task macOS user (`EphemeralUser`) is what makes the Darwin temp/cache and SwiftPM caches private; until then
   the `xcode` profile shares them and is for trusted repos only.
6. Claim tier B only for macOS 27.0 / `arm64` hosts until older versions and a Tart guest are verified.

**Fall back to our own minimal Seatbelt generator if** any of these appears: `srt` stops running on a supported macOS
release; a Tart guest cannot run it (item 7 is still open); the Node dependency is unacceptable for guest images; or upstream
drops `sandbox-exec` support. Tier A (VM per task) remains the answer for hostile code.

## 7. Open items before phase 2 ships

- Run `srt` inside a Tart macOS guest (needs a pulled image; none is present on this Mac), including a clean-boot launchd
  job and a root LaunchDaemon.
- Repeat on one older macOS release to set a minimum.
- Test remote SwiftPM dependencies, `xcodebuild test`, code signing with a non-login keychain, and the Simulator
  (it will likely need a documented `none` route).
- Test `mise`, `pnpm`/`yarn`, and `--` as the argument terminator.
- Confirm how `~` expands and add `denyRead` coverage for other secret stores.
- Measure per-task startup overhead with many tasks.

## 8. Trial: several CI runners in one shared Linux guest (2026-12-09)

The `srt` spike above is about tier B on macOS. This trial is tier B for long-lived CI runners inside a Linux guest, and
is implemented as `runner_sandbox` ([security.md](../security.md#sandboxed-runners)). It shares the guest kernel, so it
is weaker than one VM per job.

**Engine: util-linux `unshare` and `setpriv`, not bubblewrap.** No image on the Mac had `bwrap`, and `unshare` is part of
util-linux, which Ubuntu and Debian always have. Both use the same kernel namespaces.

**Setup:** Apple `container` 1.5.0, kernel 6.18.35, a locally built Ubuntu 24.04 image, `--cap-add SYS_ADMIN`, the
scripts kinhin generates, stub agents in place of the real ones, two runners.

**Verified in the guest** (GitHub classic and JIT, Gitea, GitLab, Buildkite, Azure DevOps and Bitbucket scripts):

- Each runner ran as `kinhin-rN` with no supplementary groups, empty effective and bounding capabilities and
  `NoNewPrivs: 1`; a setuid-root binary kept the runner's user ID.
- Each saw only its own processes, got an empty private `/tmp` and `/dev/shm`, could not list the other's directory,
  could not mount, and got `ECONNREFUSED` from a stand-in Docker socket.
- Without `CAP_SYS_ADMIN` registration failed with the sandbox message and no runner started.
- A Buildkite agent that exited at once failed registration with its log; registering again left no old process.
- `SIGKILL` of `unshare` took its namespace down (`SIGTERM` did not).
- A default container (no `SYS_ADMIN`) cannot create the namespaces. Unprivileged user namespaces worked there, but
  mounting a fresh `/proc` did not.
- **Ports are shared:** the second runner got `EADDRINUSE`. A separate network namespace (`unshare --net`) came up with
  only `lo`, so a runner in it could not reach its forge.

**Found by the hostile-job suite and fixed:** System V shared memory and `/run/lock` were shared between sandboxed
runners; they now get their own IPC namespace and `/run/lock`.

**Reasoned, not run:**

- Real runner agents, real jobs and real forges (including whether the Bitbucket and Azure agents work from the copied
  directory).
- A Tart Linux guest, and the path where the SSH user is not root and the sandbox is built through `sudo`.
- Cache mounts and baked toolchains under the sandbox.
- Any macOS guest. `srt` per runner is not implemented: no image could be tested.

**Not done:**

- Per-runner network namespace. It needs outbound NAT from `pasta` (package `passt`) or `slirp4netns`, or veth with
  `iproute2` and `nftables`; none was in a local image.
- A wipe between jobs of one long-lived runner. Instances are still deleted as before.


## 9. Spikes for `strict` isolation (2026-12-12)

Run on macOS 27.2.1 / `arm64` with `container` 1.7.1, Tart 2.42.0 and Softnet 0.26.0. Each used its own throwaway
containers, networks or VM clone, and decoy listeners on the Mac.

### Tart and Softnet: **verified** on a macOS guest

| From the guest | `--net-softnet` (kinhin today) | With the rules below |
|---|---|---|
| A port on the Mac's gateway address (HTTP, SSH) | **reached** | blocked |
| Multicast to the Mac | **arrived** | blocked |
| The Mac's LAN address | blocked | blocked |
| Public internet, DNS | works | works |
| SSH from the Mac into the guest | works | works |

```
--net-softnet-block="out @host,in 0.0.0.0/0,out 224.0.0.0/4"
--net-softnet-allow="out proto udp @host port 53,out proto tcp @host port 53,in @host"
```

So `strict` Tart VMs can reach services on the Mac today, and the rules close it. **Unverified:** IPv6 (Softnet's source
drops it), VM to VM, a Linux guest, DHCP renewal over a long job, and public addresses that route back to the Mac or LAN.

### Apple containers: network reach **verified**, firewall not yet built

- Containers on **separate** networks could not reach each other. On one network they could, over IPv6 link-local too.
- A container on its own network reached the Mac's gateway address, the Mac's LAN address and the internet. A network per
  instance is therefore not enough; a firewall is needed.
- With `--cap-drop ALL`: no connection to `vminitd` over vsock loopback or CID 3, no `uevent_helper`,
  `core_pattern` read-only. The kernel has `NF_TABLES`, and not `VSOCKETS_LOOPBACK` or `UEVENT_HELPER`.
  `/sys/fs/cgroup/cgroup.procs` is writable, so do not build the firewall on cgroup BPF.
- **Not run:** the firewall init image. No local image has `nft`, so it needs either downloaded Go netlink modules or
  an `nftables` package. **Not run:** `--internal` (the probe was aimed at another network's gateway).

### One job per runner: documentation only, **unverified**

- **Gitea:** `register --ephemeral` takes a single job, and the docs say the credentials are revoked when it is assigned.
  The minimum runner and server versions are not stated.
- **Forgejo:** `forgejo-runner one-job` with an ephemeral registration; the server removes the runner after one job.
  `register --ephemeral` is deprecated in favour of `forgejo-cli actions register`. When the credential dies is not stated.
- **Bitbucket:** not looked at.

### Runner credentials: **unverified**

- **GitLab:** `run-single` has no `--user` flag. `run` does (`-u`, "specific user to execute shell scripts"), so a
  `config.toml` readable only by the runner user is the thing to try.
- **Buildkite:** `--disconnect-after-job` and `--acquire-job` exist. Whether a job can read and reuse the agent token is
  not confirmed.

### Sandbox user: not run

Creating users needs a `sudo` password.

### Apple container firewall: built and **verified** (2026-12-12)

`firewall/` (Go, `github.com/google/nftables` 0.3.0) as `/sbin/vminitd` of an `--init-image`: loads the rules, execs the
real vminitd. A root job could not remove them; see [Isolation](../isolation.md#what-is-verified).

- **BuildKit cannot `FROM` the `vminit` image**: its config names the compressed layer digest as the diffID. kinhin
  takes the layer out of `container image save` and `ADD`s it.
- **A guest whose PID 1 powers off hangs `container` 1.7.1**, and every other container start with it, until that VM's
  `container-runtime-linux` process is killed. So a failed load still execs vminitd, and the host's probe fails closed.
- Unknown `name=value` kernel arguments reach PID 1 as environment variables (`--kernel-arg kinhin_block=…`).


### Sandbox user and `launchd`: **verified** (2026-12-13)

`launchd` lets any local user start another user's loaded job, and checks no sandbox for it: a `(deny default)` Seatbelt
profile still allowed `launchctl kickstart`. A sandbox-user run therefore gives up its bootstrap port before `srt`
starts (`SandboxDetach`). Attacked in a macOS VM with decoy jobs of the owner: `launchctl`, setuid programs, `at`,
`cron`, Apple events, `open`, the decoys' sockets, other processes' ports and a C probe of the Mach and `launch_msg`
calls started none. With the detach removed, the same run started them.

Without the port: `getpwuid` needs a line in `/etc/passwd`, `xcodebuild` needs `-DVTDisableCoreDeviceLocator=YES`, and
Swift's linker step writes to `/private/tmp/TemporaryDirectory.*`. `git` (https, ssh), `npm`, `swift build` and
`swift test` behaved as before. `xcodebuild test` of a package failed now and then both with and without the detach.

## 10. Phases 1 to 4 on `claude/isolation-followup-000610` (unverified on a real Mac)

Status as of this branch. Nothing in this section has been run on a host, a VM or a real macOS user. Each item says
what was tested and what was not.

### Phase 1: a macOS user per strict task run (`b7c472bf`, `7ee6bc77`)

- Built: `strict` tasks run as a macOS user made for that run (`_kinhinrun` plus 8 hex digits, uid 400 to 449), removed
  after it. The root helper is reached through a sudoers rule that names fixed commands, one slot per run (50 slots).
- Tested: unit tests against a fake system, covering the root checks (name pattern, uid range, home under `runs/`,
  `SUDO_UID` against the manifest owner) and refusals. `visudo -cf` accepts the rule.
- **Unverified:** real user creation and removal with `dscl`, `sudo` and `launchctl asuser` on a Mac; whether `pkill`
  and the home removal clear a run's processes and files; crash leftovers (no sweep is built).
- Known: the parallel suite flakes on `hdiutil` disk creation in the outside-runner tests; the same error appears on
  the base commit, so it is not caused by this work.

### Phase 2 (unverified)

- Not verified here. Its claims stay in this plan until a run on a Mac or a Linux host shows them.

### Phase 3: gVisor for strict Docker containers (`3ac2cd68`)

- Built: `docker.runtime_sandbox: gvisor` adds `--runtime runsc` to strict Docker containers and refuses when `runsc`
  is absent. Doctor shows a `sandbox` row, which checks only the binary.
- Tested: unit tests of the config, the argument list and the refusal.
- **Unverified on a Linux host with gVisor:** that dockerd accepts `runsc`; that the firewall helper's `nftables`
  rules load under gVisor (gVisor's netstack is believed not to implement them); that the in-container probe then
  refuses the container; that the kernel-surface checks read the same values under gVisor; that the stock runner images
  run under gVisor.

### Phase 4: srt on Linux (unverified)

- Not verified here. The `srt` (sandbox-runtime) backend on Linux, and `srt` inside a Tart guest or under kinhin's
  hardened container, have not been run. Those claims stay here until they are.
