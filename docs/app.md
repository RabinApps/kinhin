# The kinhin app

The main window, launch modes, Siri & Shortcuts, and how the app coexists with the headless daemon.

[← Back to README](../README.md)

Install kinhin (see [Install](install.md)), then launch **kinhin** from Applications. Setup opens on a welcome with
two ways to run jobs, each card listing what it means for machines, failover, forge tokens and cost:

- **Single host** runs jobs on this Mac with a token for each forge, as kinhin always has. It goes straight into the
  three-step wizard below.
- **Multi-host** signs this Mac in to a [Kinhin Relay](relay.md), so several Macs and other providers share the work.
  **Try Kinhin Relay free for 7 days** signs in to the hosted relay at `relay.kinhin.dev`; **Self-host with one-click
  deploy** opens the alchemy.new deploy, asks for your relay's address, checks it, then signs in; **Already run a
  relay?** takes the address of one you already run (`http://localhost:3000` works too). Each way the app shows a code
  to approve in your browser. Step 1 then shows the Relay account in place of forge tokens.

Relay is opt-in: single host stays fully usable, and you can add a relay later from Accounts. **Setup…** in the menu bar
opens the choice again. The three-step setup wizard covers what the CLI quick start does:

1. **Connect your code**: pick forges, paste a token, choose the repo, project or group to serve.
2. **Get this Mac ready**: choose the runtimes and install tart or the Linux runtime. The macOS image is large, so the
   card says up front that preparing it downloads and stores about 60 GB and takes roughly 20 to 60 minutes, once. Base
   images are built from the same card or with `kinhin image prepare`.
3. **Review & Start**: a plain-language summary and **Start fleet**, which saves everything and starts the fleet. A
   closed **Tune it (optional)** section holds the capacity split between runtimes and a read-only note on toolchains
   (each repo declares its own); the defaults are fine.

**Continue** and **Start fleet** stay disabled until nothing blocks the step, and the wizard says what is missing beside
the button (for example "Connect GitHub and choose a repository"). **Skip for now** moves past a step anyway. You can
press **Start fleet** while the macOS image is still being prepared: the preparation continues in the background and
macOS jobs begin when it finishes. Everything can be changed later in Accounts and Runtimes. The fleet lives in kinhin's single
main window (and the ○ in your menu bar shows the number of live runner VMs).

### Supported forges and runtimes

