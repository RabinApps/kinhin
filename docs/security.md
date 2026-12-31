# Security

What kinhin protects, what it leaves to you, and the settings to turn on if your jobs can include code you don't fully trust (fork PRs, outside contributors).

[← Back to README](../README.md)

## The threat model

By default every job runs in a fresh VM or container that is deleted afterwards, but VMs run on the same Mac and (for Tart) the same virtual network. The risks that matter are a job reaching another job's VM, your LAN or your Mac; a job reading the credentials its runner registered with; and a job leaving something behind for a later job. Host mode (`runtime: host`) has no isolation at all: use it for repositories you fully trust.

The [`isolation:` setting](isolation.md) decides how much a job gets. New in `v0.0.1-beta-10`, and **unset it means `strict`**:
one runner per VM unless you raise `runners_per_vm`, Softnet required for Tart VMs, no shared toolchain cache and `runner_user_sudo` ignored.
`isolation: shared` keeps the old behaviour; the settings below that concern shared guests and the cache then matter.
See [Isolation](isolation.md) for what each tier does and does not protect, including [tasks](tasks.md).

## If you run untrusted PRs: turn these on

Public repository? Start with [Running kinhin for an open-source project](open-source.md): keeping fork pull
requests off kinhin matters more than any setting below.

| Setting                                    | Why                                                                                                                                                       |
| ------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `isolation: strict` (default)              | Do not set `shared` or `none` for a fleet that runs untrusted code ([Isolation](isolation.md)).                                                           |
| `tart_softnet: true`                       | Runner VMs reach the internet but not each other or your LAN ([setup](runtimes.md#isolating-runner-vms-from-each-other)).                                 |
| `projects[].share_cache: false` (default)   | The shared cache is writable and holds code other jobs execute ([why](toolchains.md)).                                                                    |
| Re-run `kinhin image prepare`              | Images baked by older builds still accept the default `admin` SSH password; a fresh prepare turns password login off.                                     |
| No `runtime: host` for those repositories  | Host mode runs jobs directly on your Mac.                                                                                                                 |
| `runner_user_sudo: false` (default)        | With `runners_per_vm` above 1 (Tart VMs and Linux containers), job users get no sudo, so a job cannot use sudo to become root and read a sibling's credentials. On a Linux guest with Docker, job users join the `docker` group (and the socket's group) and can use the Docker socket, which gives root without sudo; use `runners_per_vm: 1` there ([runner users](#runner-users-in-shared-guests)). |

## Check your settings with doctor

`kinhin doctor` (and the app's Diagnostics tab) reports the isolation posture: the `isolation:` setting in force, whether runner VMs boot behind Softnet and `softnet` is installed, which accounts send a token over plain http, and which projects have `share_cache` on. It also warns when Docker's runc or Docker Desktop has a known container escape, or when Apple containers boot an outdated Linux kernel ([Runtime versions](isolation.md#runtime-versions)). Advisories are warnings and never make the report not-ready; the one hard failure is Softnet that is required and not installed, whether by `tart_softnet: true` or because `strict` (the default) applies to a Tart VM, since those VMs would not boot. A fleet that runs no Tart VMs does not need it. `kinhin doctor --json` carries the same data under `security` (`softnetEnabled`, `softnetRequired`, `softnetInstalled`, `ok`, `fix`, `insecureHTTPAccounts`, `sharedCacheWritable`, `warnings`). Under `strict` it also reports not ready for a config entry that starts nothing ([Isolation](isolation.md#what-strict-does-not-change)).

## What kinhin enforces

- **Guest SSH is key-only.** `image prepare` turns off password login in the guest and fails the bake if sshd doesn't honour it.
- **Tokens stay out of reach.** They live in the Keychain (this-device-only), never in `config.yaml`. Registration scripts travel over stdin, so tokens don't appear in `ps` on the host, and the log redactor masks every token format kinhin knows (plus any token it has loaded), webhook URLs, JWTs, cloud and API keys and PEM private keys. `kinhin doctor --bundle` writes a redacted report for bug reports.
- **Forge instances use https.** Gitea, Forgejo and GitLab instances must be `https://` unless the host is loopback or the account sets `allow_insecure_http: true` ([details](forges.md#plain-http-instances)). Redirects must stay on the same host and port, and the runner-version, registry, Ollama, Openverse and telemetry requests follow none to another origin. Response bodies are capped.
- **Config values can't inject shell.** Toolchain entries are limited to a strict character set and quoted again where they enter a script.
- **Linux tokens are encrypted only when there is a key.** Storing a token or secret at a terminal asks whether to make one: it is sealed with `systemd-creds` where an ordinary user can (systemd 256 or later), else kept in `~/.config/kinhin/token-key`, owner-only and outside the folder of the token files. Without a key, `tokens-*.json` is a plain owner-only file, as with `gh` or `docker login`. With `KINHIN_TOKEN_KEY`, `KINHIN_TOKEN_KEY_FILE` or a systemd credential (`LoadCredential=kinhin-token-key:/path`), the file is AES-256-GCM, and a plain file is encrypted on its next write. A key-less run refuses to read or overwrite an encrypted file. With `KINHIN_TOKEN_SEAL=systemd-creds`, the first encrypted write makes a random key and seals it with `systemd-creds` into `token-key.cred` beside the token files, so no key has to live in your environment: systemd 256 or later seals it for your user (`--user`); older systemd seals it with the host key, which only root can use, so a non-root run there stays on the plain file (`kinhin doctor` warns). The daemon opens the sealed key itself; a systemd *user* unit cannot hand it over with `LoadCredentialEncrypted=` (that fails with `status=243/CREDENTIALS`), so kinhin's unit does not use it. This protects a copied file or backup, not root or code running as your user with the key.
- **The daemon socket and local files are private.** The socket is `0600` in a `0700` directory and only your user can connect. A client has 10 seconds to send its request, the daemon will not start over a live socket, a symlink or another file at the socket path, and `daemon.lock`, the log and state files do not follow a planted symlink. The support directory, logs and state are owner-only.
- **Host mode is repo-scoped.** A config with a `runtime: host` route is refused unless every account is scoped to a single repository (`owner/name`). A GitLab path that turns out to be a subgroup gets no host runner; `kinhin status` and `kinhin doctor` name the account.
- **Updates are verified.** The updater (Sparkle) installs only archives signed with the release's EdDSA key, and a Developer ID build also needs a Gatekeeper-accepted signature; see [Updates and installs](install.md#how-updates-and-installs-are-verified).
- **The shared cache is pruned safely.** A symlink planted by a job can't redirect a delete outside the cache.

## Per-project toolchains

A repo's `.kinhin/config.yml` (or the older `.kinhin.yml`) lets repo contents decide what is installed on your Mac, so it is
treated as untrusted input and bounded ([how it works](toolchains.md#per-project-toolchains)).

- **Opt-in per repo.** The file is ignored unless a `projects:` entry matching the repo sets
  `repo_file: true` (default `false`).
- **Catalog-only, toolchains-only.** The file may only carry `toolchains.specs` and
  `toolchains.stacks`, and every spec must be a tool in kinhin's curated catalog, and its version may hold only letters, digits and `. _ + -` (no URLs, `git+`, `npm:` aliases, paths or options). There is no
  `brew`, no `provision_script`, no `base_image`, and no cache policy from a repo; free-form mise
  backends are rejected. Values pass the same character allowlist as `config.yaml`, and the file
  is capped at 16 KB, fetched with that cap (a larger body is not read to the end) and refused when its YAML aliases expand past 2000 nodes or 16 levels.
- **Fork PRs ignore the file.** A pull request from a fork never gets its own `.kinhin/config.yml` (or `.kinhin.yml`)
  honored; the file is read from the base repo's default branch instead. A job whose forge does not
  say whether it is a fork's (GitHub scale-set jobs, Gitea and Forgejo) is treated the same way.
- **`share_cache` exists only per project and is off by default** and forced off for fork PRs and for
  jobs of unknown origin. The cache
  subpath is scoped per repository so untrusted repos cannot poison each other's cache.
- **Bad files never block the fleet.** A failed fetch or parse is logged and the job runs on the
  global image.

## The healing agent

The [healing agent](healing.md) fixes fleet problems on its own, so its limits are part of the security model.

- **No tokens.** It never stores, reads or replaces a token. A rejected or missing token is shown to you with the
  `kinhin auth set` command, and tokens and setup problems are never offered to the on-device model.
- **A closed list of fixes.** Every fix is one of a fixed set, each running a code path kinhin already has (the same
  prune, install and teardown the CLI uses). Nothing runs a command a model or a log line wrote. Destructive or slow
  fixes (pruning images, installing or rolling back a runtime) wait for your approval, and the MCP server cannot
  approve one.
- **Redacted and owner-only.** Every problem, outcome and advisor explanation passes the log redactor before it is
  stored or shown. The journal (`state/healing.json`, the last 100 entries) is written owner-only.
- **On-device model.** The optional advisor is Apple Intelligence on this Mac (Foundation Models): no account, no
  network call. It sees the redacted problem, the allowed fixes and a few dozen redacted log lines, and kinhin checks its pick
  again before acting.
- **Ollama advisor.** With `healing.ai: ollama`, the same redacted problem and log lines go to the Ollama server named by
  `healing.ollama.host`. On this Mac (`localhost`, `127.0.0.1`, `::1`) nothing leaves the machine. Any other host must be
  `https`, and it then receives those lines. Only point `host` at a server you trust with your fleet's logs.
- **Test switches stay out of releases.** `KINHIN_HEALING_TIMINGS` and `KINHIN_HEALING_ADVISOR`, which the e2e suite
  uses to speed the agent up and fix the advisor's answer, are read only by debug builds; release builds never read
  them.

## Telemetry and network calls

kinhin sends no telemetry unless you opt in: the `telemetry:` section is off by default, and when you turn it on it exports only to the OpenTelemetry server you point it at ([Telemetry](telemetry.md)). There are no analytics. Otherwise it talks only to the forges you configure (and their runner
download hosts), to kinhin.dev for Sparkle's once-a-day appcast check, and to GitHub Releases for update downloads.
A runtime install you approve in
`kinhin heal` downloads like `kinhin setup repair` does; the healing advisor makes no network calls.

## Known limits

- **Tart guest SSH host-key verification has an unverified fallback, except under `strict`.** Before registration, kinhin tries to rotate each guest's SSH host keys through Tart's guest-agent channel, then pins the resulting key and requires strict verification. If the guest agent cannot rotate/read the key within 90 seconds (less if `vm_boot_timeout` is shorter), or the runtime cannot use the guest-agent channel, kinhin logs a warning naming that instance, every time it happens, and continues with host-key checking disabled for it. A `strict` VM is deleted instead, and nothing is sent to it. `kinhin doctor` reports only the most recent one, and stops once a later VM is pinned, so count the warnings in `kinhin logs` to see how often it happens. On Tart's default shared network a hostile job in another VM could answer on a booting VM's address and receive its registration material. `tart_softnet: true` (on for every VM under `isolation: strict`) isolates runner VMs from each other and the LAN, reducing this risk, but the VM's identity is still not verified; enable it when serving untrusted code and investigate any host-key fallback warning. For the warning text kinhin emits and how to separate it from the scale-set registration failures that can follow it, see [Troubleshooting scale sets](forges/github.md#scale-set-troubleshooting-kinhin-side).
- **Registration tokens can be seen by job code in some paths.** No GitHub, Gitea or Forgejo registration token or scale-set JIT config is in a process's arguments, which `ps` shows to every user of the machine. GitHub's `config.sh` reads the token from an environment variable, and `run.sh` reads a JIT config from one, filled from an owner-only file that is removed before the runner starts. Gitea and Forgejo's `register` reads the token from an owner-only file (`--token-file`), removed after it registers. Processes of the same user can still read that environment and those files. A single-runner guest and host mode run jobs as the user that registered, so a job could read a scale-set runner's JIT config from its own runner's environment, and on the host a job of one instance could read another instance's token while that instance registers. In a guest with `runners_per_vm > 1` every runner registers as its own user before any starts. A Gitea or Forgejo job can read its runner's credential (`.runner`), except in a `strict` container ([how](isolation.md#how-strict-serves-an-old-gitea-or-forgejo-server)); under `strict` in a VM that credential is good for one job, and with runner users only that runner's own jobs can read it. The Buildkite agent token and the GitLab runner token are not in arguments. kinhin assumes the Buildkite agent token stays readable to that runner's jobs, and it can register agents that take other jobs; under `strict` the guest gets a [job acquisition token](isolation.md#one-job-per-instance-has-an-exception) instead, good for one job (no hostile job has tried to take another with it on the real service yet). A GitLab job inherits the runner token, except under `strict` in a VM or container, where it is revoked before the job starts; with runner users, only that runner's own jobs can read it. Bitbucket starts each runner in a guest with its OAuth client secret in the arguments (`--OAuthClientSecret`), so a job can read it with `ps` (under `strict` the runner is [not in the guest](isolation.md#how-strict-serves-bitbucket)); with `runners_per_vm > 1` that includes every sibling runner's secret. The Azure DevOps PAT is in the guest only while `config.sh` registers the agent. Scope those tokens narrowly.
- **Runners that share an instance can read each other's credentials unless they run as separate users.** In a Tart VM or Linux container with `runners_per_vm > 1`, each runner runs as its own Unix user (`kinhin-rN`), and no sibling runner user can read its agent directory, work directory or credential files (`.credentials`, `.runner`), so a job cannot read a sibling runner's registration or take over its later jobs. The guest's SSH user can still read the agent and work directories, through their group on Linux and an ACL on macOS. Bitbucket is the exception for credentials: its OAuth client secret is a process argument, so a sibling runner's job can read it with `ps`. The user boundary does not cover everything either: jobs still share the guest's network and can see each other's processes, `runner_user_sudo: true` or access to the guest's Docker socket lets a job become root and read anything, and a single-runner guest or a host-mode runner runs every job as one user. Use `runners_per_vm: 1` for repositories whose code you do not trust. See [Runner users in shared guests](#runner-users-in-shared-guests).
- **A macOS runner user's keychain lasts as long as its guest.** kinhin gives each `kinhin-rN` user in a macOS guest an unlocked keychain with an empty password, because a user with no keychain makes every Keychain write hang. An item a job saves there stays until the guest is deleted, so a later job that runs as the same user can read it. Use `runners_per_vm: 1` or delete what you import, such as a signing certificate, in the job that imported it.
- **Under `strict`, `runners_per_vm` above 1 puts jobs in one macOS Tart VM with only a Unix user between them.** The default is 1, and [Isolation](isolation.md#several-strict-runners-in-one-vm) lists what the user boundary leaves open: shared temporary directories, processes' command-line arguments, disk and memory, `launchd` and the kernel. Linux VMs and containers keep one runner under `strict`. A pf `rdr` gatekeeper refuses a runner user's local TCP and UDP connections (IPv4 and IPv6, loopback and VM addresses) to a socket another runner user owns after a startup probe, but does not stop port squatting or connection-table exhaustion (denial of service), or separate traffic to remote hosts. kinhin replaces the guest `admin` user's password first, because with the stock one any runner user could `su` to it and use its passwordless `sudo`. kinhin does the same for every Tart guest with `runners_per_vm` above 1 under `shared` and `none`. In a macOS guest with several runners, in every isolation mode, it also turns off Tart's [guest agent](isolation/macOS-VM-runner-hardening.md#guest-agent), because any runner user could connect to it and it runs commands as `admin` with no password; if the agent cannot be stopped, the VM is deleted. The password lock and the user boundary were attacked live on macOS 26.6.2 and Ubuntu; the open items are listed under [what is verified](isolation.md#what-is-verified).
- **Docker runners share one Linux kernel.** Under `strict` they drop all but a short list of capabilities and set `no-new-privileges`; under `shared` or `none` they keep Docker's defaults. `strict` refuses a pool that runs Docker inside the container, and the Docker runtime on macOS. For stronger isolation prefer Tart VMs.
- **Gitea and Forgejo servers older than Gitea 1.24 or Forgejo 15 cannot limit a runner to one job**, so `strict`
  serves them only in a `strict` container, with the credential kept from the job, and starts no runner for them in a
  Tart VM or on the host ([Isolation](isolation.md#how-strict-serves-an-old-gitea-or-forgejo-server)). A server whose
  release kinhin cannot read gets the same treatment until it can. The hiding rests
  on the container dropping `CAP_SYS_PTRACE`: a kernel bug that lets a job read a non-dumpable process would expose the
  credential, as would a job that escapes the container. Under `shared` or `none`, a job there can
  read its runner's credential and take other jobs with it, also after its instance is deleted: upgrade the server, or
  use it only for code you trust.
- **A Bitbucket runner's credential takes further work.** Under `strict`, kinhin keeps it out of the guest and serves macOS Tart
  VMs only. The runner then works in a sandbox on the Mac and reads files the job wrote, so a bug in Atlassian's runner could
  expose the credential. The folders a step shares with the Mac are on a disk of their own, a little smaller than `vm.disk_gb`, so a
  write past that limit fails. The sandboxed runner reaches only port 443 of public addresses, through a relay in kinhin's helper, and one random port of other machines on your network ([Isolation](isolation.md#how-strict-serves-bitbucket)). Under `shared` or `none` a job can read
  the credential: use those modes for Bitbucket only with code you trust.
- **An Azure DevOps job can take other jobs away from its agent pool**, also under `strict`. It can read its agent's
  credential and listen as an agent that is offline, such as the placeholder agent. Under `strict` it cannot read or run those
  jobs, but they do not run either, and its access token may work for up to 24 hours. Give code you do not trust a pool of its own
  ([details](forges/azuredevops.md#how-strict-serves-azure-devops)). Under `shared` or `none` the job can also be given
  other jobs to run: use those modes only for code you trust.
- **The task sandbox hides your home folder, other volumes and shared temp folders, not the whole Mac.** Places such as `/Applications`, `/opt`, `/etc` and `/usr/local` stay readable ([Isolation](isolation.md#tier-b-the-task-sandbox)).
- **A sandboxed task can write a git hook inside its own run**, by renaming `.git` in its `work/` directory: no path rule survives a rename. The hook does not leave the run. kinhin runs no git there from outside, artifacts leave out everything named `.git` and are copied without the executable bit, and the run's directory is deleted afterwards. Do not run git yourself in a run's directory while it lasts.
- **A sandboxed task can run as your own user only after an administrator allows it.** On a Mac, `isolation: shared` with the sandbox is refused until `sudo "$(command -v kinhin)" sandbox allow-own-user` is run, or the switch on the app's Isolation page is turned on, which asks for an administrator's name and password. The answer is a file only root can write (`/Library/Application Support/Kinhin/own-user-sandbox`), so a program running as you cannot turn it on by editing `config.yaml`. It governs what kinhin starts: a program already running as you can still start `srt`, or anything else, itself. The next three limits apply only once it is on.
- **A sandboxed task that runs as your user can read other processes' environment variables and arguments**, for your other programs such as `node`, Python and Homebrew tools (system binaries hide their variables). A concurrent task's `env`, tokens your programs inherited (the shell you start `kinhin task run` from without a daemon included), and the registration token a [host-route runner](isolation.md#ci-jobs-on-host-routes) takes as an argument while it registers are readable this way, and `network:` hosts give it somewhere to send them. `srt` offers no setting that closes this. `kinhin` and the app hide their own environment; the programs they start do not. A task's `secrets` are not exposed like this: each is an owner-only [file](tasks.md#secrets) in the run's own directory, removed after the run, and kinhin puts no value in a variable or an argument. A task whose script does is exposed again. `isolation: strict` with `runtime: sandboxed` runs the task as a [separate macOS user](isolation.md#a-separate-macos-user), which closes this.
- **A sandboxed task that runs as your user with the `xcode` profile can ask your launchd session** for its services
  and `launchctl setenv` variables, start an agent that is already loaded, disable your agents and remove a loaded one that is not
  running. kinhin [puts back](isolation.md#what-kinhin-puts-back-after-an-xcode-run) what it can of what was disabled or
  removed when the run ends, not what was read or started. `xcodebuild` needs that connection. `generic` and `node` runs start
  [without it](isolation.md#a-run-without-launchd) ([Isolation](isolation.md#tier-b-the-task-sandbox)).
- **`network:` hosts are checked by name, not by what is sent to them, unless the task sets `inspect_tls: true`.** Inside a
  tunnel (every `https:` address) the sandbox's proxy sees no request, so a server you allow that also serves other names,
  such as a shared CDN, can be asked for those. [`inspect_tls: true`](tasks.md#inspecting-https) makes the proxy decrypt
  the traffic and refuse a request for another name. It is off by default, because programs that pin certificates stop
  working with it.
- **A sandboxed task that runs as your user reads and writes your temp directory under the `xcode` profile**, which your apps share. A name in `network:` that resolves to a LAN address is dialed ([Isolation](isolation.md#tier-b-the-task-sandbox)).
- **`shared` and `none` Apple containers reach your LAN and this Mac,** and each other. A `strict` one has its own network and a
  [firewall](isolation.md#the-network-of-a-strict-container) that leaves it the public internet only; that page lists what
  the firewall does not cover.
- **CI jobs on host routes are not sandboxed** ([Isolation](isolation.md#ci-jobs-on-host-routes)). On a Linux host they can read
  kinhin's token file, encrypted or not, and use Docker if the user that runs kinhin can ([details](runtimes.md#host-mode-on-a-linux-host)).
- **A Docker task shares its kernel** with your other Docker containers on a Mac, and with the host itself on Linux. It is
  hardened and firewalled in every isolation mode, but a kernel exploit gets out ([Tasks](tasks.md#docker-runs)).
- **A sandboxed task on Linux shares the host's kernel,** and reads whatever your user can read outside the [hidden
  folders](tasks.md#sandboxed-runs-on-linux). On Ubuntu it needs an AppArmor profile that lets any program use bubblewrap.
- **Task VMs and containers:** one left by a crashed process runs until the next sweep (the daemon sweeps every minute), and a `shared` Apple container can reach your LAN ([Tasks](tasks.md#vm-and-container-runs)).
- **With `job_resources:` on, whoever can edit a workflow picks the size of its VM or container**, a fork's pull request included. One job can then take its runtime's whole share and keep others waiting. Set `max_cpus` and `max_memory_gb`; it is off by default.
- **The toolchain cache is shared, writable and trusted by later jobs** under `isolation: none` when a project's `share_cache` is on. A job can plant content a later job uses, though each repository gets its own cache subdirectory (a forge that hands one repository's runner to another's job gives it that cache too). Under `shared` a job gets a private copy and its writes are discarded; under `strict`, the default, the cache is not mounted. It defaults to off and is always off for fork PRs and for jobs whose forge does not say whether they come from a fork. Keep it off for untrusted repositories.
- **The sandbox users' sudoers rule lets any program running as you start a shell as one of them**, without a password ([Isolation](isolation.md#a-separate-macos-user)). They have no rights of their own. `sudo kinhin sandbox install` and `uninstall` run the binary you name as root; `kinhin reset --scope sandbox` and the app's Settings → Sandbox uninstall ask for administrator rights and run `kinhin sandbox uninstall` as root.
- **Any process running as you can control the daemon** over its private socket (stop, token swap). The socket is 0600 in a 0700 directory and checks the peer's uid, not its code signature.
- **Softnet alone leaves this Mac's ports reachable.** With `tart_softnet: true` under `shared` or `none`, a job can
  connect to any port on the Mac through the VM's gateway, and send it multicast. `strict` VMs are cut off from multicast
  and from every port but DNS and DHCP.
- **Some attacks on isolation succeed, and not everything was attacked.** The task sandbox (also as a sandbox user),
  `runner_sandbox`, strict Apple containers, the Docker firewall (in Docker Desktop's Linux VM and an Ubuntu VM, not on a physical Linux host), Docker tasks,
  a strict Tart VM's reach to this Mac and to a second VM, and several runners in one macOS 26.6.2 or Ubuntu VM were
  attacked live for this release, on one Mac and in guests on it; the attacks that succeed are listed. Host routes, real forges or agents, and other
  devices on the LAN were not attacked ([Isolation](isolation.md#what-is-verified)).
- **The mise installer is not checksum-verified** in Linux image bakes (`mise.run` publishes no digest to pin).
- **The host-kernel and hypervisor boundary is only partly verifiable from inside a guest.** The hostile suite checks, as
  a root job, that a `strict` container cannot load a kernel module, open or `mknod` a host-memory or host-disk device
  node, open `/dev/kvm`, or hold `CAP_SYS_MODULE`/`CAP_SYS_RAWIO`/`CAP_SYS_ADMIN`/`CAP_MKNOD`, and that a `strict` Tart VM
  (whose own kernel it may still load modules into without reaching this Mac) has no mounted or writable host
  filesystem/Rosetta/virtiofs share, no host vsock service and nested virtualization off
  ([Isolation](isolation.md#what-is-verified)). Two surfaces it cannot reach from guest user space: a hypervisor memory-
  or disk-disclosure bug behind a device node (a VM's `/dev/mem` is its own guest memory, so the probe would always pass
  and is not written), and VMware/QEMU-style backdoor I/O ports and `fw_cfg`, which Apple Virtualization.framework does
  not expose and which no process can reach without a driver. kinhin relies on Apple's Virtualization.framework (Tart and
  Apple `container`) and the Docker/Linux kernel for the boundary itself; a hypervisor or kernel exploit defeats it.

## What stays your responsibility

- Token scopes: give each forge token only what [Forge support](forges.md) says it needs.
- `kinhin auth set` hides the token as you type it. Passing `--token` works but warns, because the value lands in shell history and the process list.
- Base images: the curated defaults are `:latest` tags a registry can republish. Pin one with `kinhin image digest` for reproducible bakes.
- A job runs as the guest's `admin` user with passwordless `sudo` (`root` in a container), or, in a shared guest with several runners, as its runner's own user (`kinhin-rN`), with no sudo unless `runner_user_sudo: true`. Isolation comes from the VM boundary, not from restricting the job inside it.

## Runner users in shared guests

Runners share a guest when `runners_per_vm` is above 1: Tart VMs and Linux containers under `isolation: shared` or `none`,
and [macOS Tart VMs only](isolation.md#several-strict-runners-in-one-vm) under `strict`. Each runner runs as its own
Unix user, `kinhin-r1`, `kinhin-r2`, and so on. This is on by default. Each user has its own primary group and a home
directory only it can read; its agent and work directories are mode 0750 and no other runner user is in their group.
The guest's SSH user keeps read access to them (on macOS through an ACL entry), so kinhin can still stream logs. See
[Runner users in shared VMs](runner-images.md#runner-users-in-shared-vms) for the directory layout.

This covers every forge. **Bitbucket is only partly isolated:** each runner has its own user, files and JDK copy, but its
OAuth client secret is passed in its arguments (`--OAuthClientSecret`), so a job on a sibling runner can read it with
`ps`. Use `runners_per_vm: 1` for Bitbucket repositories whose code you do not trust.

In a macOS Tart VM with several runners, kinhin turns off Tart's guest agent before any runner user exists, because the
agent would run commands as `admin` for them. Running `tart exec` by hand does not work in these VMs while the fleet runs
them.
Linux guests and VMs with one runner keep the agent. See
[Guest agent](isolation/macOS-VM-runner-hardening.md#guest-agent).

**Breaking change for jobs in shared guests.** Before, every runner in a guest ran as the SSH user (`admin`), with
passwordless sudo and write access to Homebrew. Runner users have neither by default:

- `sudo` in a job fails (on macOS and Linux guests alike), so steps such as `sudo xcode-select`, `sudo apt-get install`
  or writing under `/Library` stop working.
- On macOS, `/opt/homebrew` belongs to `admin`, so `brew install`, `brew upgrade` and `brew link` in a job fail. Tools
  already baked into the image still run. Install what jobs need in the image's provision script instead.
- On Linux, runner users join the `docker` group, and the group that owns `/var/run/docker.sock` when it is not root's,
  so jobs keep using the guest's Docker daemon. Docker access is root-equivalent inside the guest: a job that can use
  the socket can start a privileged container, become root and read every sibling runner's credentials, with
  `runner_user_sudo: false`. On a Linux guest with Docker, the user boundary protects runners from each other's
  mistakes, not from a hostile job; use `runners_per_vm: 1` for code you do not trust.

To give job users sudo back, set `runner_user_sudo: true` (top level of `config.yaml`; default `false`). Each runner user
then gets a passwordless sudoers entry in `/etc/sudoers.d/kinhin-rN` (owned by root, mode 0440, checked with
`visudo -c` before it is installed). A guest without `visudo` gets a warning and no sudoers entry, so its runner users
stay without sudo; that covers a guest with no sudo installed and one that has `sudo` but no `visudo`. Linux images
that kinhin bakes include `sudo` and `visudo`; an image baked by an older build does not, so rebuild it with
`kinhin image prepare`
(add `--image NAME` or `--all` for a named Tart image;
`--container`, `--container --pool NAME` or `--docker` for a container image). With sudo, a
job can become
root and read every sibling runner's credentials, so the user boundary no longer protects runners from each other's
jobs. Single-runner guests and host-mode runners are not affected by either setting.

If jobs need `sudo`, you can instead use `runners_per_vm: 1`, which gives each guest one runner, so no sibling's
credentials are there to read. Later jobs can still reuse the guest and its files when `vm.ephemeral` is `false`.

### Sandboxed runners

`runner_sandbox: true` (top level of `config.yaml`; default off) puts each runner of a Linux guest in its own sandbox, so
several jobs can share a VM with more between them than a Unix user. It applies only where the isolation mode is not
`strict`, so set `isolation: shared`; the default (`strict`) keeps one runner in each Linux guest and ignores it.

- Every forge gives each runner its own user (`kinhin-rN`). GitLab, Buildkite, Azure DevOps and Bitbucket runners get a
  private copy of their agent in `/opt/kinhin-runners/<runner>`.
- Each runner has its own PID, mount and IPC namespaces and a private `/tmp`, `/var/tmp`, `/dev/shm` and `/run/lock`,
  so it cannot list or signal another runner's processes or leave it a file or shared memory.
- It has no supplementary groups, no capabilities and `no_new_privs` set, so `sudo` fails and `runner_user_sudo` is
  ignored. The Docker, containerd and Podman sockets are masked. Jobs that need `apt-get` or Docker will fail.
- It cannot log in again as its own user. A guest with `sshd` gets `DenyUsers kinhin-r*`
  (`/etc/ssh/sshd_config.d/001-kinhin-runners.conf`), so a key a job adds to `authorized_keys` is of no use;
  registration fails if kinhin cannot reload `sshd` and confirm the rule. The system D-Bus socket and `/run/user` are
  hidden, so a job cannot start work under a `systemd --user` manager. `cron` and `at` need their set-user-ID or
  set-group-ID helpers, which `no_new_privs` disables.

**This is weaker than one VM per job.** All runners share the guest's kernel and network: a kernel exploit defeats the
sandbox, and runners can reach each other's listening ports and any network service in the guest. A service that runs
commands for whoever connects (an SSH server other than OpenSSH's `sshd`, or a daemon with a local socket that your image
adds) is a way out of the sandbox. Keep `strict` for code
you do not trust, including fork pull requests: with `isolation: shared`, a fork's job can be handed to a shared guest.
A runner that serves more than one job keeps its work directory between them; nothing is wiped per job.

It needs a Linux guest with util-linux and `CAP_SYS_ADMIN`: a Tart Linux VM, or an Apple container (kinhin adds the
capability). Elsewhere, including macOS guests and Docker containers, registration fails rather than running without a
sandbox. Host mode ignores the setting.

## For maintainers: CI and releases

- CI runs on a self-hosted Mac that also hosts the fleet, so fork PRs are never run there: the `fork` job gives them the
  same lint, tests and release build on a GitHub-hosted Mac. The workflow token is read-only and no workflow uses
  `pull_request_target`.
- The kinhin repository is public, so its org runner group must allow public repositories, limited to this one
  repository; fork workflows need approval for all external contributors.
- Put the signing and notarization secrets in a GitHub **environment** named `release` with required reviewers, and protect `v*` tags, so a pushed tag alone can't reach them.
- Actions are pinned to commit SHAs; bump them deliberately.
