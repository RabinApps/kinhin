# Changelog

## Unreleased

<!-- changelog: entries for the next release go here -->

**Security**

- A GitLab account whose path is a subgroup no longer gets host runners when a `runtime: host` route exists: any project in the subgroup could have run jobs unisolated on the Mac. Status and `kinhin doctor` name the account; its VM jobs go on. A GitLab job whose origin the server does not state is treated as untrusted, and runtime routes match repositories whatever their case.
- `share_cache` now gives each repository its own toolchain cache and image. Projects with equal toolchains shared one directory, so a job of one could plant code for the other. What an `isolation: none` job writes never reaches image bakes or `shared` runners. The cache also belongs to the server, so `acme/api` on two forges gets two. Each repository's image counts towards `max_project_images`.
- Project images have longer names, so a repository cannot pick toolchains until its image gets another repository's name. Every project image is rebuilt once, and jobs run on the base image meanwhile; kinhin deletes the old ones in its daily sweep.
- Tart VMs no longer get this Mac's clipboard or microphone. A Tart from before May 2024 cannot refuse them; kinhin then logs a warning, and `strict` needs a newer one anyway.
- `strict`: a runner that finished unseen is cleaned up beside its siblings, a guest that may have run a job is deleted after a restart instead of registered again, connections without a pinned host key are refused after a restart too, live logs no longer follow links a job plants, and clean-up also removes launchd jobs and crontabs put back while it runs.
- A malformed id from an Azure DevOps or Buildkite server can no longer crash the daemon or redirect a request. GitHub scale-set, runner-version and registry answers are size-capped, "Open in browser" opens only http(s) links, and alerts can no longer mention people or channels in Slack or Discord.
- Logs mask known secrets before the pattern rules run and before an error body or a tool's output is cut, and also mask them percent-encoded or in base64. kinhin warns when a task secret is too short (under 8 characters) to mask.
- `sudo kinhin sandbox install` copies tools without following planted links, refuses unsafe destinations, checks the whole `srt` package, and refuses a program whose libraries would be missing from the copy. `--dry-run` lists these steps.
- A retried task never starts in an earlier attempt's directory, artifacts are not collected through a link put in place of the work folder, and `allow_read:` refuses other spellings of protected folders.
- `kinhin config import` also lists settings that change trust (servers, host routes, weaker isolation, shared caches, sudo) and warns when an account's stored token would go to another server.
- The Docker Hub cache no longer serves its debug port to job containers. One that is already running changes the next time it starts.
- **Breaking:** on a Mac, a task sandboxed as your own user (`isolation: shared` with the sandbox) is refused until an administrator allows it, because such a task can read the variables of your other programs. Allow it with `sudo "$(command -v kinhin)" sandbox allow-own-user` or the new switch on the app's Isolation page, which asks for an administrator's name and password; `refuse-own-user` turns it off again. The answer is a file only root can write, so nothing running as you can turn it on. `isolation: strict` sandboxed tasks, which run as a sandbox user, and Linux hosts are not affected. While it is off, the Isolation page's banner is no longer a warning.
- Sandboxed tasks on a Mac can no longer use POSIX shared memory, so one run cannot leave a message there for another. This holds under every profile and for sandbox users. kinhin now starts `srt` through a small launcher that adds the rule; a run it cannot protect ends with exit 97 before your command starts.
- Bitbucket under `strict`: a step can put no more on the Mac's disk through its shared folders than `vm.disk_gb` (50 GB if unset). Those folders, and every folder Atlassian's runner writes to, are on a disk image of that size of the runner's own, so a write past it fails, however fast or short the step; a step whose command fails on a full disk is told the limit. kinhin also stops a step that leaves less than `reserve.disk_gb` free and deletes its files. The disk keeps the space of its fullest step until the runner stops ([the disk limit](docs/forges/bitbucket.md#the-disk-limit)).
- Bitbucket under `strict`: the runner on the Mac reaches only port 443 of public addresses, through an HTTPS relay in kinhin's helper. On macOS 26 its sandbox let it reach port 443 of this Mac and of your local network, because macOS 26 ignores sandbox rules about the Mac's own addresses. The sandbox now allows one random port, the relay's, which refuses this Mac, private, link-local, CGNAT and multicast addresses whatever name leads there. Another machine of your network listening on that port number could still be reached. No Bitbucket step has run through the relay yet ([how it works](docs/forges/bitbucket.md#how-strict-runs-a-step)).
- kinhin can delete what a job or task leaves in folders nested deeper than a path can name. Such files stayed on the disk.
- No GitHub, Gitea or Forgejo registration token or scale-set JIT config is in a process's arguments any more, where `ps` showed it to every user of the machine and printed it into the log of a job that ran `ps`. A single runner in a Tart VM or container, and every host runner, passed the GitHub token to `config.sh` as `--token` and kept a scale-set runner's JIT config in `run.sh`'s arguments for as long as it ran; host-mode Gitea and Forgejo passed the token to `register` as `--token`. They now use an environment variable or an owner-only file, as runner users already did. A job of the same user can still read them ([Security](docs/security.md#known-limits)).
- A quote mark followed by a combining accent, in a value kinhin puts into a shell command or script, can no longer end the quoting and run the rest of the value.

**Added**