The beta supports GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps, Buildkite and Bitbucket. Gitea, Forgejo and GitLab CE are tested on every runtime;
GitHub on Tart macOS VMs and apple/container; Azure DevOps on apple/container, Tart macOS and Linux VMs and Docker; Buildkite on apple/container and Tart macOS and Linux VMs; Bitbucket on Docker and apple/container under `isolation: shared`, and on Tart macOS and Linux VMs and apple/container under `strict`
([what was tested](forges.md#what-has-been-tested)).
The list comes from one table in the code (`MaturityTable`).

<!-- docs-sync:begin maturity -->
Live-tested forges (`MaturityTable`): `github`, `gitea`, `forgejo`, `gitlab`, `azuredevops`, `buildkite`, `bitbucket`. Live-tested runtimes: `tart`, `appleContainer`, `docker`, `host` (`tart` means macOS VMs).
Experimental forges (not tested by the project): `kinhinRelay`, shown with an **experimental** badge.
Tart serving Linux VMs is live-tested too. Every other forge and runtime is shown with an **untested** badge.
<!-- docs-sync:end maturity -->

## One window, one sidebar

Everything kinhin does happens in a single main window. A sidebar switches between six sections (Cmd-Opt-S folds it to an
icon rail); its footer shows **Update available** when a newer release was found, and **Support kinhin**. First run is
the exception: until the three-step setup wizard finishes, the window shows only the wizard, with no sidebar.

| Section         | Contents |
| --------------- | -------- |
| **Fleet**       | The **Runtimes** diagram: a lane per execution runtime — 🍎 Tart VMs, 🐧 Apple containers, 🐳 Docker, 🖥 Host — holding one icon-led row per live instance (phase icon, VM-row detail, **Pipeline…**/**Delete**), or the word *idle*; then live status, Start/Stop/Pause (Stop and Pause ask first, also from the menu; Resume does not), the **Queue ETA** card with its info button (off, store empty, building samples, or ready when `eta.enabled: true`), Current jobs (with remaining-time estimates), Queued work (the waiting jobs, oldest first, with their forge and estimated finish), and buttons for Logs, Diagnostics, Test Workflow and Make a Video. If the background daemon stops answering, the status line says "Fleet not responding" (with the reason). |
| **Runtimes**    | Fleet capacity (VM counts and sizes, what stays free for your Mac), the split between runtimes, a card per runtime (tool, base image, switch, **Keep idle** floors, named Apple container pools), then routes, the default pool and labels. Capacity and Keep idle stage until the pinned Apply bar; the rest saves as you go. |
| **Accounts**    | Connect your forges (GitHub, GitLab, Gitea, Forgejo, Azure DevOps, Buildkite and Bitbucket — select every one to serve) and pick each account's repo, org, project or group (its `scope` in `accounts:`). |
| **Toolchains**  | Read-only and repo first: a summary of the repos your `projects:` select, each repo's dependencies, recommended and declared toolchains, and its image, then **Base images**, the catalog and a guide. |
| **Diagnostics** | A segmented control: **Health** (the doctor report and the healing card), **Logs**, **Benchmarks**, **Containers** (containers and volumes, with each runner's container pool) and **Tools** (Test Workflow and Make a Video). |
| **Settings**    | Launch options, updates, [command line tool](install.md#the-apps-command-line-tool-and-daemon), **Telemetry**, **Alerts**, config file, daemon mode, reset. |

The menu bar's **Settings…** opens Settings, **Setup…** opens the wizard (Accounts once setup is done) and **Open Logs**
opens Diagnostics → Logs.

### This Mac: macOS and Linux jobs

The **This Mac** card (wizard step 2, and Runtimes) has two parts. **macOS jobs** runs workflows in tart
virtual machines. **Linux jobs** lists, in order, **Tart (Linux VM)**, **Apple container** and **Docker**
(see [Runtimes](runtimes.md#choosing-a-linux-runtime) for the side-by-side comparison and when to use each):

- **Tart (Linux VM)** serves Linux jobs from full tart VMs (VM-grade isolation, no extra runtime to install). Its
  checkbox stays off until tart is installed (use the
  **Install…** button beside it). Turning it on sets the tart base image to a Linux image (Ubuntu by default; Debian
  and Fedora are in the picker) and the macOS base-image picker is replaced by a note. Turning it off returns tart to
  the macOS default. A tart fleet can serve macOS and Linux VMs at the same time when you use named images with
  distinct labels — each VM clones from its own image and advertises only that image's labels. A Linux-named image's
  runners strip the fleet's `macos` label automatically, so they do not attract macOS jobs; you do not need to remove
  `macos` from your fleet `labels:` — the same applies to a Linux default image, and top-level `image_labels:`
  labels the default image itself. See [Tart Linux VMs](runtimes.md#tart-linux-vms).
- **Apple container** and **Docker** each have their own base-image picker (Docker also picks an architecture).

Additional accounts (another org, a second server) are not part of first-run setup; add them under
**Accounts → More accounts…**, which opens by itself when extra accounts already exist.

## Kinhin Relay

With a Relay account (see [Kinhin Relay](relay.md)) the app shows it in four places:

- **Accounts** has a **Kinhin Relay** card. Signed out it offers **Try Kinhin Relay free for 7 days** or your own relay. Signed in it
  shows the server and machine name, the days left in a hosted trial when the relay reports one, the workspaces this
  Mac takes jobs from (tick or untick each) and **Sharing**: only your jobs, or anyone in those workspaces. **Remove**
  deletes the account and its token.
- **Fleet** adds a **Kinhin Relay** card while the fleet runs: connected or paused (and by whom), how many jobs wait for
  a free slot here with a **Raise capacity…** shortcut to Runtimes, and how many went to another provider in the last
  hour. A **Relay jobs** card lists this week's jobs on this Mac with their results.
- **Settings** adds **Notify me when a relay job fails** (on by default) and the machine settings the relay keeps for
  this Mac: cache sizes, how long unused caches are kept, the Docker cache and whether jobs may reach the local network.
- **Settings** also shows how much the Relay jobs' caches take on this Mac, with **Clear Caches…** (see
  [Caches](relay.md#caches)).
- **Quit When It's Done.** Quitting while a Relay job runs on the app's own fleet asks first: **Quit Now** (the job
  fails and the relay runs it on another machine), **Quit When It's Done** (no new Relay jobs start, jobs still
  waiting go back to the relay, and the app quits once the running one ends) or **Cancel**. While it waits, the menu
  bar says so and offers **Don't Quit When It's Done** and **Quit Now**. A fleet run by the daemon keeps running
  after the app quits, so it doesn't ask.
- **Crash reports.** If kinhin quit unexpectedly last time and a Relay account exists, the next launch offers to send
  a crash report to the relay: the error kinhin recorded and the last lines of its log, with tokens removed. Nothing
  is sent unless you choose **Send Report**.
- A sign-in the relay refuses because kinhin is too old says so and points to **Check for Updates…**.

## Live pipeline view

Click a busy VM in Fleet (or its **Pipeline…** button) to see the pipeline it is running. A sheet lists the
pipeline's jobs with their state and elapsed time, the job on this VM marked *this VM*. Click a job to see just its
steps; **‹ All jobs** goes back. The view refreshes every two seconds while it is open, shows the last state when the
job finishes, and **Open in browser** jumps to the run on the forge.

Elapsed times tick every second between refreshes, and each job and step shows when it started or finished ("started 2m
ago", "finished 5s ago"). Click a step (or **Whole job output**) to read its output live: the pane follows the tail as
new lines arrive and shows a **live** mark while the step runs. **‹ Steps** goes back.

What a forge exposes decides how deep it goes (the sheet says so when a forge reports jobs only):

| Forge          | Jobs                      | Steps within a job                         | Output                              |
| -------------- | ------------------------- | ------------------------------------------ | ----------------------------------- |
| GitHub         | every job of the run      | yes                                        | per step (sliced from the job log)  |
| GitLab         | the pipeline's jobs       | no (GitLab's API has no steps below a job) | per job (the trace)                 |
| Gitea, Forgejo | the running task          | no                                         | not available (no stable public API) |

Output is cleaned of terminal colors and keeps the most recent 200,000 characters. A forge may not serve a log until the
step has produced some, so a new step can read "no output yet" for a moment.

**Live output from the instance.** Some forges publish a job's log only after the job ends, or have no log API at all.
For those, kinhin reads the output from inside the VM or container while the job runs, over the same channel it
registered the runner with (SSH for Tart VMs, `exec` for Apple containers and Docker). The forge's own log wins as soon
as it has text.

| Forge                | Live output while the job runs                                                              |
| -------------------- | ------------------------------------------------------------------------------------------- |
| GitHub, scale sets   | from the runner's per-step page files (`_diag/pages`); the forge's log appears at job end    |
| Azure DevOps         | the forge's log, falling back to the agent's page files (`azure-agent/*/_diag/pages`)        |
| Gitea, Forgejo       | the task log the runner keeps in `run-N/joblogs` (the whole job); the API has no log      |
| GitLab, Buildkite, Bitbucket | the forge's own log, which is live; nothing is read from the instance                 |

A running step shows the step running now; **Whole job output**, or a step that has finished, shows everything streamed
so far. GitHub's runner writes its page files in chunks of a few kilobytes and removes each after upload, so a quiet step
shows its output late and a step's last chunk can be missing until the forge log arrives. Secrets are masked before the
text is kept (in memory, never on disk). This works for every runner mode: ephemeral, scale-set and classic
non-ephemeral runners, and several runners per VM (`runners_per_vm`), where each job shows its own runner's output. A
non-ephemeral runner's output starts afresh with each job. The host runtime has no live output and uses the forge's log
only. When there is none, `kinhin logs` says why ("streaming live step output", or the reason it ended).

The CLI shows the same thing:

```bash
kinhin pipeline                          # every busy VM: its jobs, and the steps of this VM's job
kinhin pipeline kinhin-1700000000-ab12   # one VM
kinhin pipeline kinhin-1700000000-ab12 --job build   # just that job's steps (id, name, or a unique part of it)
kinhin pipeline --watch                  # refresh every 2s (elapsed times and "ago" stay live)
kinhin pipeline --step 2                 # print step 2's output (number, name, or a unique part of it)
kinhin pipeline kinhin-1700000000-ab12 --job build --step Test --follow   # stream it until the step finishes
kinhin pipeline --log --follow           # the whole job's output (with one busy VM, no VM name is needed)
kinhin pipeline --json                   # machine-readable: [{"vm": …, "pipeline": …}]
```

It reads from the running daemon, so it needs `kinhin daemon install` (or `kinhin daemon`) and fails without one.

The data comes from the forge APIs your token already uses, so no extra permission is needed beyond reading jobs. Lookups are cached for two seconds per VM to spare the API budget.

## Make a Video

The Fleet screen's **Make a Video…** (and Diagnostics → Tools) button opens a sheet for making a narrated video of a repository, with the same code as
`kinhin video` ([Add videos to your project](videos-for-your-project.md)). Choose a repository (it needs, or gets, a
`.kinhin/videos/` folder), pick a video or create one from a starter, and press **Build**. The build runs in a container (Apple
`container` if it is running, else Docker) and its output scrolls in the sheet; **Fast preview** skips the slow parts, and
**Show in Finder** opens the result. The same sheet has a **Music** search: type a few words, and **Add to video** downloads a free
(CC0 or public-domain) track into the repository and sets it on the selected video. The first build downloads the video image
(about a gigabyte).

## Live CPU and RAM usage

kinhin shows how busy the Mac and each running instance are, so you can tell whether the configured sizes fit
(see [Hardware](hardware.md#watching-real-usage)). It is a current reading, not a history.

- **Menu bar.** The status lines gain a host line, `🖥 Host CPU 34% · RAM 21.0/64 GB`, and each VM row ends with
  ` · CPU 120% · RAM 3.2/8 GB`.
- **Fleet.** The same host line and per-VM suffix appear in the VM list.
- **Diagnostics → Containers.** Rows for running containers show their usage.
- **CLI.** `kinhin status` and `kinhin watch` print a `host:` line and per-VM usage. `kinhin status --json` carries it
  as `fleet.host` and `fleet.records[].usage`.

Host CPU is a percentage of the whole machine; per-VM and per-container CPU is a percentage of **one core**, so it can
exceed 100%. Only active instances are measured. A number that cannot be read is left out (and a warning is logged)
rather than failing the status. CPU needs two samples, so it appears on the second refresh. Usage is never written to
disk. An older daemon simply reports none, and the app shows no usage. How each runtime is measured is in
[Runtimes](runtimes.md#how-usage-is-measured).

Not included: history or graphs, alerts, metrics from inside the guest other than a Tart VM's memory, and per-job
attribution.

## Healing

The **Diagnostics** section's Health pane ends with a **Healing** card for the [healing agent](healing.md): the policy
(safe fixes on their own, or every fix waits), the advisor, fixes waiting for your approval (**Approve**, **Dismiss**),
problems only you can fix (**Dismiss**), what is being fixed now and the last 10 closed entries. The dot is amber while
something waits on you. A fix waiting for approval also raises the "kinhin needs attention" notification, and each fix
that succeeds posts "kinhin fixed a problem". The card works with the in-process engine and with the daemon, and shows
the same journal as `kinhin heal`.

## Quitting

With the in-process engine, quitting kinhin waits (up to 30 seconds) for the engine to stop and tear its VMs down
before the app exits, then flushes pending telemetry (at most 5 more seconds, and only when telemetry is on). When a background
daemon runs the fleet, quitting the app leaves it running, and the daemon keeps exporting.

## Telemetry

**Settings → Telemetry** is the app's view of [OpenTelemetry export](telemetry.md). It shows whether telemetry is on, the
signals, where each one goes, the Prometheus address and the last export problem, never a header value or credential. The data
comes from whoever runs the exporters: this app when it runs the engine itself, the daemon when one runs the fleet (the app then
starts no exporters). The **Send telemetry** switch and the **Prometheus address** field edit the `telemetry:` section of
`config.yaml` and apply at once, without restarting the fleet; the collector address and signals stay in the file.

## Alerts

**Settings → Alerts** manages the [alert webhooks](alerts.md): the **Send alerts** switch and one row per webhook, with
**Add webhook**, **Edit**, **Test** and **Remove**. Each webhook picks the event types it receives (disk, credentials,
queue, spawn-backoff, orphans, startup) and a minimum severity; a token typed in the sheet goes to the Keychain, never to
`config.yaml`, and a URL is shown as `scheme://host` only. Changes edit the `alerts:` section of `config.yaml` and apply
at once, without restarting the fleet.

## Launch mode and login item

Under **Settings**, _Show at launch_ controls how kinhin presents itself (stored in UserDefaults, effective
immediately):

| Show at launch                       | Behavior                                                                               |
| ------------------------------------ | -------------------------------------------------------------------------------------- |
| **Window + menu bar** (default)      | The tabbed window opens at launch and the ○ stays in the menu bar.                     |
| **Window only**                      | A plain app — no menu bar item; closing the window quits kinhin.                       |
| **Menu bar only**                    | The classic tray app; reopen the window any time from the menu's **Open kinhin** item. |

The same section offers **Launch kinhin at login** (a standard macOS login item via `SMAppService`,
under System Settings → General → Login Items). While the main window is open kinhin runs as a
regular app with a Dock icon; in menu-bar-only mode it stays an accessory app exactly as before.

> **Notarized releases.** Official releases are Developer ID signed and notarized — no
> right-click → **Open** needed. Locally built copies are ad-hoc signed: clear Gatekeeper with
> `xattr -cr /Applications/kinhin.app`.

## Reset kinhin

**Settings → Reset** wipes kinhin's local state — irreversibly. Nothing goes to the Trash and
nothing is backed up; the only way back is setting up again (config, `kinhin auth set`, and
re-baking any image you still want).

The first dialog picks the scope:

| Scope                    | Removes                                                                                                                                          | Keeps                                                                       |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------- |
| **Config & credentials** | `config.yaml` (+ backup), every Keychain token (all accounts, including pre-rename items), logs, local state, the app's preferences and login item | The daemon install, VMs, baked images, the toolchain cache                   |
| **Daemon**               | The LaunchAgent (the running fleet is stopped first)                                                                                              | Everything else — `kinhin daemon install` reinstalls it                      |
| **Sandbox users**        | The kinhin sandbox users, their home directories and their sudoers rule (asks for your administrator password)                                    | Everything else — `kinhin sandbox setup` recreates them                      |
| **Everything**           | All of the above **plus** all runner and scratch VMs, every baked image, the toolchain cache, and the whole `Application Support/Kinhin` folder  | Nothing — a factory reset                                                    |

Then it confirms twice: once with the exact plan (the same list the CLI prints — files, VM names,
image names, cache size, token count), and once by typing `reset`. The button stays disabled until
the word matches. On a config-scoped reset the setup wizard greets the next launch; forge-side
runner registrations are not removed (they show as offline runners in the forge's runner list until
you delete them there).

The CLI does the same thing: `kinhin reset` (interactive, scope menu, two confirmations) or
`kinhin reset --scope config|daemon|sandbox|all --yes` for scripts.

## Siri, Shortcuts & Spotlight

The menu bar app exposes App Intents (in the release `.app`; `scripts/build-app.sh` generates the metadata), so
you can ask about the fleet without opening a window:

| Say / run                                 | What it does                                                     |
| ----------------------------------------- | -------------------------------------------------------          |
| "How's my kinhin fleet" / "kinhin status" | Running or paused, active VMs, queued jobs, last error           |
| "Start kinhin"                            | Starts a stopped fleet so queued jobs can begin                  |
| "Stop kinhin"                             | Stops the fleet; active VMs are deleted right away               |
| "Pause kinhin"                            | Stops new runner VMs from starting; running jobs finish          |
| "Resume kinhin"                           | Lets a paused fleet start VMs again                              |
| "Delete kinhin VM"                        | Removes one runner VM — pauses the fleet first unless turned off |
| "Diagnose kinhin VM"                      | Phase, assigned job, and last error for one runner VM            |
| "Enable kinhin auto-resume"               | A paused fleet releases itself once the queue is empty           |
| "Disable kinhin auto-resume"              | A pause holds until the fleet is resumed by hand                 |
| "Run kinhin diagnostics"                  | One-line result of the `kinhin doctor` checks                    |

They also appear as actions in Shortcuts, so you can automate them (for example, pause the fleet when a call
starts). Start, stop, pause and resume are idempotent and work with both the in-process engine and the background daemon —
unlike the CLI's `kinhin stop`/`kinhin pause`/`kinhin resume`, which reach the daemon install only. So when the app runs
the fleet in-process, stop or pause the fleet from the app or a Shortcuts action: the CLI answers `no daemon running`.

## Playbook: clear a stalled VM from Shortcuts

A VM stuck in `cloning`, `booting` or `registering` (or `failed`) holds its slot. Clear it without opening the window:

1. **Diagnose VM.** Pick the VM from the list. The answer names its phase, assigned job and last error.
2. **Delete VM.** *Pause Fleet First* is on by default, so autoscaling doesn't instantly recreate the VM you deleted.
3. **Enable Auto-Resume.** With [auto-resume](scaling.md#pausing-and-auto-resume) on, the fleet unpauses itself once the queue is empty and scales back up.

Chain the three into one shortcut (say, "clear stalled runner"). Leave *Confirm Before Running* on for the delete step if
it should ask first.

## Headless + menu bar together

The menu bar app runs the engine in-process when no daemon is active, and attaches read/write to
the daemon's unix socket when `kinhin daemon install` has been used. Either way there is exactly
one fleet, but the CLI's [control commands](agents.md#safety-rules-for-agents) (`kinhin stop`, `kinhin pause`,
`kinhin resume`) drive only the daemon — an in-process engine is stopped from the menu bar itself.

## Troubleshooting: app keeps restarting

If the debug app (`kinhin-app`) keeps launching and exiting in a loop, a launchd job is
probably restarting it. This happens when `scripts/dev-run.sh` is run under launchd
(for example via `launchctl submit`, an Xcode scheme, or a misconfigured plugin) instead
of from a terminal. launchd sees the app exit and restarts the script immediately,
creating an infinite loop.

**To fix:**

1. Kill the stuck job: `launchctl remove kinhin-dev-app`
2. Kill any running instances: `pkill -f "kinhin-app" && pkill -f "dev-run.sh"`

**To prevent it:** always run the debug app from a terminal:

```bash
swift package --disable-sandbox dev
# or directly:
bash scripts/dev-run.sh
```

The `dev-run.sh` script now refuses to run when it detects it is not in a terminal
(no TTY on stdin/stdout), so it will exit with an error instead of entering a restart
loop if launched by launchd.

If you need the app to keep running headless, use the daemon instead:

```bash
kinhin daemon install
```