- Queue ETA (off by default): set `eta.enabled: true` in `config.yaml` and `kinhin eta status` reports whether the local timing store is enabled and built, shows sample progress while it is building (`12 of 20 finished jobs recorded`), and gives an estimate of the seconds to clear the current queue from finished-job durations, queue depth and effective job capacity. Failed, cancelled, timed-out and skipped jobs are kept with their outcome but do not count as samples, so they do not lower the mean duration. The queue-clear estimate accounts for jobs already running, uses each runtime's own samples and job slots, and schedules each queued job on the next free slot. It carries a confidence level (`low`, `medium` or `high`) from sample spread, recency and runtime mix, shown in the status line, as `queueClear.confidence` in `--json`, and as an indicator in the ETA card; the CLI rounds the estimate to the nearest quarter second. `--json` includes `samples`, `minSamples`, `lookbackDays` and the `queueClear` estimate. The Fleet tab shows a **Queue ETA** card with off, store-empty, building-samples and ready states and an info button that explains the estimate; queued jobs show their estimated finish, running jobs show their remaining time, and the pipeline sheet shows per-job and per-step estimates. `kinhin eta clear --yes` empties the store and `kinhin eta rebuild --yes` rebuilds it from persisted history, the engine's captured job traces and recent finished-job durations listed by attached forges (GitHub, GitLab, Gitea 1.25+, Buildkite, Azure DevOps and Bitbucket; Forgejo is skipped), so the rebuild works after a restart; duplicate jobs are kept once and `nothing to rebuild` is reported only when no source has a record; the SQLite store lives at `Application Support/Kinhin/eta.sqlite` and holds no credentials. See [ETA](website/guide/eta.md).
- `image_bake_timeout` in the config, and `kinhin image prepare --timeout`, set how long each install step of an image bake, and for Docker the start and the commit, may take (such as `45m` or `2h`, from 1 minute to 1 day), on every runtime. Both are optional; without them each step keeps its default. See [Time limits](docs/runner-images.md#time-limits) ([#321](https://github.com/RabinApps/kinhin/issues/321)).
- Bitbucket under `strict` on a Linux host: the runner can stay on the host and run each step in a fresh Docker container. Atlassian's runner is in a bubblewrap sandbox with Landlock and a network of its own, and its step folders are on an ext4 disk of `docker.disk_gb` mounted with `fuse2fs`. It is not served yet: it waits for a live run, and only a debug build with `KINHIN_TRIAL_BITBUCKET_DOCKER=1` tries it. `kinhin doctor` lists what the host needs ([Docker steps on a Linux host](docs/forges/bitbucket.md#docker-steps-on-a-linux-host)).
- `docker.disk_gb` sets the size of the step folders' disk for a Bitbucket runner kept outside its Docker steps.
- Bitbucket under `strict` also serves steps in fresh Linux Tart VMs and in fresh Apple containers, as it does in macOS Tart VMs: the runner and its credential stay on the Mac, and each step gets a guest of its own, deleted afterwards. Give the Linux image or the container pool a `linux` label and ask for `runs-on: [self.hosted, linux.shell]`; a container pool must not have `docker: true` or widening `flags:`. Both passed live runs against Bitbucket Cloud, including a hostile step ([Linux steps](docs/forges/bitbucket.md#linux-steps), [Apple container steps](docs/forges/bitbucket.md#apple-container-steps)).
- The baked Linux container image now includes `zsh` and `rsync`, as well as `git`, `jq`, `sudo` and `unzip`, so the default pool satisfies Bitbucket's non-interactive Linux guest preparation. Existing images need a re-bake with `kinhin image prepare --container` (or `--docker` for Docker pools).
- `inspect_tls: true` on a sandboxed [task](docs/tasks.md#inspecting-https): the sandbox's proxy decrypts HTTPS to the hosts in `network:` and refuses a request meant for another site the same server hosts. It is off by default, because programs that pin certificates stop working. `kinhin task add --inspect-tls` sets it, and the New Task sheet gains an **Inspect HTTPS** checkbox under the network hosts.
- The app's Isolation page names what a sandboxed task can still reach: its banner has an info button that opens the list. The banner now says what is open (a task sandboxed as your own user can read the variables of your other programs, and the `xcode` profile also reaches `launchd` and your temp folder) instead of "some sandbox attacks succeed".
- [Tasks](docs/tasks.md#docker-runs) can run in Docker: `runtime: docker` runs each one in a fresh container, deleted afterwards. It is always hardened and behind the strict firewall (public IPv4 addresses only), with no host folder or Docker socket. It is an addition: VM, Apple container and sandboxed tasks work as before. On a Linux host it works under `isolation: strict`. On a Mac all Docker containers share one VM, so `strict` still refuses it and the task must say `isolation: shared`. `kinhin task list` and the app call it a Docker container, never a VM. In the app, choose Docker under Isolation in the New Task sheet.
- [Sandboxed tasks on a Linux host](docs/tasks.md#sandboxed-runs-on-linux): `runtime: sandboxed` with `isolation: shared` now runs there too, through bubblewrap, with the same `network:` list, `allow_read:`, secrets and artifacts as on a Mac. A run cannot see your other processes, shared memory or sockets. It needs bubblewrap, `socat`, ripgrep, Node and the pinned `srt`; kinhin refuses the task, naming what is missing, if the system cannot provide the sandbox. `strict` with `sandboxed` stays Mac only.
- On Ubuntu 22.04, 24.04 and 26.04, `kinhin setup repair docker` [installs Docker](docs/install.md#docker-on-linux) from Ubuntu's packages. It shows the `sudo` commands and runs them only after a yes or `--yes`, says that the `docker` group is like root, and tells you when a new login or a restart is needed. If Docker is there but refuses your user, it offers only the group step. Other distributions get a link, and healing never installs Docker on Linux. Before, the command asked for Homebrew there.
- `kinhin doctor` shows the Docker Desktop and runc versions in use and warns when they have a container escape that is already fixed upstream (runc before 1.2.8, 1.3.3 or 1.4.0; Docker Desktop before 4.44.3, or before 4.71.0 for Docker Model Runner). It also shows the age of the Linux kernel Apple containers boot, which nothing updates on its own, and the command to update it. These are warnings and never make the report not ready. See [Runtime versions](docs/isolation.md#runtime-versions).
- `kinhin toolchains inspect` reads every repo the `projects:` config selects through the forge (each account's tree and the files the toolchain detector needs), and reports each repo's dependencies, recommended toolchains and what its config does not declare yet. `--project owner/name` shows one repo's evidence, `--ref` picks a branch or tag, and `--json` prints the result. The Toolchains page shows the same inspection. See [Inspecting your repos](docs/toolchains.md#inspecting-your-repos).
- Task secrets can also be environment variables: a `secrets:` entry may be written as `{keychain: ITEM, env: true}`, and the New Task sheet gains an **Env** toggle per secret (disabled when Isolation is None); a task's detail view shows **Also an env var** on its env secrets. The value is then exported as `$NAME` for the run, so a program that reads `process.env` runs unchanged, while the owner-only file under `$KINHIN_SECRETS_DIR` is still written. Plain `NAME: ITEM` entries stay file only. `kinhin task add --env-secret NAME=ITEM` writes an env secret (and `--secret NAME=ITEM` stays file only). `env: true` is refused under `isolation: shared` and `isolation: none`, where another job of your user can read the run's environment; a `strict` tier keeps it inside its own VM, container or sandbox user. See [Secrets](docs/tasks.md#secrets).
- `runners_per_vm` (1 to 8, default 1) applies under `strict` too: a macOS Tart VM hosts that many runners, each its own guest user, so `strict` no longer halves the macOS jobs Apple's two-VM limit allows. It is weaker than one job per VM: the jobs share the VM's kernel, disk, temporary directories and remote-host network ([what it leaves open](docs/isolation.md#several-strict-runners-in-one-vm)). kinhin replaces the guest `admin` user's password first and removes a finished runner's user while its siblings work; `kinhin doctor` warns while it is on. GitHub (not scale sets), Gitea and Forgejo only. On macOS guests kinhin installs pf `rdr` rules and a root gatekeeper daemon that closes or drops a runner user's local TCP and UDP connections (IPv4 and IPv6, loopback and VM addresses) to a socket another runner user owns; own-user loopback and admin or system traffic pass, and a startup probe fails closed. Attacked live on macOS 26.6.2: sibling TCP and UDP connections failed over IPv4, IPv6 and the VM address, including proxy-alias source spoofing, while own-user and admin positive controls passed; destination-alias and UDP source spoofing also failed. Under `strict`, Linux Tart VMs, containers and host routes keep one runner, because a Linux guest's network stack is fully shared; so does every VM of a fleet with an account that cannot share one. `kinhin doctor`, `kinhin config validate` and the app's Runtimes page say which applies. The lock also switches Screen Sharing off, and the cleanup of a finished runner now sweeps every directory a live attack found a runner user could write to (system daemon directories on macOS, `/var/crash`, `/run/lock` and `/dev/mqueue` on Linux), and checks the same list. Attacked live on macOS 26.6.2 and Ubuntu: no file, key or environment leak was found, and two things stay open (a runner user sees the other's command-line arguments in `ps`, and on macOS can restart the other's and the admin user's `launchd` jobs with `launchctl kickstart -k`). The cleanup also removes the finished user's System V shared memory, queues and semaphores on macOS, as it already did on Linux, and on macOS unlocks files and folders the job locked (`chflags uchg`) before deleting them. Later live attacks by a runner user that failed: on macOS, debugger access (`task_for_pid`) to the other's process and reading or removing its shared memory; on Linux, `ptrace`, `/proc/PID/mem`, `systemctl`, `systemd-run`, `loginctl` and `pkexec`. After the cleanup, a search of the whole guest for files with the finished user's id found none on either system. Tart's guest agent is stopped in these macOS VMs (see under Changed).
- A new experimental guide, [iOS builds on Linux](docs/ios-on-linux-builds.md), with a tested recipe (`examples/linux-ios-build/`): bake a Linux container image that builds an unmodified Xcode project for iOS with the SweetPad CLI, as a `strict` task or CI job. It needs an SDK exported from your own Xcode; signing and x86-64 are untested.
- A [CI cost calculator](https://kinhin.dev/calculator) at `/calculator`, linked from the site navigation: enter your GitHub Actions minutes to compare GitHub and Blacksmith list prices with a financed Mac mini or Linux mini PC. It checks the host CPU and RAM against the default reserve, sums Tart macOS, Tart Linux, Apple container and Docker runner rows, enforces the two-macOS-VM cap and Docker slot limit, and shows what fits or by how much the setup is over. It uses current Apple and Linux example prices, all editable, keeps its data in `website/src/lib/ci-cost.ts` and `website/src/lib/ci-cost-machines.ts`, and loads its maths and Customise panel only when needed.

**Changed**

- The menu bar app asks before it stops or pauses the fleet, from the Fleet screen and from the menu (⌘K, ⌘P). Resume and Shortcuts do not ask.
- `kinhin config reload` asks first while the fleet runs: it shows how many instances there are and how many have a job, and afterwards says whether the fleet is still running. A script needs the new `--yes`; without a terminal and without it the command exits with 2.
- **Breaking:** each Tart guest OS has its own provision script: `tart.macos.provision_script` bakes into every macOS Tart image and `tart.linux.provision_script` into every Linux one, picked by the OS the bake finds in the VM, so a script no longer has to branch on `uname -s`. An `images:` entry can set its own `provision_script`, which replaces the `tart:` one for that image. The top-level `provision_script` is refused; `kinhin config migrate` moves it under both `tart.macos` and `tart.linux`. The setup checklist has a row for each script ([runner image recipes](docs/runner-images.md#what-a-recipe-is)).
- The README, install, hardware, runtimes and architecture docs, the quick start, the install skill, the site metadata and the docs design now say kinhin runs on an Apple Silicon Mac or a Linux machine, and which runtimes each host has (Docker on Linux; Tart, apple/container, Docker and host mode on a Mac).
- Azure Pipelines is supported on Azure DevOps Services, no longer experimental: `kinhin auth add` stops warning about it and the app drops its badge. It runs under `isolation: strict`: a job can read its agent's credential, so kinhin holds each job until Azure confirms that its agent is disabled. A hostile job can then not read or run another job, but it can still take jobs away from its pool, so give code you do not trust a pool of its own ([how it works](docs/forges/azuredevops.md#how-strict-serves-azure-devops)). Scale from zero needs an offline [placeholder agent](docs/forges/azuredevops.md#empty-pools) in the pool. Tested live under `strict` on apple/container and on Tart macOS and Linux VMs, with a hostile job on each, and under `shared` on Docker; Azure DevOps Server, several Macs on one pool and real application builds are untested. See [what has been tested](docs/forges/azuredevops.md#what-has-been-tested).
- Buildkite is supported, no longer experimental: `kinhin auth add` stops warning about it and the app drops its badge. Tested live against Buildkite on apple/container and on Tart macOS and Linux VMs under `isolation: strict`, scaled from zero. Docker and `isolation: shared` have not been run live, nor has a hostile job that tries to take another job with its agent's token. See [what has been tested](docs/forges/buildkite.md#what-has-been-tested).
- Bitbucket Pipelines is supported, no longer experimental: `kinhin auth add` stops warning about it and the app drops its badge. `strict`, the default, serves steps in Tart VMs (macOS and Linux) and Apple containers; Docker and the host need `isolation: shared`. Steps need `min_runners: 1` with `max_runners: 2` or more. Tested live against Bitbucket Cloud with `shared` on Docker and apple/container, and under `strict` on Tart macOS and Linux VMs and apple/container. It has not run live on Tart under `shared` or on the host runtime. See [what has been tested](docs/forges/bitbucket.md#what-has-been-tested).
- On a Linux host, the CLI's help and messages say "this Linux host" where they said "this Mac", `kinhin task list` included. `kinhin config export` and `import` speak of "another machine", as a config can move between a Mac and Linux. Tasks that need a VM or an Apple container show `cannot run` there and are refused with a message that names Docker and the sandbox. `kinhin task set-secret` says the value went into the token file, and whether that file is encrypted, where it said "Keychain".
- On a Linux host, storing a token or secret at a terminal now asks whether to encrypt the file it goes into (Enter means yes). kinhin makes the key, sealed with `systemd-creds` where that works and otherwise in `~/.config/kinhin/token-key`, and the CLI and daemon find it by themselves. Scripts are not asked: without a key the file stays plain, and the command says so. When the key is sealed, the command warns that the secrets can't be read on another machine or after a reinstall.
- On a Linux host, `kinhin task analyze` suggests `runtime: docker` with the image from `docker:`, where it suggested a macOS VM that cannot run there. It warns that an Xcode project needs a Mac.
- A [task](docs/tasks.md#start-from-a-file-or-folder) that runs `kinhin-toolchain install` in a VM or container can use the installed tools in the rest of its `run`. Before, the install worked but the next command was not found, which broke every suggested task with a tool its image lacks. `kinhin task check` looks for the tools after that install.
- The Toolchains page is repo first. It summarises the repos your `projects:` select (covered, missing, no recommendations, not inspected), lists them with a filter, and opens each repo's dependencies, recommended toolchains, declared toolchains and image. Base images and the catalog stay below it. It still changes nothing.
- The New task sheet is one smooth scrolling column. Check sits at the bottom under Secrets, and environment variables and secrets are separate key/value rows with masked values and an eye button while entering them. Secret values go to the Keychain and are never shown again after the task is saved.
- The Tasks flow and New task sheet are translated into all seven app languages, including the task engine's structured error reasons (cron, source, store, sandbox, runtime and check), saved run reasons, analysis warnings and check summaries. The CLI keeps English output, and runs saved before structured reasons display their stored message verbatim.
- Task sandbox hardening: after a sandboxed `xcode` task that runs as your own user (`isolation: shared`), kinhin puts your login session's `launchd` jobs back: it enables what the run disabled, disables what it enabled, and loads again a job the run removed if it has a file in a LaunchAgents folder, with a warning in `kinhin logs` for each. Such a run keeps its connection to `launchd` because `xcodebuild` needs it. What the task read or started is not undone, and a change you made yourself during the run is put back too ([what is put back](docs/isolation.md#what-kinhin-puts-back-after-an-xcode-run)). The docs now also say that such a task can remove a loaded agent that is not running, which they did not.
- Task sandbox hardening: a sandboxed task that runs as your own user (`isolation: shared`) with the `generic` or `node` profile now starts without a connection to `launchd`, so it can no longer print your login session's services and `launchctl setenv` variables, start a loaded agent, or disable or enable your agents. kinhin starts the run through `kinhin sandbox detach`, the step a sandbox user's run already takes, and the run ends with exit 98 ("kinhin: the run can still reach launchd; nothing was run") if `launchd` still answers. The `xcode` profile keeps its connection, because `xcodebuild` cannot open a project without one, so that [known limit](docs/security.md#known-limits) now covers `xcode` tasks only ([Isolation](docs/isolation.md#a-run-without-launchd)).
- **Breaking:** in a sandboxed task under `isolation: shared` with the `generic` or `node` profile, nothing can look your account up any more: `whoami` and `id -un` print the numeric user id, `ssh` refuses to start ("No user exists for uid …"), so git over SSH does not work, Node's `os.userInfo()` throws, and `launchctl` answers nothing. kinhin sets `USER` and `LOGNAME` (the task's own `env:` wins) and writes a `~/.gitconfig` in the run's home with your full name and `user@hostname`, so `git commit` works; git over HTTPS to an allowed host works as before. A task that needs the lookups can run in a VM, or with `profile: xcode` if you trust its code ([what stops working](docs/isolation.md#a-run-without-launchd)).
- **Breaking:** a task with `isolation: strict` (the default) and `runtime: sandboxed` now runs as a separate macOS user and is refused until `sudo kinhin sandbox install` has created one. Set `isolation: shared` to keep running it in the sandbox as your own user. `kinhin task list` gains a `RUNS IN` column (`runsIn` in `--json`).
- The desktop app tells the two task sandboxes apart ("Sandbox user" and "Sandbox (you)"), says on the Isolation page and in New Task whether the sandbox users are installed and can reach Node, ripgrep and `srt`, and offers the commands to copy. It never runs `sudo`.
- Task sandbox hardening: a sandboxed run can no longer read your home folder, other volumes or shared temp folders beyond its own directory and tools, `/private/var/tmp` included (a new `allow_read:` task key opens more), SwiftPM's and `xcodebuild`'s caches are per run and `node` no longer writes your temp directory, processes a run leaves behind are ended (a `setsid` child included), artifact collection leaves out anything named `.git`, a task's `network:` refuses private network addresses and needs a port on a loopback host (`localhost:3000`), and `kinhin` and the app hide their own environment from other processes of your user.
- The app window can no longer be made narrower than 650 points, where its text used to break letter by letter. Below 860 points the sidebar folds to icons (your own choice is kept for wider windows), rows, forms and tables rearrange to fit, and sheets are at most 600 points wide.
- Hardening from a hostile-input review of the host side. A repo's `.kinhin/config.yml` can no longer name an install source in a toolchain version (`typescript@git+https://…`, `npm:` aliases, paths or options: versions are letters, digits and `. _ + -`), and its YAML is refused when aliases would expand past 2000 nodes or 16 levels. Forge replies can no longer crash or stall the daemon (an overflowing `total_count`, endless pages, repo names with `../` or `?`, a GitLab `X-Next-Page` that loops, a GitHub scale-set queue or Actions URL on another host), response bodies are capped (32 MB for the API, 64 MB for a job log, the repo-file size for a repo file); on Linux, which cannot cancel a transfer mid-stream, the cap is checked after the body is read, and a redirect to another port is no longer followed, nor are redirects on the Ollama, registry, runner-version, Openverse and telemetry requests. The Ollama host may not carry a user name or password.
- The support bundle and logs now mask webhook URLs (Slack, Discord, Teams, ntfy and other `/webhook/` paths), JWTs, AWS access keys, `sk-` API keys, npm and Slack tokens, PEM private keys and URL passwords that contain `/`.
- Forge, runner and model text (job and step names, titles, branches, advisor replies, MCP results) is stripped of terminal escapes, C1 controls and bidi overrides before it is printed, and every MCP result is redacted. The MCP server refuses lines over 4 MiB and ids that are not a string, number or null, and its tool descriptions say that forge text is untrusted. In the CLI, `--` ends flag parsing everywhere and a value of `--json` no longer switches the output mode.
- The daemon socket drops a client that has not sent its request within 10 seconds (32 slow clients could keep the app out), refuses to start over a live socket, a symlink or another file, and the client refuses replies over 16 MiB. `daemon.lock`, the socket directory, log files and state files no longer follow a planted symlink; a state file over 64 MiB or that is not a regular file is set aside like a corrupt one; a log that cannot rotate keeps logging.
- `kinhin config import` reads at most 1 MiB, rejects invalid UTF-8, writes its `.bak` atomically and lists the keys that run code (`provision_script`, `base_image`, `container.flags`, storage paths and so on) for review. A `scale_set` value with a newline can no longer add keys, and toolchain entries are stored trimmed.
- `Shell` flushes a trailing partial UTF-8 character to `onStdout` at end of output. The guest log tail drops the record separator from job output and restricts marker fields, so a job cannot forge a header for another runner's log, and its buffers are bounded. Registration scripts quote runner names in their `echo` lines, and the Docker registry cache address must be an IPv4 address.
- Hardened the shared toolchain cache against a hostile guest job: a file with a far-future mtime can no longer pin the cache past `max_gb` or `max_age_days` (such a file is judged by its change time), a file rewritten after the sweep's walk is kept instead of deleted, a project's cache scope is always one safe directory name, and `toolchain_cache_path` may not contain `:` or control characters.
- A daemon restart (`kinhin daemon restart`, `kinhin update`, the app) also waits for running [tasks](docs/tasks.md) and holds new runs until it is done. It is refused, not forced, if a task is still running after the wait; `--force` restarts anyway.
- Under `isolation: strict`, a Tart VM can no longer reach ports on this Mac other than DNS and DHCP, or send it multicast (Softnet alone allows both), and a VM whose SSH host key cannot be pinned is deleted instead of being connected to unverified. This needs a current Softnet (checked with 0.26.0). See [Isolation](docs/isolation.md).
- **Breaking:** under `isolation: strict` (the default), each Apple container (runner or task) now runs on its own network, so it cannot reach other containers; if the network cannot be created, the container does not start. `strict` also refuses the `container.flags` that widen access (`--ssh`, `--publish-socket`, `--publish`, `--cap-add`, `--kernel`, `--kernel-arg`, `--init-image`, `--network`, `--virtualization`, `--env-file`, `--masked-path NONE`, `--read-only-path NONE`, host mounts), pools with `docker: true`, and the Docker runtime on macOS (Linux hosts keep it). Those pools start no runners and `kinhin doctor` names them. Set `isolation: shared` to keep them.
- **Breaking:** under `isolation: strict` (the default), an Apple container, or a Docker container on a Linux host, now reaches public IPv4 addresses only. A firewall refuses this machine, the LAN, VPN and Tailscale addresses, other containers, IPv6 and connections from outside, and names resolve through public DNS (1.1.1.1), so a self-hosted forge, registry or mirror on a private address is out of reach: set `isolation: shared` for it. kinhin builds the firewall image on first use (about 80 MB downloaded; Apple `container` 1.7 or later), probes every container from inside before anything runs in it and removes one that can still reach the gateway. `strict` also refuses the `--runtime` flag. Checked with `container` 1.7.1 and with Docker on a Linux host, rootful and rootless. See [Isolation](docs/isolation.md#the-network-of-a-strict-container). An account whose `instance` is a private address or a local name gets no runner under `strict`, and `kinhin doctor` and `kinhin status` name it. `kinhin doctor` also reports a Tart, Softnet or Apple `container` too old for `strict`.
- **Breaking:** under `isolation: strict` (the default), Gitea and Forgejo runners now register as ephemeral. Gitea 1.24+ and Forgejo 15+ give such a runner one job and remove it afterwards, so job code cannot use its credentials to fetch another. Older servers (Forgejo 11 LTS included) ignore this and leave the credential valid even after the instance is deleted, so `strict` starts no runner for them: their jobs wait, and `kinhin doctor` and `kinhin status` name the account. Upgrade the server (these releases no longer get updates; Forgejo 11 LTS can go straight to 15 LTS) or set `isolation: shared`. The Gitea runner list is now read in full, not just its first page.
- Under `isolation: strict`, a GitLab runner's authentication token is revoked before the job's first stage, so a job that reads it cannot take another job. kinhin deletes the runner after its job. A job fails without running if the token cannot be revoked, and a job using `run:` (CI/CD steps) fails.
- **Breaking:** `isolation: strict` (the default) serves Bitbucket accounts in macOS Tart VMs only, because a job that shares its guest with the runner can use the runner's credential to take another job. The runner and its credential now stay on the Mac, in a sandbox, and each step gets a fresh VM. This needs `kinhin setup repair host-agent`, and steps without an `image:` ([how it works](docs/forges/bitbucket.md#how-strict-runs-a-step)). Bitbucket jobs on Linux VMs, containers, Docker and host routes stop getting runners on upgrade: they wait, and `kinhin doctor` names what is refused. Set `isolation: shared` on the account (in the app under Isolation → Accounts, or in config.yaml) or fleet-wide to keep using them ([Isolation](docs/isolation.md#forges-strict-refuses)).
- Under `isolation: strict`, a Buildkite agent registers with a job acquisition token for one job, through the Stacks API, instead of the cluster agent token; an instance with no job to take waits, unregistered. Its result reaches telemetry even when it finishes between two polls. When its jobs cannot be taken, `kinhin status` and the alert webhooks say so, and kinhin asks less often. Buildkite accounts whose labels name no `queue` now use the cluster's default queue, whatever it is called.
- **Breaking:** `isolation:` is new, and unset it means `strict` for every runner VM and container: one job per runner, and one runner per VM unless `runners_per_vm` is higher (Bitbucket outside macOS Tart VMs, and Gitea or Forgejo servers older than Gitea 1.24 or Forgejo 15, are refused; Azure DevOps runs one runner per VM only), no shared toolchain cache, `runner_user_sudo` ignored, Linux containers with reduced capabilities, and Tart Softnet required, so VMs do not boot until `softnet` is installed. Set `isolation: shared` to keep the old behaviour; the shared cache is then a read-only seed and each instance writes to a private copy. Host-route CI jobs are not sandboxed. See [Isolation](docs/isolation.md).
- **Breaking:** with `runners_per_vm` above 1 and `isolation:` unset or `strict`, jobs that share a macOS Tart VM no longer have `sudo` and cannot install Homebrew packages: beta 9 ran them all as the guest's `admin` user, and each now runs as its own user, with `runner_user_sudo` ignored. Linux Tart VMs and containers now take one job each. Set `runners_per_vm: 1` if a job needs `sudo`, or `isolation: shared` to keep the old density in trusted fleets. See [Isolation](docs/isolation.md#several-strict-runners-in-one-vm).
- A Tart VM or Linux container that runs several runners now gives each runner its own Unix user (`kinhin-r1`, `kinhin-r2`, …) by default, so one runner cannot read another's registration credentials or work directory (Bitbucket's OAuth client secret is the exception, below). That does not hold where a job can become root: on a Linux guest with Docker, where runner users can use the Docker socket, or with `runner_user_sudo: true`. Agent directories move (GitHub: `/opt/actions-runner-N`; Gitea: `/opt/gitea-runner/run-N`; see [runner images](docs/runner-images.md) for the other forges). GitHub registration tokens and JIT configs reach each runner through owner-only files and environment variables, not command-line arguments. The Gitea and Forgejo token also travels in an owner-only file, but `register` still takes it as `--token`, so it is in that process's arguments while it registers (before any runner starts). Each runner user gets its own copy of the mise, rustup and cargo state in its home directory: a clone on APFS that costs little until written, a reflink or full copy on Linux, so budget disk for one copy per runner. Single-runner guests and host-mode runners keep the shared layout. See [Known limits](docs/security.md#known-limits).
- Tart guests with several runners (`runners_per_vm` above 1) under `isolation: shared` or `none` now have the guest `admin` user's password replaced before any runner starts, as under `strict`. With the stock image password, a runner user could `su admin` and be root even with `runner_user_sudo: false`. Single-runner guests are unchanged, and with `runner_user_sudo: true` runner users are root anyway. The same lock was attacked live on a macOS and an Ubuntu VM and held.
- In a macOS Tart VM with several runners (`runners_per_vm` above 1), kinhin now turns off Tart's guest agent before any runner user exists, in every isolation mode, and deletes the VM if it cannot. The agent runs commands as the guest's `admin` user, who has passwordless `sudo`, and asks for no password. A live test showed that a runner user could connect to it over the VM's own vsock address and got an answer, which went round the password lock above; running a command through it was not attempted. With the agent stopped, the same live attack fails. Beta 9 had no separate runner users (every job in such a VM already ran as `admin`), so it had no such boundary to get round. kinhin reads the memory of VMs with several runners, and installs `kinhin toolchains add` in them, over SSH instead, only when it verified the VM's host key at boot. Running `tart exec` by hand does not work in the macOS ones. Linux guests refused the same connection in a live attack and keep the agent. VMs with one runner are unchanged.

- GitLab, Buildkite, Azure DevOps and Bitbucket runners that share a Tart VM or Linux container now each run as their own Unix user, like GitHub, Gitea and Forgejo runners: jobs there have no sudo unless `runner_user_sudo: true`. Bitbucket is only partly isolated, because its OAuth client secret is a process argument ([#199](https://github.com/RabinApps/kinhin/issues/199)).
- Strict containers have a smaller kernel attack surface. An Apple container under `isolation: strict` starts with eBPF and io_uring closed to jobs and user namespaces off, and is refused if those settings did not take effect; a Docker container is refused when the daemon runs it without a seccomp filter. Tools that need user namespaces (Chromium's own sandbox as a non-root user, `bwrap`, rootless Podman) need `isolation: shared` there. See [Isolation](docs/isolation.md#the-kernel-of-a-strict-container).
- `kinhin mobile init` hardening. The iOS lane now signs from a temporary keychain of its own and deletes it when the lane ends, also when it fails (fastlane's `setup_ci` left the distribution certificate behind, unlocked by an empty password, on runners that outlive the job); the Android lane no longer passes the signing passwords as Gradle arguments; generated workflows ask for a read-only token, do not keep it in `.git/config`, and write keys readable by the runner's user only. It refuses a project folder whose name a pipeline would read as code, and no longer writes through a symbolic link that leads out of the repository. Run `kinhin mobile init --force` to update an existing project.
- `kinhin start --install` (and the app) refuses to install the daemon from a disk image or another read-only volume, where the service would stop working once it is ejected. A failed daemon start no longer prints `launchctl`'s full description of the service, which includes its environment, and a systemd unit is refused when a path in it cannot be written safely.
- Log lines are stripped of terminal escapes, and a message with several lines is indented so it cannot pass for other log entries. Commands that kinhin prints for you to copy quote names that come from a repository.
- Website: the Worker answers 404 for `/cdn-cgi/` paths (it would fetch other sites' images or serve cached pages there), sends the security headers with every response, and links such as `/\host` are treated as external.

**Added**

- Start a [task](docs/tasks.md#start-from-a-file-or-folder) from a file or folder: `kinhin task analyze PATH` (and **New Task → Choose a File or Folder…** in the app) reads a folder's manifests and version files, or a script's extension, shebang and commands, and fills in the name, `run`, runtime, image, isolation, profile, timeout and network. Every field stays editable. A folder with a git remote is cloned in the run, a file's text is put into `run` as it is, and tools the image does not bake are installed first. A folder with no remote cannot be cloned into a VM, so it becomes `isolation: none` with a warning.
- `kinhin task check NAME|PATH` (and the **Check** card in the task's detail view) runs the task once on its own runner, with a `command -v` and version probe for each command the run names, catalog tool or not, in front of the unchanged command, then reports which tools were found or missing with the exit code and log tail. It is a real run: retries 0, no artifacts, `concurrency: allow`, the task's timeout capped at 10 minutes, and the run appears in the history with the trigger `check`. Exit 0 means every tool was found and the run succeeded.
- `kinhin sandbox install`, `uninstall` and `status`: an optional pool of hidden macOS users for `isolation: strict` tasks with `runtime: sandboxed`, so a task cannot read your processes' environment or your home. `install` and `uninstall` take `--dry-run`, and `kinhin doctor` reports the pool. The sudoers rule names one exact `launchctl asuser` command per user. `install` also copies the `kinhin` you ran to `/private/var/kinhin-sandbox/bin` and adds a line per sandbox user to `/etc/passwd`: before the task starts, the copy gives up the run's connection to `launchd`, so `launchctl`, `open` and services reached through `launchd` do not work there, and the `xcode` profile runs `xcodebuild` with device lookup switched off. On macOS 27.2 with Xcode 27.2 `xcodebuild` opens no project in such a run (SwiftPM builds work), so run it in a VM. Before and after each run the sandbox user's files are removed, including files a task locked (`chflags uchg`) in its temporary folder, which the `xcode` profile can write to; if anything is left in its home or temporary folder, that sandbox user is not used. If you installed the users from an earlier development build, run `install` again. Checked on macOS 26 in a VM. See [Isolation](docs/isolation.md#a-separate-macos-user).
- `kinhin toolchains add <id[@version]>... [--pool NAME]` adds catalog tools without a rebake: it writes them into that image's `toolchains:` and installs them on its running instances as the guest's own user, then adds them on top of the prepared image so new instances have them too (no base pull or full bake), and lists whatever it could not update. A new version of a tool (`pnpm@10` over `pnpm@9`, `node@22` after `node@24`) replaces the old one on running instances, in the image's record, and in each runner user's Flutter copy. See [Add a tool to running runners](docs/toolchains.md#add-a-tool-to-running-runners).
- `examples/linux-web-ci/provision-web-ci.sh` bakes PostgreSQL and Playwright's system libraries (Chromium, Firefox, WebKit) into a Linux image, for jobs on a no-sudo runner that cannot `apt-get` or run `playwright install-deps`. Rebuild an existing image with `kinhin image prepare --container` (add `--pool NAME` for a pool's own image)
- `kinhin update` updates kinhin (`--check`, `--force`, `--version vX`). A script or CLI-only install runs the new release's `install.sh`, after checking it against the release's signed file list; a Homebrew or global npm install is handed to brew or npm; a source build or anything else is left alone. An installed daemon is then restarted. Neither it nor `install.sh` quits or replaces a running app that may be running the fleet itself, unless you pass `--force`. `kinhin doctor` gains an `install:` row with where this copy came from and whether a newer release exists. See [Updating](docs/install.md#updating).
- When the app runs the fleet itself (no daemon), an app update waits for running jobs and starting instances before it relaunches, and starts no new ones meanwhile. **Update now** relaunches at once, which stops running jobs.
- **Settings → Command line tool** links the `kinhin` command to the CLI inside the app, for installs that made no link such as the DMG. It never replaces another `kinhin` that is not a link into a kinhin.app.
- The app warns when the daemon runs another version than the app, and can restart it, or point its LaunchAgent at the app's own CLI when it runs another copy. Installing the daemon from the app uses the CLI bundled in the app.
- `kinhin doctor` warns when more than one `kinhin` is on `PATH`.
- **First update from v0.0.1-beta-9:** it has none of the new drain protection, because the app doing the update is the old one. It relaunches without waiting, so update while no job is running.
- New ways to install: `install.sh --cli-only` (the command line without the app), `npx kinhin`, `npm i -g @kinhin/cli`, and the Homebrew cask `rabinapps/tap/kinhin` and formula `rabinapps/tap/kinhin-cli`. The script now leaves a copy that Homebrew or npm owns alone, and asks a running app to quit before replacing it. See [Ways to install](docs/install.md#ways-to-install).
- Releases add Linux CLI archives for arm64 and x86_64, `kinhin-arm64.dmg` under a fixed name, and `checksums.txt.sig`, an Ed25519 signature of `checksums.txt`.
- `kinhin daemon restart` restarts the installed daemon. It first stops new instances and waits up to ten minutes for those still starting (`--force` skips the wait), and a paused or stopped fleet stays that way. `kinhin status` shows `draining` (also in `--json`) while instances are held back; the daemon drops a hold whose command was killed within five minutes, and `kinhin resume` lifts it at once. The app's restart after an update does the same with a two minute wait. `kinhin status` says when the daemon runs another version than the CLI, and a LaunchAgent or systemd unit installed from a Homebrew or versioned folder now names the path that survives upgrades.
- `kinhin auth repair` restores the Keychain access of a rebuilt ad-hoc-signed app. macOS ties a Keychain item's access to the binary's code signature, so a new local build cannot read the token that the previous build saved until you approve it once. Run the command in Terminal.app, click **Always Allow** at the prompt, and restart the daemon. The command reads every token in the store (forge, alerts and telemetry) with the prompt allowed, then reads each again from a new process, because macOS remembers an **Allow** click only for the process that asked: a one-time **Allow** is reported as still blocked instead of as success. It never changes a token. Items left under the old `com.orchard.runner` service are included, unless the current service already holds the same account. `scripts/build-app.sh` prints the reminder after an ad-hoc build.
- The menu bar app now repairs its own Keychain access after a rebuild: **Diagnostics → Restore Keychain access** reads every item under kinhin's Keychain services (current and old) with the prompt allowed, then verifies in a fresh process, so you can click **Always Allow** on each prompt. `kinhin auth repair` only approves the CLI binary; the app binary is approved here.
- Local dev builds can now sign with a self-signed local certificate (`scripts/local-signing-setup.sh`, then `KINHIN_LOCAL_SIGNING=1 scripts/build-app.sh` or `scripts/dev-run.sh`), so an ad-hoc rebuild no longer changes the code identity and the Keychain prompt does not come back after each code change. Opt-in and dev-only: no Sparkle key, no hardened runtime, not notarized; ad-hoc stays the default and release signing is unchanged.
- On Linux, `KINHIN_TOKEN_SEAL=systemd-creds` keeps the token file's encryption key sealed by `systemd-creds` (`token-key.cred` next to the token files) instead of in an environment variable or key file. It needs systemd 256 or later for a non-root user; older systemd seals with the host key, which only root can use. `kinhin doctor` warns when tokens are stored in a plain file. See [Known limits](docs/security.md#known-limits).
- The engine and `kinhin` CLI build from source on Linux, where jobs run in Docker, tokens are kept in an owner-only file (encrypted with AES-256-GCM when you set `KINHIN_TOKEN_KEY`, `KINHIN_TOKEN_KEY_FILE` or a systemd credential named `kinhin-token-key`; a plain file becomes encrypted on its next write) and `kinhin daemon install` writes a systemd user service. No release binary yet; see CONTRIBUTING.md, "Linux".
- A `container.pools` entry takes `default: true`, so you can name the pool that takes the container jobs no pool's labels claim and the instances whose pool is unknown, instead of leaving that to the pool with the fewest labels (which could be a small Android or Rosetta pool and catch generic Linux jobs). Pools with no mark behave exactly as before; two marked pools are rejected with the fix. A pool that is `enabled: false` never takes the unclaimed jobs, whichever way it would have been chosen: the fallback runs among the pools that take jobs, and the mark of an off pool applies again when it comes back on. There is no `default_pool:` key (the mark sits on the pool, so an older spelling of it is refused as unknown). The app's container pool cards and Add / Edit sheet have a **Default** checkbox that sets and clears the mark, a card says whether a pool takes the unmatched jobs by the mark or by having the fewest labels, and a pool that is turned off says **Off** (its mark waits until it is back on). See [Several container pools](docs/runtimes.md#several-container-pools) ([#170](https://github.com/RabinApps/kinhin/issues/170)).
- Kinhin Relay support, opt-in and experimental: `kinhin auth relay` signs this Mac in to Kinhin Relay (hosted or self-hosted) with a device code, and the Mac then takes the GitHub Actions jobs Relay routes to it over Relay's machine protocol v2, with no GitHub token on the Mac. Each job runs in its own instance in the pool Relay names, and its CPU and memory use is reported when it ends. `kinhin relay settings|workspaces|share|jobs|feedback` manage the machine, and `kinhin pause` also pauses it on Relay. Without a Relay account nothing changes. See [Kinhin Relay](docs/relay.md).
- The app's setup now opens on a choice between **Single host** (the wizard as before) and **Multi-host** (try Kinhin Relay free for 7 days, deploy your own with alchemy.new, or sign in to one you already run), each card listing how the two differ. Accounts gains a Kinhin Relay card (workspaces and sharing), Fleet a Relay card (jobs waiting or sent elsewhere) and a Relay jobs list, and Settings a failed-job notification and the relay's cache and local-network settings.
- Kinhin Relay jobs now keep a tool cache per repo (restored for every job, saved only by default-branch jobs) and, on Docker pools, a Docker cache per repo, within the machine's size, total and expiry settings; `kinhin relay cache [clear]` and **Clear Caches…** in Settings clear them. Relay instances follow the fleet's `isolation:`, so under the default `strict` their macOS VMs always boot with softnet; with `shared` or `none` they do unless the machine allows the local network. `kinhin setup repair softnet` installs it. Quitting the app while a Relay job runs offers **Quit When It's Done**, and after an unexpected quit the app offers to send a crash report to the relay.
- Scheduled and ad-hoc tasks (`tasks:` in `config.yaml`, `kinhin task add|list|run|logs|history|enable|disable|set-secret`, a Tasks screen in the app). By default each run gets a fresh Tart VM; `runtime: container` uses an Apple container, and `runtime: sandboxed` or `isolation: shared` runs the task on this Mac under sandbox-runtime with a `profile:` of `generic`, `node` or `xcode`. No tier has been fully tested against hostile code. See [Tasks](docs/tasks.md).
- A task's `secrets:` reach each run as owner-only files in `$KINHIN_SECRETS_DIR`, one per secret. They are not environment variables unless an entry sets `env: true`, because a sandboxed task can read other processes' environment. Scripts read the file (`cat "$KINHIN_SECRETS_DIR/API_TOKEN"`); the files are removed after the run. See [Secrets](docs/tasks.md#secrets).
- The fleet and tasks share one limit, across processes: Apple's two macOS VMs and the instances this Mac fits. Waiting is first come, first served, and the fleet gives up an idle instance for a waiting task. A task VM or container left by a killed process is swept by the daemon and by the next run. See [Sharing the Mac with CI](docs/tasks.md#sharing-the-mac-with-ci).
- `runner_sandbox: true` runs each runner of a shared Linux guest as its own user in its own PID, mount and IPC namespaces, with no sudo and no Docker socket, on every forge. It needs `isolation: shared`, works in Tart Linux VMs and Apple containers, and is weaker than one VM per job. See [Sandboxed runners](docs/security.md#sandboxed-runners).
- `vm.disk_gb` grows each Tart VM's virtual disk to that size (`tart set --disk-size`) when a clone is created and when a stopped VM is recovered. It never shrinks a disk. Without it, Tart VMs keep the disk size of their image.
- `tart_cache:` (`max_gb`, `max_age_days`) bounds Tart's own OCI pull cache, which grew without limit (a host reached 144 GB). kinhin runs `tart prune` with those limits on the daily cache sweep and when disk pressure triggers healing, skipping while a `tart pull` or `tart clone` runs or a pull finished under an hour ago. Unset, nothing changes. See [Expiry and pruning](docs/toolchains.md#expiry-and-pruning) ([#175](https://github.com/RabinApps/kinhin/issues/175)).
- The healing agent's `prune_tart_cache` fix runs on disk pressure whenever `tart_cache:` is set, even with toolchain `auto_prune` off.
- `disk_gb` on `container:` and on each `container.pools:` entry sets the disk a Linux container runner is planned with, so pools with large toolchains can be planned at their real size. It is planning only: a container's root filesystem is not capped, and the top-level `disk_gb` still overrides every pool.
- `healing.idle_reclaim` (`auto`, `approval`, `off`) and `healing.idle_grace` (seconds, 600 by default): once the fleet has had no busy runner and no queued job for `idle_grace`, the new `reclaim_idle_instances` fix deletes the warm instances and the ready instances above `min_runners` and `min_idle`, plus any Tart VM with a generated instance name that no record tracks. Benchmark, image, image-bake scratch and hand-named VMs are never touched, and a fleet that turns busy defers the fix without spending an attempt. See [Healing](docs/healing.md) ([#176](https://github.com/RabinApps/kinhin/issues/176)).
- Host CPU and RAM pressure is a healing signal: sustained pressure (over 90% for 5 minutes) pauses warm top-ups and holds new spawns while work runs, and, unless `idle_reclaim` is `off`, brings on the idle reclaim (which still waits for approval under `approval`) as soon as the fleet is idle instead of waiting out `idle_grace`. A `host_pressure` signal shows in `kinhin heal` when that reclaim could act, or when it is `off`, so a busy fleet can hold spawns without one ([#176](https://github.com/RabinApps/kinhin/issues/176)).

**Fixed**

- One busy repository no longer hides the queued jobs of the others in an organization. kinhin reads up to 50 workflow runs per poll and took them from the most recently pushed repositories first, so a long backlog there kept the other repositories' jobs out of the queue. The repositories now share the 50.
- A Keychain error at startup no longer stays in `kinhin status` and the app after kinhin has read the token on a later try. The message now names the account, and each account has its own.
- A fleet that could not start because no forge answered, for example because GitHub's API rate limit was used up, now tries again by itself: after 30 seconds, then with growing pauses of up to five minutes, until it runs or you stop it. It used to stay down until someone ran `kinhin start`.
- Cleaning a sandbox user after a task no longer runs out of time when the task left very many folders. The clean-up unlocked every folder on its own before it deleted anything, so it hit its five-minute limit each time and the user stayed out of use. It now deletes first and unlocks only what is left.
- A slow or broken Tart is no longer reported as killed by Gatekeeper. When `tart --version` failed for any reason, kinhin searched the macOS log for signs of a kill and found its own search there, so `kinhin doctor`, the setup checklist and the Runtimes page told people to reinstall a healthy Tart. A launch that runs out of time is now its own state (`timedOut` in `kinhin doctor --json`), with no reinstall advice.
- A starting daemon no longer takes over, and then deletes, a container or VM that kinhin did not create but whose name starts with `kinhin-`, such as a Gitea server in a container called `kinhin-gitea`. Without a record of an instance, it now takes over only names of the form kinhin generates (`kinhin-<time>-<hex>`).
- The Stop Fleet action in Shortcuts now says that it cancels running jobs. Its description said that they finish first.
- GitHub: a runner that never registers no longer uses up the API budget. kinhin searched the workflow runs for it about every second for up to 5 minutes, with up to about 260 requests per search on an organization. It now searches about 7 times in those 5 minutes, reads only the 20 newest completed runs of each repository, and stops while the budget is low. The first search also starts later, because it could hide a runner with a job of a few seconds; its VM was then kept for 5 minutes and deleted as never registered.
- The Add webhook sheet shows its event types in two columns, each name on one line. They shared one row, so names such as `credentials` broke in the middle of a word.
- A config reload no longer ends the jobs of an account that the new config removes or moves. When it removed an account that still had instances, or moved it to another forge, server or scope, kinhin deleted them in the middle of their jobs. Such a reload is now refused, from the CLI and after an edit in the app, with a message that names each account and its number of instances. A config is also refused that drops the runtime of a running instance, or whose account with instances cannot connect. See [Live reload](https://kinhin.dev/guide/config#live-reload).
- `kinhin image prepare --docker` no longer fails with "context canceled" on a slow machine. The base image's start, the agent install, the managed toolchains and the commit were each stopped after 2 minutes; each may now take 30 minutes, as in an Apple container build. A bake step stopped at its limit, on any runtime, now says that it timed out and how to allow more ([#321](https://github.com/RabinApps/kinhin/issues/321)).
- Pinning a Tart job with `kinhin queue next` no longer marks it unservable when it asks for only some of the main image's `image_labels`. Its VM never started, though the same job ran unpinned.
- Telemetry reports an Azure DevOps job's result (success, failure) instead of unknown. Azure's pool lists no finished job, so kinhin now reads the result from the agent's last job just before it deletes the agent. A failed read is now a warning in the log.
- A Tart VM that boots with Softnet (every VM under `strict`) no longer waits 5 minutes and fails when macOS refuses its network. Softnet picks a random address range, which another VM or container network may hold; kinhin now starts the VM again with another range, up to 6 times in all, then says why.
- The config editors now work on a `config.yaml` with CRLF line endings, and keep them. An edit could fail as "not valid YAML", report success without changing anything (switching alerts off) or leave mixed endings.
- Bitbucket accepts the runners kinhin creates. It refused every one: a runner may carry one platform label (kinhin sent both `linux` and `linux.shell`), and other labels may hold only lowercase letters, digits and dots. kinhin now sends `kinhin-docker` as `kinhin.docker`, and reads it back when it routes a step: in `runs-on`, write `linux.shell` rather than `linux`, and dots for hyphens.
- A Bitbucket runner that has finished a job is deleted only once its replacement is online, when there is room for one more instance, so `min_runners: 1` no longer leaves a gap after each job in which Bitbucket fails new steps. Set `max_runners` at least one above `min_runners`.
- An unused Bitbucket runner stays online while `min_runners` or `min_idle` needs it. kinhin replaced it every 30 seconds, and Bitbucket fails a step at once when no matching runner is online. Telemetry now has a Bitbucket job's run time and result, read from the runner's log.
- Bitbucket runners start again: kinhin ran the runner's `start.sh` from outside its `bin/` folder, where it exits with "Unable to access jarfile ./runner.jar", so registration failed on every runtime. Rebuild a Bitbucket runner image to get the fix.
- A GitHub job that asks only for a pool's own label (`runs-on: [kinhin-docker]`, `[kinhin-container]` or `[kinhin-container-<name>]`), as the docs describe, now gets a runner. Such a job was not counted as waiting, so nothing started for it.
- `kinhin start` starts a running daemon's fleet, for example after `kinhin stop`, and returns. It used to try to run a
  second fleet, which was refused, and then wait forever saying the fleet was running. When a fleet cannot start, with or
  without a daemon, the command now prints the reason and exits 4.
- kinhin no longer erases its own environment when it hides it from other processes at startup. On a Mac the
  hardening could also wipe the copy kinhin itself reads, dropping `PATH`, `KINHIN_*` settings and any token
  passed in the environment; it now leaves the live environment intact while still scrubbing the stale copy other
  processes could read.
- After a daemon restart, kinhin again checks the SSH host key of the Tart VMs it had verified at boot. The key was only remembered in memory, so connections to VMs that were already running went unverified.
- On phones, tables on the website keep their text columns wide enough to read and scroll sideways, instead of squeezing a sentence into a strip one word wide.
- Cancelling a benchmark while it is still checking the host now ends it as cancelled, not as failed with a message
  that tart is not installed.
- A GitHub Enterprise `instance:` with a port is now called on that port, and a loopback `http://` instance over
  http; both were replaced by https on the default port.
- `kinhin requeue <forge>` and `kinhin skip <forge>` work: both only ever printed their usage line, whatever forge they were given.
- `kinhin task check` gives a shell builtin such as `set` or `echo` a found row with no version, instead of
  printing something like `set: --: invalid option` as the version of a builtin. A real tool keeps its version.
- `kinhin task check` says that tools were not probed when the run failed before the probe could look for them (a VM
  that cannot start, for example), instead of claiming that all of them were found.
- `kinhin task check` no longer reports a shell function name, a `case` pattern or a word from a quoted string as a
  missing tool, so a script that defines `build()` or writes `targets="docker and jq"` is not failed for it.
- Gitea and Forgejo: a runner is no longer scaled down and deleted while its job still runs. Both report a quiet runner as idle between its reports, and Forgejo never says "busy". On Gitea 1.25+ kinhin reads which runners have a job in progress. On Gitea 1.24 and Forgejo, a repository account compares the running tasks with the busy runners, and an organization account waits 15 seconds after a runner was last busy and reads the list twice.
- Every Tart VM whose SSH host key could not be pinned is now logged, not just the first one per process, and neither the warning nor `kinhin doctor` tells you to turn on `tart_softnet` when Softnet is already on. kinhin also waits 90 seconds instead of 30 for a booting VM's guest agent before connecting unverified (or, under `strict`, deleting the VM), so an ordinary slow boot is still verified; an image whose agent never answers boots up to 60 seconds slower ([#258](https://github.com/RabinApps/kinhin/issues/258)).
- `kinhin status` and the menu bar app no longer warn that the forge API budget is running low when polling is slowed only because the fleet is idle ([#257](https://github.com/RabinApps/kinhin/issues/257)).
- `kinhin mcp` answers each request as it arrives. Before, a reply was held back until the client closed stdin or had sent 64 KiB, so MCP clients that wait for each answer stalled.
- `kinhin-toolchain install` of a Homebrew tool by a runner user that cannot write Homebrew (`kinhin-rN` on macOS) now fails at once and names `kinhin toolchains add`, instead of failing on a lock file.
- `elixir` now lists `erlang` as a requirement, since it does not run without it. A `toolchains:` block, repo file or `kinhin-toolchain install` that names `elixir` alone is rejected with the fix: add `erlang`.
- The clipboard works again in a job on a macOS guest with several runners (`runners_per_vm`): `pbcopy` failed and `NSPasteboard` read back nothing. Each runner user now gets a pasteboard server of its own, so runners also no longer share one clipboard.
- kinhin no longer deletes an Azure DevOps runner as idle in the moment Azure gives it a job, which lost the job: it removes the agent first, and keeps the instance when Azure refuses because a job is on its way.
- Live step output now reads Azure DevOps agents in Tart VMs and Linux containers: it looked in `azure-agent`, but the agents run from `azure-agents`.
- `kinhin-toolchain install` no longer fails with "Permission denied" for a non-root job user in a Linux image without a shared cache: it uses the cache only where it can write ([#192](https://github.com/RabinApps/kinhin/issues/192)).
- Linux runner images now include `sudo`, `unzip` and `libatomic1`, so setup actions that unpack with `unzip` or load pnpm's binary work, and `runner_user_sudo: true` takes effect (before, a stock image had no `visudo`, so it only warned). It stays off by default: jobs on a guest with several runners have no sudo unless you set it (sibling runners' credentials then become readable) or use `runners_per_vm: 1`. `kinhin-toolchain install` now treats a `sudo` that needs a password as no sudo. Rebuild existing images with `kinhin image prepare` (add `--image NAME` or `--all` for a named Tart image; `--container`, `--container --pool NAME` or `--docker` for a container image) ([#192](https://github.com/RabinApps/kinhin/issues/192)).
- The idle reclaim no longer treats a teardown in flight as idle: it waits for the delete to finish, without restarting the idle grace period. A delete that has failed and is being retried does not hold the reclaim back ([#205](https://github.com/RabinApps/kinhin/issues/205)).
- A busy GitHub runner's VM now shows its job when the job's `runs-on:` lacks one of the fleet's `labels`, as can happen with a job on a Linux container pool runner. Running jobs are matched by runner name only; queued demand still filters by labels ([#180](https://github.com/RabinApps/kinhin/issues/180)).
- A job step that calls `nohup` on a macOS guest with several runners (`runners_per_vm`) no longer fails with exit 127 and "nohup: can't detach from console: Inappropriate ioctl for device". Each runner user now starts in its own launchd context (`launchctl asuser`).
- Jobs on a macOS guest with several runners (`runners_per_vm`) no longer hang when they use the Keychain, for example to sign code or import a certificate. Each runner user (`kinhin-rN`) now gets an unlocked keychain of its own, because a user that never logs in has none, and a Keychain write with no keychain blocks instead of failing. A runner user that already has a default keychain keeps it.
- Keychain writes and code signing in a job on a macOS guest with several runners (`runners_per_vm`) no longer hang: runner users now really get their default keychain. A user that never logs in has no `~/Library/Preferences`, where `security` saves that choice, and it reported success without saving it.
- Runners in a Tart VM with several runners (`runners_per_vm`) registered but never started: `nohup` fails under `sudo` on macOS ("can't detach from console"), so each runner's `run.sh` exited at once. The per-runner start now ignores SIGHUP instead, and the Gitea daemon start does the same.
- With several accounts, a new runner of a named container pool or Tart image now registers on an account that has jobs queued for it, and an idle runner of one account no longer counts as covering another account's job. Before, a runner could start in one account's pool and register on the other, leaving both jobs queued ([#159](https://github.com/RabinApps/kinhin/issues/159)).
- With `runners_per_vm: 2` or more on GitHub, a runner whose `config.sh` fails is now logged, skipped and not started while the others register and run. Before, it stopped the registration script and failed the whole VM; now the VM fails only if every runner fails. Gitea and Forgejo guests are unchanged ([#204](https://github.com/RabinApps/kinhin/issues/204)).
- Known limitation: when a named pool or image has no queued jobs, an idle top-up can register on another account. If that runner fills the account's cap, a later job on the intended account can stay queued until a runner frees up. The fix above covers jobs that are already queued, not this top-up case.
- `runners_per_vm: 2` or more on Tart macOS images: runner 1 no longer loses its registration a few seconds after it registers. Runners 2..N are made by copying runner 1's agent directory, and now drop the `.runner` and credential files that came with the copy before their `config.sh remove`, which was deleting runner 1's registration from the forge and leaving the whole VM to be torn down as "runners never registered" ([#183](https://github.com/RabinApps/kinhin/issues/183)).
- With `runners_per_vm: 2` or more, a slot that fails to register no longer takes the whole Tart VM down with it: while another slot of that VM is registered, the VM keeps serving it and is deleted when those runners finish, instead of being torn down as "runners never registered" or held for the six hour watch deadline ([#183](https://github.com/RabinApps/kinhin/issues/183)).
- Switching the Docker pool off (`docker.enabled: false`) no longer leaves its records without a runtime: containers
  left from when it was on still resume, recover and tear down through Docker, while new work never routes there. The
  orphan sweep stops warning about a switched-off pool that has no records left, and still warns while records remain.
- Saving a token (or an alert or telemetry token) no longer blocks forever when the login keychain is locked and nobody can answer its unlock prompt — on a headless machine the write now fails after a few seconds as `errSecInteractionNotAllowed` (“keychain not writable”), which callers already report, instead of hanging. This also unhangs CI on headless runners, whose locked keychain stalled the test suite in `SecItemAdd`.
- `install.sh` also looks for Homebrew's `openssl@4` when `openssl` on `PATH` is not OpenSSL 3 or newer, so a Mac that has only that version still gets the release signature checked.

## v0.0.1-beta-9

**Changed**

- Azure Pipelines, Buildkite and Bitbucket Pipelines are experimental until further notice: not tested by the project, with no release date. They stay usable; the app badges them and `kinhin auth add` warns. See [Experimental forges](docs/forges.md#experimental-forges).

**Added**

- `container.docker.build_cache_gb` (also per pool) sets the size of new Docker build cache volumes, which was fixed at 64 GB. See [Build cache size](docs/runtimes.md#build-cache-size).
- `kinhin runtimes size` shows and changes the CPUs and memory of Tart VMs, Apple containers (including a named pool) and Docker containers. Running instances keep the size they started with, and an idle warm VM of the old size is replaced. See [Instance size](docs/runtimes.md#instance-size).
- Opt-in `runtimes.borrow_idle` lets Apple container and Docker runners use the share of the Mac that other runtimes are not using, so more of one image can run side by side. `max_runners` and the per-pool limits still apply. See [Borrow idle share](docs/runtimes.md#borrow-idle-share).
- Opt-in `placement:` adds general `runs-on:` names (`kinhin`, `kinhin-linux`, `kinhin-macos`, and sized ones such as `kinhin-large`) that any container or VM with room may serve. It covers GitHub classic runners, Gitea, Forgejo and GitLab; GitHub scale sets, Azure, Buildkite and Bitbucket are not covered yet. See [General names](docs/scaling.md#general-names-run-a-job-wherever-there-is-room).
- `toolchains:` now works on images as well as projects: the top level (the default `image:`), `images:`, `docker:`, `container:` and `container.pools:`. `kinhin image prepare` bakes the tools in, `image list` and `doctor` show what was baked, and every `tool@version` gives Tart images and container pools runner labels (`go`, `go-1-23-4`) that a job can ask for to pick a version, without having to. The catalog gains release-downloaded tools, starting with `trimtest`; in `config.yaml` a pinned release needs its `sha256` under `toolchains.releases`. See [Toolchains in images](docs/toolchains.md#toolchains-in-images). A top-level `toolchains:` left over from an old config no longer errors: it now bakes into the default image.
- A `container.pools:` entry can set its own `provision_script`, so it bakes into that pool's image only; a pool that leaves it out takes `container.provision_script`. `examples/linux-android/provision-android.sh` uses it to bake a JDK, the Android SDK and the NDK into a `linux/amd64` pool. See [Android SDK on Linux](docs/toolchains.md#android-sdk-on-linux).
- The Fleet tab's **Current jobs** card has a **View job** button on each row that opens that job's pipeline, as the **Pipeline** button on the instance row does.
- A new guide, [Runner image recipes](docs/runner-images.md), collects example runner images you can copy: a macOS
  image that boots iOS simulators and an Android emulator on demand, plus browser, mobile-release and Linux Android
  pools.

**Fixed**

- Editing the container section in the app no longer drops `container.provision_script` from `config.yaml`.
- Editing a container pool in the app no longer drops its `provision_script` or turns a disabled pool back on.
- Editing the Docker section in the app no longer drops `docker.provision_script` from `config.yaml`.
- A `container:` or `docker:` line with a trailing comment no longer gets a second section appended when the app edits it.
- Live step output now works for every runner mode. Classic non-ephemeral runners and VMs with `runners_per_vm` above 1 used to show "GitHub has no output for this step (yet)" until the job ended, because the in-instance stream only ran for one ephemeral runner per VM. The stream now runs for every instance, tells the runners of a VM apart, and starts afresh for each job of a non-ephemeral runner. `kinhin logs` reports when a runtime can't stream. See [the app](docs/app.md).
- `kinhin image update` reports a Linux image whose name is not a public registry image (one you built locally, or a private one) as `not tracked` instead of `could not check: ... unusable payload`. A registry answering HTTP 401 or 403 to the anonymous read means there is nothing to follow, so no baseline is recorded, no warning is raised and an update never rebuilds it. A 404 and an unreachable registry are still reported as a failed check.

## v0.0.1-beta-8

**Added**

- `kinhin jobs` (and the hidden `kinhin queue`) list the jobs running now and the jobs waiting, with the forge each came from, as text or `--json`, and there is a matching MCP tool. The queue is ordered first in, first out, and the Fleet tab lists the waiting jobs in daemon mode too. See [Requeue and skip queued jobs](docs/requeue-skip.md).
- **Run next** pins one queued job so the next instance starts for its runtime, from the Fleet tab's **Queued work** card or the CLI. See [Run next](docs/queue.md).
- A running job's output is read from inside its VM or container instead of re-downloading the forge's log, so `kinhin pipeline --log --follow` and the app's pipeline pane show it as it is written. Gitea and Forgejo runners now write job logs the pane can stream, and a busy VM whose forge names no job still gets a one-job pipeline to open. The forge's own log is the fallback when the live tap has nothing. See [the app](docs/app.md).
- Images can follow their registry. `image_updates:` (and `update:` on an `images:` entry) is `notify` by default: once a day kinhin asks the registry for the digest each image's `base_image` tag serves and raises an `image-update` warning when it differs from the one baked. `approve` queues the rebuild as a healing fix (`update_image`) for `kinhin heal approve`, and `auto` rebuilds once nothing has been queued or running for `quiet_minutes`. `kinhin image update [--check | --apply]` does it by hand and `kinhin image rollback` rebuilds from the previous digest. Every bake now records the digest it was made from (`baked-images.json`) and clones from exactly that digest. The Apple container and Docker images follow their Docker Hub or registry base too (under the global mode), and an update bakes them on the base at the digest it just resolved, which a plain rebuild does not. Images pinned to a digest are never touched. See [Upgrading Xcode or macOS images](docs/upgrading-xcode-macos-images.md#let-kinhin-follow-the-registry).
- `container.provision_script` and `docker.provision_script` (and `--provision-script` for `kinhin image prepare --container` / `--docker`) bake a script of your own into the Linux images after the runner agents install, as the top-level `provision_script` does for the macOS VM. The top-level key is not applied to Linux bakes. See [toolchains](docs/toolchains.md#bake-tools-into-the-base-image).

**Changed**

- On phones the docs navigation opens as a drawer over the page from the left — from the right in right-to-left locales — with a scrim and a close button in its top corner, instead of opening above the article (where it was out of sight once you had scrolled down). While it is open the page behind it neither scrolls nor takes the keyboard: Tab stays within the drawer, Escape, the close button and the scrim close it, and the keyboard goes back to the ☰ bar. That bar and the site header stay visible over the drawer, and the main menu opens above them both.
- The website is rebuilt: a new design on Next.js, served from Cloudflare Workers. Every page is also available as markdown (`<page>.md`, `Accept: text/markdown`, `llms.txt`), release docs stay under `/<tag>/`, and the old `.html` URLs redirect to the clean ones. See [contributing](CONTRIBUTING.md#website-tests).

**Fixed**

- Current jobs no longer stay empty while a scale-set container is busy: the forge read every in-progress job but filtered them by the fleet's labels, and a scale-set job only carries the scale-set name.

**Upgrading**

- There is no breaking change, and no config change is needed.
- `image_updates.mode` is `notify` by default. Once a day kinhin makes one anonymous registry request per image that has a
  tag as its `base_image`, and raises an `image-update` warning (and an alert, if you have webhooks) when a newer one exists.
  Set `image_updates: { mode: off }` to stop it, or pin a `base_image` to a digest to leave that image alone. Images baked
  before this release take the registry's current digest as their baseline on the first check and flag nothing.
- Update from beta 7 in the app, or install over it when no jobs are running. Updating restarts the daemon onto the new
  build and interrupts its running jobs, so update when the fleet is idle.

## v0.0.1-beta-7

**Changed**

- The app's window is one sidebar (Fleet, Runtimes, Accounts, Toolchains, Diagnostics, Settings) instead of Fleet and
  Advanced tabs. Logs, Diagnostics, Benchmarks and Containers are panes of Diagnostics, and **Support kinhin** moved to the
  sidebar footer. The menu bar's **Settings…** now opens Settings, and **Open Logs** opens Diagnostics → Logs. See
  [the app](docs/app.md).
- Diagnostics and Settings follow the new design: Health has a **Re-check** button, and Settings has one **Support kinhin** card.
- Every `min_idle` floor (`image_min_idle`, `images[].min_idle`, `container.min_idle`, each container pool's and
  `docker.min_idle`) now applies on a config reload without restarting the engine. Before, only `images[].min_idle`
  did. Adding or removing a pool, switching a pool or runtime on or off, or changing a pool's `max` still rebuilds the
  engine.

**Added**

- The Runtimes page is rebuilt: fleet capacity, the split, a card per runtime and the routes in one place, with a pinned
  Apply bar. Every runtime has a **Keep idle** floor (`min_idle`) that is checked before Apply and takes effect without
  restarting the fleet. See [the app](docs/app.md).
- Pools have an on/off switch. `enabled: false` on `container:`, a `container.pools` entry or `docker:`, and
  `runtimes.tart.enabled: false`, keep a pool's settings but take it out of routing, scheduling and the Fleet page;
  running instances drain. In Advanced → Routing each pool card has the switch. See
  [Runtimes](docs/runtimes.md#turning-a-pool-off).
- Alerts can go to several webhooks, each with its own event types. `alerts.webhooks:` is a list of named webhooks with
  `events` (disk, credentials, queue, spawn-backoff, orphans, startup), `min_severity` and `notify_on_resolve`; the old
  single `webhook:` still works and is read as one webhook named `default`. `kinhin alerts test --webhook NAME` tests one,
  `kinhin doctor` reports each webhook's token, and **Advanced → App → Alerts** in the app adds, edits, tests and removes
  them. See [Alerts](docs/alerts.md).
- `kinhin doctor` reports where Apple's `container` came from (Homebrew or the signed installer), how it is signed and
  whether its data is on an external volume, and warns when an ad-hoc Homebrew build keeps its data there: launchd, not
  kinhin, starts its daemons, so each needs its own Full Disk Access grant, and `brew upgrade container` drops it. The
  install docs recommend Apple's signed installer for external storage. See
  [Install](docs/install.md#keeping-container-data-on-an-external-volume).
- Storage paths: `tart_home`, `container_app_root`, `registry_cache_path` and `toolchain_cache_path` move Tart's home,
  Apple container's app root, the Docker Hub cache and the toolchain cache to another volume. kinhin exports
  `TART_HOME` (and sets or removes it in the LaunchAgent on each install), passes `--app-root` to every
  `container system start`, and checks before any start that the volume is mounted with ownership enabled, never
  falling back to the internal disk. `kinhin doctor` reports each path. See
  [Storage on another volume](website/guide/config.md#storage-on-another-volume).
- `docker: { build_cache: true }` on `container:` or a pool keeps each Docker runner's images and build cache between
  jobs, in an Apple container volume of its own at `/var/lib/docker` (one runner per volume, so BuildKit's cache is
  never shared by two daemons). Off by default; for pools whose jobs you trust alike. See
  [Docker build cache](docs/runtimes.md#docker-build-cache).
- `container.registry_cache_ttl_hours` sets how long the Docker Hub cache keeps a layer (default 336; `0` never
  expires). `kinhin doctor` shows the TTL. See [Expiry and broken entries](docs/runtimes.md#expiry-and-broken-entries).
- `kinhin config validate` notes when `image:` is left out and the default `tahoe-base` applies (`notes` in `--json`).

**Fixed**

- A Docker Hub cache entry whose blob the proxy TTL expired while another image still linked to it no longer breaks
  pulls with `unexpected EOF`: before handing out the cache, kinhin deletes such broken entries (at most every five
  minutes) so they are fetched again, and `kinhin doctor` reports the cache as unhealthy while it holds any.
- `kinhin doctor` reports the Docker Hub cache's size when its data directory is a symlink (for example to an external
  disk); it showed 0 MB.
- A duplicate `images:` name says which key already has it (`image:`, also when it is left out and defaults to
  `tahoe-base`, or which `images:` entry) and how to fix it.

**Upgrading**

- There is no breaking change, and no config change is needed. Pools stay on, `tart_home`, `container_app_root` and the
  cache paths keep their defaults, and `docker.build_cache` and `alerts.webhooks` stay off until you set them.
- The app's window is reorganised: Logs, Diagnostics, Benchmarks and Containers are now panes of Diagnostics.
- Update from beta 6 in the app, or install over it when no jobs are running. Updating restarts the daemon onto the new
  build and interrupts its running jobs, so update when the fleet is idle.

## v0.0.1-beta-6

**Added**

- Outbound alerts: with `alerts:` enabled, the daemon POSTs a webhook when a fleet problem is raised or clears, so a
  closed menu bar app or a headless host still reaches you. Formats: generic JSON, Slack, Discord, ntfy. See
  [Alerts](docs/alerts.md).

**Fixed**

- Tart hosts no longer run `tart list` back to back: every caller in a process shares one listing for 10 seconds, and
  kinhin's own clone, start, stop and delete refresh it. Each `tart list` probes every VM's disk image, which on macOS
  27.2 leaks kernel APFS objects; with eight Tart VMs the daemon's constant listing exhausted the kernel zone map and
  panicked the Mac after about 41 hours (#94, #95).
- Only one fleet engine runs per host. The daemon, the menu bar app and `kinhin start` now all take the host's engine
  lock, so two engines never scale one fleet and tear down each other's instances as orphans. An engine the lock
  refuses reports a `startup` alert and leaves the other's instances alone. A config rebuild or an engine hand-over also
  stops the old engine's listeners, which used to keep retrying against a freed engine and holding sessions (#101).
- GitHub jobs that are still queued inside an `in_progress` run now count as demand. A run goes `in_progress` as soon as
  one of its jobs starts, so queued sibling jobs were never seen and no runner started for them. The run-inspection cap
  is split between queued and in-progress runs, so a backlog of unrelated queued runs cannot hide the in-progress ones.
  Cancel and skip still act only on fully queued runs (#86, #90).

**Upgrading**

- There is no breaking change, and no config change is needed. Alerts are off until you add `alerts:` to the config.

## v0.0.1-beta-5

**Changed**

- `kinhin image prepare --container` bakes the runner agents, Docker and managed toolchains as layers on the base image
  (a `container build` `FROM` the base) instead of exporting a scratch container's whole filesystem and rebuilding it
  over `scratch`. Disk use now follows what kinhin adds, not the size of the base (a 31 GB base used to need about
  250 GB free), and the image keeps the base's `ENV`, `WORKDIR` and other config. kinhin sets `USER root` and clears
  `ENTRYPOINT` in the baked image. The bake no longer uses the host toolchain cache (#79). `--container-image` is now
  checked like the config's `base_image`. The builder keeps a build cache (about 100 GB after a 31 GB base):
  `kinhin image prepare --container --clean-builder` deletes the builder after a successful bake, and every container
  bake prints a reminder. Run `container builder stop && container builder delete` once to reclaim an old bake's cache.

**Added**

- `min_idle` keeps a number of registered, idle runners for each pool and each Tart image, so the forge's runner list
  always shows a free runner for every label set the fleet serves, macOS and Xcode images included: set it on an
  `images:` entry, on `container:` or on `docker:`, and `image_min_idle:` for the top-level `image:`. A busy runner does
  not count, so a replacement starts as soon as an idle runner picks up a job. Queued jobs get slots first; floors fill
  the room left under `max_runners`, each pool's cap and Apple's limit of two macOS VMs, and the loader rejects floors
  that cannot fit. With a Tart floor set, an idle runner of one image no longer counts as serving another image's queued
  job. `min_runners` is unchanged (#73). See [docs/scaling.md](docs/scaling.md#idle-runners-per-pool-and-image).
- `container.docker: true` runs Docker inside each Apple container runner: the container gets every Linux capability,
  and kinhin starts `dockerd` in it before the runner registers, so jobs can `docker run`, `docker build` and `docker
  compose`. `kinhin image prepare --container` installs Docker when the base image lacks it. `container.flags:` passes
  extra arguments to `container run` (for example `["--shm-size", "2g"]`); the loader rejects the flags kinhin sets
  itself (#75). See [docs/runtimes.md](docs/runtimes.md#docker-inside-container-runners).
- `container.pools:` splits Apple container into named pools, each with its own image, `cpus`, `memory_gb`, labels,
  `min_idle`, `docker`, `flags` and an optional `max:`; the section's own keys are their defaults. A job goes to the
  pool whose labels it carries (the most specific, like named Tart images), and `runs-on: [..., kinhin-container-NAME]`
  targets one pool. Each pool keeps its own idle runners and demand, and the pools share Apple container's CPU and RAM:
  a runner starts only when its pool's size fits what is left. `kinhin image prepare --container --pool NAME` (or
  `--all`) bakes a pool's image, `kinhin workflow route --pool NAME` routes to one, and `kinhin doctor` lists each pool.
  A pool whose image is not built is left out (its jobs wait) instead of holding every pool in spawn backoff. Telemetry
  labels Apple container series with `kinhin.container.pool`, splits the Apple container queue depth by pool, and reports
  an unbuilt pool as `kinhin.spawn.held` with `hold_reason` `image_missing`. Without `pools:` nothing changes (#75). See
  [docs/runtimes.md](docs/runtimes.md#several-container-pools).
- The app shows and edits container pools: **Advanced → Routing** has a card per `container.pools:` entry (labels,
  CPUs and memory, `max:`, `min_idle`, Docker, image and whether it is built) and **Add Container Pool…**, **Edit…** and
  **Remove**, whose sheet leaves a blank field to inherit the `container:` value. The Fleet tab and **Advanced →
  Containers** show each container runner's pool. Every app editor that rewrites `container:` keeps the pools (#75).
- `container.platform: linux/amd64` (on the section or one pool) runs x86_64 Linux runners on Apple container under
  Rosetta: `kinhin image prepare --container` bakes the image as amd64 with the x64 runner agents, each runner starts
  with `container run --platform linux/amd64` and registers with `x64` in place of the fleet's `arm64`. A job that asks
  for `x64` goes to an amd64 pool (and to Apple container even when another runtime is the default), and GitHub
  demand counts such jobs. `kinhin doctor` shows each pool's platform. arm64, the default, is unchanged (#75). With
  `docker: true`, an amd64 runner builds through a `docker-container` buildx builder (`BUILDX_BUILDER=kinhin` and a
  `kinhin` Docker context for its jobs), since dockerd's built-in builder cannot run a build step under Rosetta. See
  [docs/runtimes.md](docs/runtimes.md#x86-64-amd64-container-runners).
- With `container.docker` on, Docker Hub pulls go through a pull-through cache kinhin runs: one Apple container,
  `registry-cache-kinhin` (`registry:3`, 1 vCPU, 1 GB, data in `Application Support/Kinhin/registry-cache/`), started
  by the first Docker runner and adopted or restarted after that. Each Docker runner's dockerd gets the cache's current
  address merged into the image's `/etc/docker/daemon.json` as its registry mirror before it starts, so a job's
  `services:` and Docker actions are pulled from Docker Hub once per Mac instead of once per job, under one anonymous
  pull limit. If the cache cannot be started or reached, the runner registers anyway and pulls from Docker Hub. It is
  on by default because jobs cannot write to it and layers are digest-checked; `docker: { cache: false }` (on
  `container:` or a pool) turns it off. amd64 pools use it too. `kinhin doctor` shows whether it runs, its address and
  size, and `kinhin image prune` keeps `registry:3` while a pool uses it. See
  [docs/runtimes.md](docs/runtimes.md#docker-hub-cache).

**Fixed**

- `docs/scaling.md` said `min_runners` applied per pool and kept idle registered runners. It is one count for the whole
  fleet, its extra instances run on `runtimes.default`, and busy runners count toward it; the page now says so.
- Editing a named image in the menu bar app (labels, base image, warm pool, add or remove) cleared every image's
  `warm_pool`, and the app showed each image's warm pool as 0. Setting the Apple container or Docker base image, or
  the Docker platform, dropped that section's `fleet_labels:`. Both are kept now.
- A Tart job that could not claim a warm VM (another image's job, or one with no warm VM of its own) could start a
  third Tart VM beside two warm ones when `runtimes.budget` gives Tart a partition of 2, which is Apple's limit for
  macOS VMs. Warm VMs are now evicted to keep the Tart partition, not only `max_runners`. See
  [docs/scaling.md](docs/scaling.md#warm-pool).
- `fleet_labels: false` on `container:` or `docker:` was ignored by the running fleet and the Advanced → Routing tab:
  the pool's runners still registered with the fleet labels, although `kinhin workflow route` left them out. All three
  now build the routing table in one place.

**Upgrading**

- No breaking changes. Without `container.pools:`, `container.platform`, `container.docker` and `min_idle`, nothing changes.
- The next `kinhin image prepare --container` bakes as layers on the base image: the baked image now keeps the base's
  `ENV` and `WORKDIR`, runs as `USER root` and has no `ENTRYPOINT`. The builder keeps a build cache; run
  `container builder stop && container builder delete` once to reclaim an old bake's cache, or pass `--clean-builder`.
- With `container.docker: true`, Docker Hub pulls go through kinhin's local pull-through cache by default. Set
  `docker: { cache: false }` on `container:` or a pool to turn it off.

## v0.0.1-beta-4

**Added**

- The macOS 27 Golden Gate base images (`macos-golden-gate-base`, `-vanilla`, `-xcode`) join the curated base-image
  picker, and any `ghcr.io/cirruslabs/macos-*` reference pinned by `@sha256:` digest is accepted too: the pin names
  exact, immutable bits, so it stays servable even after its tag is retired. The base-image refusal now says what
  is acceptable, including `kinhin image digest <reference>` for printing the pin, instead of only failing. A local
  Tart VM name is no longer warned about as a mutable tag: without a registry there is nothing to drift. See
  [docs/runtimes.md](docs/runtimes.md#choosing-the-base-image).
- `kinhin config validate [FILE]` checks a named config file instead of this Mac's default one — useful before
  pointing a fleet at the file, in CI, or for agent review of a proposed config. The command honors `--` before the
  file name (so `kinhin config validate -- -broken.yaml` parses) and rejects extra operands.
- Opt-in OpenTelemetry: a `telemetry:` section exports metrics, traces and logs over OTLP (HTTP/protobuf or gRPC) and can serve the
  metrics on a local Prometheus `/metrics` endpoint. It covers workers by pool, image, labels and state, queue depth and age, fleet size
  and capacity, the warm pool, provisioning, boot and registration timings, jobs picked up and completed, runner, host and daemon resource
  use, forge request counts and rate limits, and classified errors, with no VM, job or run IDs as metric labels. Each instance gets one
  trace, with GitHub run, attempt and job identifiers and queue timestamps when GitHub supplies them. `log_format: json` writes structured
  local logs. The job's result, run duration and step spans come from the forge when it can say (GitHub, GitLab, Buildkite, Gitea, Forgejo and Azure DevOps; step spans on GitHub), and read `unknown` otherwise. Metric names and attributes follow the OpenTelemetry CI/CD conventions, and `job_attributes` opts in to repository and workflow dimensions. Standard `OTEL_*` variables take precedence. Off by default: nothing starts and no port opens until `enabled: true`.
  Passing trace context into workflow steps is not part of this release. See [docs/telemetry.md](docs/telemetry.md).
- `kinhin telemetry status` shows what the daemon's telemetry pipeline sends where and whether exports are failing (the SDK never throws them, so kinhin logs each distinct problem once a minute, counts `kinhin.telemetry.export.failures` and reports it). A ready Grafana Alloy snippet, dashboard and alert rules are in [docs/telemetry.md](docs/telemetry.md).
- Telemetry also reports the daemon's own health: build info, uptime, reconcile pass duration and last-success time (alert on a stuck loop), spawn failures and holds (backoff, disk pressure), and queue depth per pool.
- Telemetry also reports image bakes (duration and result), the toolchain cache (size and prune results) and, on Tart, runner disk size.
- Collector security and resilience: `ca_file` (or `OTEL_EXPORTER_OTLP_CERTIFICATE`) for a private CA, `sampling_ratio` (or `OTEL_TRACES_SAMPLER`) for traces, `headers_keychain` to read a bearer token from the Keychain instead of the config or environment, `persist: true` to queue spans and logs on disk through collector downtime and restarts, and `log_level` to keep debug noise out of OTLP logs.
- Menu bar app: a Telemetry card under Advanced → App shows OpenTelemetry export status (signals, redacted collector endpoints, Prometheus address, last export problem) and switches it on or off in config.yaml; the app also flushes pending telemetry when you quit.
- `kinhin config reload` checks the config and makes the running daemon re-read it (telemetry and routing changes apply in
  place; an invalid file is refused with exit 3 and never reaches the daemon).

**Fixed**

- A VM with several runners (`runners_per_vm > 1`) showed only its first running job in Current jobs, the diagram and the CLI
  status. Every running job is listed now, and a run with more than 100 jobs no longer loses the extras from the queue (#63).
- A finished GitHub job or step kept its timer running: the finish time was never read, so the duration grew until the
  pipeline sheet was closed. The timer now stops at the job's finish (#59).
- `kinhin daemon install` wrote the path it was found by into the daemon's LaunchAgent: a bare `kinhin` resolved
  through PATH became `<cwd>/kinhin`, which launchd could not run at login. The path now comes from the running
  binary itself (`Bundle.main`/`_NSGetExecutablePath`, symlinks resolved), and the install uses `launchctl
  bootstrap` and verifies with `launchctl print` that the agent is actually running — a daemon that exits
  immediately is reported as a failure instead of a silent success, and `launchctl print`'s annotated exit codes
  (`78: EX_CONFIG`) read as the failure they are: a code that cannot be parsed is not called healthy. Re-run
  `kinhin daemon install` on a Mac whose daemon does not start.
- `warm_pool: 1` could keep two VMs of an image: while the first pooled VM was still cloning or booting the scale
  plan could not see it, so the next reconcile pass started another. Pooled VMs in flight now count toward the
  pool's target — and toward the fleet's global and per-runtime caps — so queued jobs wait for the clone to land
  instead of the spawn going past the limit. See [docs/scaling.md](docs/scaling.md#warm-pool).
- `vm.cpu` and `vm.memory_gb` were silently ignored on Tart runners: the clone never issued `tart set`. The vCPU
  count and memory are now set on the clone before its first boot, for runner, warm-pool and named-image clones
  alike, a failed `tart set` fails the spawn instead of booting an unconstrained VM, and a clone interrupted
  before its first boot resumes with its sizing and a start instead of waiting for an IP until the boot timeout.
- An image that could not be deleted aborted the whole `image delete` or `prune` run, including the digest twin hit
  because its tag twin was just deleted. A missing image counts as deleted, the run continues past the failures,
  every failure is reported together at the end, and an image whose deletion failed keeps its inventory record for
  the next try instead of vanishing from the listing; the image store is cleaned up as normal.
- The reachability hint after a failed image bake named the host's virtualization networking for any kind of
  timeout. The hint appears only when the failure excerpt is an SSH connection failure; a guest script timing out
  on an outside service no longer sends you re-checking the host.
- The `kinhin runtimes` budget bar rounded percentages at the wrong step, printing only edge values. It rounds
  after scaling now.

**Changed**

- Apple-container and Docker runners no longer advertise the fleet's `macos` label: their guests run Linux, and a macOS
  job started there would never finish (each Linux runtime keeps `kinhin-container`/`kinhin-docker`, the architecture
  label and — for containers — the `container.labels:` entries). A pool that must speak other fleet labels can drop the
  inheritance with `fleet_labels: false` under `container:` or `docker:` (replace-not-add: the pool then registers with
  the marker and that section's own labels alone — a Docker pool keeps the architecture label of the guest it
  actually runs, so an amd64 Docker VM advertises `x64` rather than the inherited `arm64`, while a container pool
  carries no architecture label at all). Configs whose workflows
  targeted a Linux runtime with `runs-on: […, macos]` must switch to the marker label.
- The default `image:` can carry runner labels via top-level `image_labels:` (same rules as a named `images:` entry's
  `labels:`), and a Linux default base keeps macOS jobs off its runners by stripping `macos` — the behavior named
  Linux images already had, extended to the default image, and the same rule reads the image's own labels: a
  `macos` word in a Linux image's `labels:` is stripped too, so it cannot put the runner back into the macOS
  pool.

**Upgrading**

- Apple-container and Docker runners no longer carry the `macos` label. A workflow that targeted a Linux runtime with
  `runs-on: […, macos]` must switch to `kinhin-container` or `kinhin-docker`. A pool that needs the fleet's other labels
  can opt out of the inheritance with `fleet_labels: false` under `container:` or `docker:`.
- Re-run `kinhin daemon install` if the daemon does not start after the upgrade; it now writes the real binary path
  into the LaunchAgent.

## v0.0.1-beta-3

**Added**

- The healing agent can use [Ollama](https://ollama.com) with your own models: `healing: {ai: ollama, ollama: {model: …}}`.
  An optional `fast_model` (for example `clef-flash` or `nimble`, Ollama's decision models) is asked first, and the LLM
  answers when it is not confident. Traffic goes to `healing.ollama.host`, which is this Mac by default; any other host
  must be `https`, and it then receives the redacted problem and log lines. See [docs/healing.md](docs/healing.md#the-ollama-advisor).
- Videos can move a camera over a recording: a `device` or `terminal` scene's `camera` zooms and pans, `focus` spotlights part of the
  screen and `cursor` adds a pointer with click rings, all from positions in the recording. A new `karaoke` caption style lights each
  word as it is spoken, and `transition` (`dissolve`, `push`, `slide`, `wipe` or `circle`, per project or per scene) replaces the
  fade between scenes without moving the voice. Nothing changes for a video that does not use them. See [docs/video-config.md](docs/video-config.md#camera-on-recordings).
- An adapter can name regions of its clips (`targets`), and the camera, spotlight and cursor can point at a name instead of
  coordinates, so a redesigned screen is fixed once. `speed` can be a list of segments with eased changes (speed ramps) and works in every
  frame. A new `split` scene plays two recordings side by side, or one above the other in a vertical frame, each with its own camera,
  speed and a `delay`. See [docs/video-config.md](docs/video-config.md#speed-ramps).
- Video builds reuse more. The voice of each sentence and each framed recording are kept in `.kinhin/videos/.cache/` and used again
  while nothing that shapes them has changed, so a one-line edit no longer speaks and frames the whole video again. The WebM and the
  temporary per-scene encodes are faster, and every build prints how long each step took. `kinhin video build --scene app,outro`
  builds only those scenes as a quick preview, and `--watch` rebuilds when your video files change. See
  [docs/videos-for-your-project.md](docs/videos-for-your-project.md#faster-rebuilds).
- `kinhin video record --pointer` writes where the pointer was and where it clicked beside the clip, and a `device` scene's
  `autoZoom` turns those clicks into camera moves. The picture still never shows the pointer. `captions.burn` can be a list of
  formats (`["9:16", "1:1"]`); kinhin's own adapter now burns captions in the vertical and square cuts and leaves 16:9 clean,
  while other projects keep burning them in every format.
- The menu bar app is translated into Spanish, Japanese, German, Hebrew, Arabic, Italian and French, and follows the macOS
  language. The translations are first drafts awaiting native-speaker review, so please report wrong or awkward wording. The
  CLI, its output and the docs stay English. Disclosure arrows now mirror in right-to-left languages.

**Fixed**

- A classic (non-ephemeral) runner in an Apple container or Docker container is registered again after a restart when the forge no longer has it. Stopping the container (host reboot, `container system stop`) kills the agent inside, and kinhin used to watch the instance as `ready` with no runner until you deleted it. Registration also stops an agent left from an earlier registration first.
- `kinhin image digest` and the app's Pin button no longer fail with `registry answered HTTP 404` for Cirrus Labs images such as `macos-sequoia-base:latest`. The registry request now names every manifest type, not only image indexes.
- A new VM no longer waits the whole `vm_boot_timeout` (about five minutes) before kinhin tries SSH when macOS Local Network privacy blocks its port 22 probe. After 15 seconds kinhin tries SSH anyway and logs why. The app now declares a Local Network usage description. See [Troubleshooting](website/guide/troubleshooting.md).
- `kinhin doctor` no longer calls Command Line Tools outdated when they only trail macOS by a patch release (CLT 27.0.0 on macOS 27.0.1).
- `kinhin auth list --json` now exists, and `kinhin auth status --account NAME --json` reports only that account instead of every forge.
- Azure DevOps: kinhin warns at start-up when the agent pool has no agents, because Azure then rejects labelled jobs instead of queueing them. The Azure DevOps page documents the offline placeholder agent that fixes it. Azure is now described as experimental rather than planned; it has had live smoke runs, not real application builds.
- A restart no longer registers a VM again while its runner is still on the forge, which could fail a job running on it. A runner the forge still has is watched; a VM with no runner is registered as normal. A VM whose forge cannot be asked is held, shown by an `adoption` alert, until it can be; a VM whose account has no forge attached is held the same way and removed after one hour; a VM whose account was removed from the config is released at once. Forges with no runner list, and partly registered VMs, have their own rules. See [docs/scaling.md](docs/scaling.md#restarts).

**Changed**

- The in-app updater now installs updates itself. It uses [Sparkle](https://sparkle-project.org): kinhin downloads the new release, checks its EdDSA signature, replaces the running app and relaunches. Before, it only opened the DMG for a manual drag into Applications. See [Updates and installs](docs/install.md#how-updates-and-installs-are-verified).
- Update checks run once a day through Sparkle, and the hourly check is gone. Settings → App shows **Install Update…** when a release is waiting.
- After an upgrade, the app restarts a daemon that is still running the previous build, so the daemon runs the new binary. This interrupts any jobs that daemon is running.

**Upgrading**

- Builds before this release still open the DMG, so update once by hand. Updates after that install automatically.

## v0.0.1-beta-2

**Added**

- `kinhin video record <app or title>` records one window of your app as a clip, with the mouse pointer left out, for a video's app scene. `--list-windows` shows what can be recorded and `--window ID` picks one. It needs Screen Recording permission for your terminal once. See [docs/video-adapters.md](docs/video-adapters.md#recording-clips).
- The healing agent: kinhin fixes the fleet problems it safely can on its own (a warm VM deleted out of band, a toolchain
  cache filling the disk, a detached account, a stopped Apple container system) and asks before anything destructive
  (pruning images, reinstalling a runtime). `kinhin heal` shows the journal, and `kinhin heal approve|dismiss ID` acts
  on it. The app's Diagnostics sheet has a Healing card, and a notification fires when a fix succeeds. Configure it under
  `healing:`. On macOS 26 with Apple Intelligence, the on-device Apple Intelligence model can pick from the allowed fixes
  for problems no rule covers. See [docs/healing.md](docs/healing.md).
- `warm_pool` on an `images:` entry keeps booted, unregistered VMs of that image ready, so jobs routed to it (for example
  `xcode`) skip the clone and boot. The top-level `warm_pool` still covers `image:`; the two share `max_runners`.
- "VMs kept ready" controls: each image in the "More images" card has a stepper for its warm pool, and the Capacity view
  has a row for the base image's. Changes are saved after the stepper settles.
- `kinhin mobile init --ci` and `kinhin video init --workflow --ci` write the pipeline for GitLab CI, Gitea and Forgejo
  Actions, Bitbucket Pipelines, Azure Pipelines or Buildkite, as well as GitHub Actions. The system is detected from the
  repository when the flag is left out. Mobile releases outside GitHub run one script, `.kinhin/mobile-release.sh`. See
  [docs/mobile-fastlane.md](docs/mobile-fastlane.md#other-ci-systems) and
  [docs/videos-for-your-project.md](docs/videos-for-your-project.md#building-on-a-runner-or-in-ci).
- `kinhin mobile init` adds a `screenshots` lane: `snapshot` for iOS UI tests and `screengrab` for Android instrumented tests, with optional device frames and optional upload. See [docs/mobile-screenshots.md](docs/mobile-screenshots.md).
- `kinhin mobile init` scaffolds fastlane release setup for iOS, Android, Flutter, React Native and
  native projects with lanes, a pinned Gemfile and a manual `mobile-release` workflow for `kinhin-xcode`. Expo gets EAS
  config. Opt-in: nothing changes for projects that do not run it. See [docs/mobile-fastlane.md](docs/mobile-fastlane.md).
- `kinhin mobile init` also scaffolds Capacitor and Ionic (`ios/` and `android/`, with `cap sync` in the CI jobs), Kotlin
  Multiplatform (`iosApp/` and `androidApp/`, with the shared framework built by the Xcode build phase), and .NET MAUI
  (`dotnet publish` for the IPA and AAB, signed in the lanes). The runner toolchain probes detect MAUI and KMP.
- The video suite can show store screenshots as a cross-fading slideshow (`device` scene with `props.screens`, opt-in). A new
  `examples/mobile-30s` cut shows them, and `video.yml` captures the iOS screenshots on the macOS pool for a look that sets
  `screens`. Videos without `screens` are unchanged.
- The homepage and README say "Commit it. Screenshot it. Ship it." and cover store screenshots.
- The fastlane lanes accept `IPA_PATH` (a prebuilt IPA, refused when older than `IPA_MAX_AGE_HOURS`), `IOS_PROJECT` and
  `IOS_WORKSPACE`, and `ANDROID_GRADLE_DIR` and `ANDROID_GRADLE_MODULE`. Projects that do not set them are unchanged.
- `kinhin video init | list | build`: make a narrated video of your own product from `.kinhin/videos/*.yml`, with no copy of the
  video suite. It runs a published container image (Apple `container` or Docker) against your repository; `--on-fleet` builds on a
  runner through a generated GitHub workflow. Music, captions, themes and formats are config. See
  [docs/videos-for-your-project.md](docs/videos-for-your-project.md).
- Each video builds into its own folder, `.kinhin/videos/out/<name>/` (the video, WebM, poster, GIF and captions); the build's scratch files are not left in your repository.
- **Make a Video…** on the app's Fleet tab: choose a repository, create and build a video with live output, and search and add music, with
  the same code as `kinhin video`.
- `kinhin video music` can use your own Openverse application (`KINHIN_OPENVERSE_CLIENT_ID` and `KINHIN_OPENVERSE_CLIENT_SECRET`) for a higher search limit.
- `kinhin video theme list | new`, and your own theme files in `.kinhin/videos/themes/` (they can extend a built-in theme and change only
  what they want).
- `kinhin video music search | preview | add | list`: find CC0 and public-domain music (Openverse, plus the tracks built into the image),
  download it into `.kinhin/videos/music/` with its source and license, and set `music:` in a video's config without touching
  the rest of the file. `--license cc-by` also offers CC BY tracks and writes their credit line.

**Changed**

- The video image's base (`video/Dockerfile`, renamed from `Containerfile` so Dependabot can read it) is pinned by digest, and Dependabot
  now keeps it and `video/package.json` current.
- A repo's per-project config now lives at `.kinhin/config.yml`. The older `.kinhin.yml` is still read when the new file is
  absent, and `kinhin toolchains detect --write` writes the new path.
- Install docs for Linux jobs: apple/container (recommended, `kinhin setup repair container`) and Docker
  (`kinhin setup repair docker`), in [docs/install.md](docs/install.md#installing-a-linux-runtime).
- Core toolchains (`node`, `go`, `python`, `ruby`, `swift`) install a pinned default version when listed without one,
  instead of a floating `@latest`, so a re-bake reproduces the same versions. Pin a different version in `specs`
  as before. Linux bakes of `swift` also install the Swift runtime libraries it links.

**Fixed**

- An unreadable `fleet.json`, `project-images.json` or scale-set session file is no longer silently replaced. It is moved
  aside to `<name>.corrupt-<timestamp>` before kinhin starts empty, and the app and `kinhin status` show an alert naming
  the kept copy (fleet and project images).
- "Reset everything" no longer reports success when it left something behind. A Tart that cannot be listed, an unreadable
  Keychain or a support directory that cannot be listed is shown before you confirm and again afterwards; `kinhin reset`
  then exits 1 (needs attention), and the app's status line lists what is left.
- Disk checks before a Tart clone use the size of the image being cloned, so a large `images:` image no longer passes as
  if it were the base VM.
- A warm VM is recycled at once when its pool is turned off or its `images:` entry is removed, instead of holding a
  `max_runners` slot for up to an hour.
- A named image that has not been prepared no longer triggers a `tart list` and a warning on every poll. The listing is
  reused for a minute, and the skip is logged once.
- Video text no longer runs off the frame: titles, statements, outro lines, step rows and burned captions wrap on whole words
  and shrink to fit. A slide over its character limit (`TEXT_LIMITS` in `video/shared/resolve.mjs`) fails the build with the
  prop and the limit named.
- Commands that run a child process could return its stderr without the last lines, under load. The result is now read
  only after the pipes reach end-of-file.
- Advanced → Capacity: the This Mac base-image rows no longer run past the card's right edge (the **Pin…** button was clipped), the labels no longer collapse, and the empty gap above **More images** is gone. A custom base image now sits on its own line under the popup.
- The apple/container install hints now include `--enable-kernel-install`. Without it, `container run` fails with
  "default kernel not configured".

## v0.0.1-beta-1

First public beta. kinhin watches your CI queue and, for each queued job, starts a fresh VM or container on your Apple
Silicon Mac, registers a one-job runner, lets it run, then deletes it. Free, Apache-2.0, no telemetry.

**Supported forges:** GitHub Actions, Gitea Actions, Forgejo Actions and GitLab CE. Buildkite, Azure Pipelines and
Bitbucket Pipelines are planned for a later release; the app marks them untested.

**Runtimes:** Tart macOS and Linux VMs, apple/container, Docker, and an opt-in host mode with no isolation (behind an
explicit consent flag).

**What is in it**

- **Autoscaling.** Ephemeral runners between `min_runners` and `max_runners`, capped by what this Mac can hold after
  reserving headroom (`kinhin doctor` shows the number). `runners_per_vm` packs several jobs into one VM; `warm_pool: N`
  keeps booted, unregistered Tart VMs ready to claim.
- **Routing.** Pools per runtime with their own labels; route by repository, workflow or `runs-on:` label.
  `kinhin workflow route` edits a workflow's `runs-on:` for a runtime.
- **Toolchains.** Bake tools into the image, pin them per repository (`.kinhin.yml`), or install them per job, with an
  opt-in shared cache.
- **App, CLI and daemon.** A menu bar app with a setup wizard, a full CLI, and a LaunchAgent daemon on one engine and one
  config. Tokens live in the Keychain. Every read command has `--json`; `kinhin mcp` is an MCP server; seven agent
  skills ship in `skills/`.
- **Operating.** `status`, `pipeline`, `logs` (redacted), `pause`/`resume`, `requeue`/`skip`, `cleanup`, `doctor`
  (`--check-tokens`, `--bundle`), `reset`, and `kinhin bench` for boot and workload timings on this Mac.
- **Workflows locally.** `kinhin workflow test` runs a GitHub Actions workflow's scripts on this Mac and reports
  `partial` when it had to skip something.
- **Strict config.** Unknown keys are an error with a suggestion; `kinhin config validate` and `kinhin config migrate`.
- **Open-source projects.** A guide (`docs/open-source.md`) to keeping fork pull requests off kinhin and hardening
  the fleet for public repositories. Jobs whose forge does not say whether they come from a fork (GitHub scale-set
  jobs, Gitea and Forgejo) get the fork treatment: no shared cache, and `.kinhin.yml` from the default branch.
- **Move a setup to another Mac.** `kinhin config export` and `kinhin config import` copy the config (never tokens or
  images), validate before writing, keep the old config as `config.yaml.bak`, and list the tokens to store on the new
  Mac.

**Tested for real:** GitHub Actions on Tart macOS VMs and apple/container, by hand. Gitea 1.24 and 1.26, Forgejo 11 and
GitLab CE 18.4 on every runtime, by the end-to-end suite (`scripts/e2e.sh`), including crash recovery, the concurrency
cap, pause and resume, forge outages, the warm pool, routing and toolchain installs.

**Not yet exercised:** the in-app updater against a published release (this is the first one).

**Fixed before release**

- GitHub scale-set mode acquires each available job (`acquirejobs`), as GitHub's listener contract requires, and logs
  every job event (`[scaleset] message <id>: …`).
- A scale-set session GitHub drops (after a network outage) is replaced instead of refreshed forever.

**Known limitations**

- Gitea 1.24 and older report no queued job until a runner exists: set `min_runners: 1`.
- Workflow routes (`owner/repo@Workflow`) do not match on Gitea or Forgejo, whose APIs do not name a job's workflow.
- On Forgejo, which has no runner list, a job's instance can outlive the job while another job runs in the same
  repository.
- kinhin adopts every `kinhin-*` VM or container on the Mac as its own.
- Apple allows two macOS guest VMs at once on a Mac.
- GitHub scale sets: with `runners_per_vm > 1` a second job waits for the first instead of using an idle runner in the
  same VM. Use `runners_per_vm: 1` and a Tart pool that holds two VMs (`docs/forges/github.md`).
- Restarting the daemon while a job runs can delete that job's VM after recovery. Restart when the fleet is idle.

More in [docs/security.md](docs/security.md#known-limits). The path to **v0.1.0** is in
[docs/beta-roadmap.md](docs/beta-roadmap.md).
