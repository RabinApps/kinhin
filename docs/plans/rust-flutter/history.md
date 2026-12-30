# History of the port

> **Goal (Alex, 2026-12-25):** keep a history of everything done on the port, as the source for the release notes and the blog post of the
> release. This page is that history. Decisions and their reasons are in the [decision log](decision-log.md), and what is still missing is in
> [parity.md](parity.md).

## How to keep it

1. Whoever finishes a piece of work adds its entry in the same push, in its own commit if the work is already committed.
2. An entry says what a user or a reader of the blog gets from it, then the commits or the pull request. One to three sentences.
3. Record what went wrong and what was learned as well. That is what a blog post is made of, and nobody remembers it later.
4. Write only what was run or measured, and say on which system. Say when something has not been tried on a real machine.
5. Newest day last. Entries are not rewritten later: a correction is a new entry.

## Milestones

The entries up to the morning of 2026-12-25 were written afterwards, from the commits and the decision log.

| Date | What happened | Commits |
|---|---|---|
| 2026-12-18 | The plan: a Rust core and one Flutter app for macOS, Linux and Windows, step by step beside the Swift product. The main driver is Windows. | [decision log](decision-log.md) |
| 2026-12-20 | The RPC gets JSON Schemas and samples of the state files, so that both engines can be held to the same contract. | `c9219a78`, `0088742d` |
| 2026-12-24 | The speed of the Swift product is measured on Linux, as the reference for later comparisons. | [R11](research/R11-swift-baseline.md) |
| 2026-12-24 | The Rust workspace starts, with no unsafe code and a gate of 100% coverage. The first slice runs Gitea jobs in Docker on Linux. | `604fa906`, `92c84c75` |
| 2026-12-24 | The Flutter app starts with Fleet and gets every page, the setup wizard, the tray, notifications, and Shortcuts and Siri. | `5d73d34d` to `24dde8c7` |
| 2026-12-24 | Host mode on macOS, Linux and Windows. Tokens are kept in the Windows Credential Manager, and the daemon has a named pipe that only its user can open. | `b48d7f37`, `6010ee3d`, `98e39530` |
| 2026-12-24 | The other forges follow Gitea and Forgejo: GitHub, GitLab, Buildkite, Bitbucket. Healing, the queue ETA, tasks, telemetry and the task sandbox work in Rust. | `7c331677`, `d53f474b`, `701e969e`, `0c9344f4`, `563c584a`, `a0fb6628` |
| 2026-12-24 | The app is in eight languages. Seven are machine-made and wait for native readers. | `c86cc35b` to `dfc09726` |
| 2026-12-24 | First packages: tar, deb, rpm and MSI, unsigned and unpublished. | `c9d6d107`, `424a6614` |
| 2026-12-25 | Tart and Apple container join the Rust fleet, and the Keychain is read from Rust. Real Macs found problems with pools and VMs that end early, now fixed. | `bc9f3d62`, `c332b14a`, `a9255e24`, `d0739d3f` |
| 2026-12-25 | The Rust program takes its final name, `kinhin`, and the app is shown as Kinhin. | `bc9f3d62`, `8161df38` |
| 2026-12-25 | The last RPC methods arrive: the Rust daemon knows every method of the protocol. | `9457b4a1`, `3b671ed3` |

## Entries

### 2026-12-25: three Swift pull requests carried over

- **A slow Tart is no longer called broken** ([PR 338](https://github.com/RabinApps/kinhin/pull/338), `4e48f2c3`). When `tart --version` did
  not answer in time, kinhin could say that macOS had killed Tart and advise to reinstall it. It now says that Tart did not answer and that the Mac may
  be busy.
  *Learned:* the search in the macOS log found its own search text, and lines about other programs, and took them for evidence.
- **Stop asks first** ([PR 330](https://github.com/RabinApps/kinhin/pull/330), `887399cb`). Stopping cancels running jobs, so the app and its
  tray menu ask before they stop or pause the fleet, and the question offers a pause to those who want jobs to finish. Shortcuts do not ask,
  because they run unattended.
- **The Stop Fleet shortcut says what it does** ([PR 339](https://github.com/RabinApps/kinhin/pull/339), `9405a6f7`). Its description now
  says that running jobs are cancelled, in all eight languages.
- *Learned while testing:* two end-to-end tests timed out on a machine with less than 10 GB of free disk. That was kinhin's own disk reserve
  at work: it holds new instances back when space is short.
- *Not tried yet:* the shortcut in the Shortcuts app and the tray's question on a real Mac.

### 2026-12-25: the app asks the daemon for everything

- **The last calls are connected** (`554e37b9`, `3b671ed3`). Videos, the full health report, containers and volumes, saved benchmark reports, the
  Keychain repair and test alerts now come from the Rust daemon. All were tried with a real daemon on Linux.
  *Not tried yet:* a finished video, and the Keychain repair on a Mac.
- **The Health page hides no problem** (`81c872a2`). It left out failing checks that it had no section for, such as a provision script that does
  not exist. It now shows each of them in the daemon's words, so a newer daemon can report something that the app has never heard of.
- **The app's check on Windows froze without a log** (`e8f51b00`, `834c104a`), also beyond its own time limits. Since it runs in three steps, below
  normal priority, and prints its log at the end instead of live, the tests run to their end in 14 minutes. Which of these helped is not known.
  *Learned:* a guard against full memory or disk had changed nothing, and small steps show where something stands still when no log does.
- *Learned:* recorded answers of a daemon grow old. One still said that the Rust daemon had no benchmarks, hours after it had them, and only the full
  test run on GitHub noticed.

### 2026-12-25: every command, and a comparison that found the forgotten ones

- **The Rust CLI has every command of the Swift product but `video record`** (`29c2b2c8`, `61026081`, `9457b4a1`, `8872b80c`): workflow tests,
  videos, toolchains, `watch`, `jobs`, `queue`, `pipeline`, `bench`, `mcp`, `cleanup`, `mobile` and `config migrate`. `video record` needs the Swift helper.
  *Learned:* the list of open work called these "the last gaps" while a dozen commands were still missing. Only a comparison with Swift's own list
  of commands showed them. That list is now a test, which fails when a command or flag is missing without a named reason.
- **The daemon starts at logon on Windows**, as a task and not as a service, because a service sees neither the user's tokens nor Docker Desktop.
- **A disk error costs no instance its record** (`9457b4a1`). A record that could not be read for a moment was deleted, and with it what said that
  kinhin had made the instance.
- **What ran:** 4,652 tests on Linux, all 18 attacks on the task sandbox blocked, and 18 scenarios with real jobs of Gitea and Forgejo in Docker. A fleet
  ran for 108 minutes while its daemon was frozen, stopped and killed, and its memory did not grow.
- *Learned:* tests written on Linux assumed Linux. Windows takes one letter before a colon for a drive, and asks Docker one more question. Only runs on the
  real systems showed that.
- *Learned:* a test that failed once in 160 runs looked like chance. The test let Docker come back a moment too early, so a job could start between
  the engine's look and its cleanup. Now it passes 600 times in a row.
- *Found on the way:* reading the Swift code this closely turned up dozens of its bugs, listed in [swift-bugs.md](swift-bugs.md).
- *Not tried yet:* Tart and Apple container with the new commands on a Mac, and a Windows PC of a real user.

### 2026-12-25: what a real Mac and a real Windows said to it

- **The daemon as a Windows task works with the real Task Scheduler** (`4adc4bd4`): on GitHub's Windows machine the installer's test installed,
  restarted and removed it. *Not tried yet:* a logon on somebody's own PC.
- **A killed benchmark no longer blocks a Mac.** On a real Mac the VM of a benchmark stayed when its daemon was killed, and kept one of the two places
  that Apple allows until the next benchmark. Now the next daemon removes it.
  *Learned:* the names alone would have been the wrong guide, because another kinhin on the same Mac can be measuring at that moment. So only
  instances count that belong to a run whose files are in kinhin's own folder.
- **A cancelled update on Windows left its package behind.** Only GitHub's Windows machine found it, with one of 4,303 tests: the folder was
  removed while its file was still open, which Windows refuses. The update's lock was also let go before the folder was gone.
  *Learned:* taking a value apart in Rust turns the order around in which its parts go. The order of the fields, which was right, did not count any more.
  *Not run at the time of writing:* the fix on Windows itself; the next CI run shows it.
- **Windows has run the fix**: all 4,305 tests passed on GitHub's Windows machine (`b27593b0`), the one for the cancelled update among them.
  The coverage check then named four small spots that no test reaches on Windows. They are functions of their own now, with tests for every system.
- **Tests cannot touch the Docker or the VMs of whoever runs them** (`632ff5d3`). With that guard, all 18 scenarios with real jobs still pass on Linux.
  GitHub's Mac has no Docker, so a line of the guard never ran there; its test now brings a tool of its own.
  On Windows the lines that end the test process counted as never run, because a process that ends itself there leaves no record of its lines.
  What it decides is now tried without ending anything.
- **One more test that depended on luck**: it took a runner away while the engine could still have its job in hand, and then a second runner came.
  29 of 1,500 runs failed under load on Linux, and 0 of 6,000 after the test waits for the engine to see that the job is gone.

### 2026-12-26: attacking the one isolation we had never tried

- **Hostile jobs against strict Bitbucket isolation** (the outside runner: Atlassian's runner on the host in a
  bubblewrap + Landlock sandbox, each step in a fresh Docker container, the only way out an HTTPS relay that dials
  public addresses alone). This was the last isolation mode with no attack test. With approval to run them in the
  cloud container only, against a stand-in Bitbucket, eight attacks now live in `crates/kinhin-cli/tests/outside/hostile.rs`:
  root in a step cannot reach the machine, links and special files lead nowhere, a taken-over runner stays in its
  sandbox, the way to Bitbucket leads nowhere else, the runner's own `tart`/`sshpass` calls get it nothing else, a
  flood stays small, what a step leaves does not stop the next step or the hand-back, and a runner that clings ends
  with the instance. Each runs the same attack twice: once from inside the sandbox and once from an unconfined control
  container. A pass is the sandbox *holding* while the control shows the attack is real, not the attack being
  impossible to mount.
  *The one real finding:* the relay would open a tunnel to RFC 5737 TEST-NET ranges (`192.0.2.0/24`, `198.51.100.0/24`,
  `203.0.113.0/24`) — documentation addresses that are not public. `crates/kinhin-outside/src/address.rs` now refuses
  them, and the relay's own test lists them among the addresses it must not reach.
  *Learned:* a hostile job that leaves a very deep directory tree does not break kinhin; it only slows the fuse2fs disk
  the Linux test harness uses to fake a VM, so the test leaves a tamer tree. And "find the secret in another process"
  or "find kinhin's folder in the mounts" look like leaks from inside a container but are the probe reading its own
  command line and Docker exposing its own mount source — neither crosses the boundary.
  *Note:* strict mode stays refused by name on every host. These tests verify the isolation that mode would build if a
  future release turned it on; they do not turn it on.

### 2026-12-26: a real GitLab, a real collector, and two bugs that no stand-in had shown

- **GitLab runs real jobs with the Rust engine**, versions 19.7.0 and 16.11.10, in Docker, under `strict` and on the machine itself.
  `scripts/rust/gitlab-live-test.sh` starts a throwaway server and repeats it.
- **A cancelled job of GitLab now cleans up.** Since version 17 such a job is `canceling` while its `after_script` runs. kinhin asked only for running
  jobs, took the runner for idle and deleted it, and the job stayed `canceling` for good.
  *Learned:* the fake server knew only the states we had thought of. An older server answers 400 to a state it does not know, so the question depends on the version.
- **kinhin takes the newest runner of GitLab, not the one published last.** GitLab publishes fixes for older versions on the same day, and its "latest" was
  19.5.6 when 19.7.0 was out. The Swift product has both bugs: [swift-bugs.md](swift-bugs.md).
- **Telemetry reaches a real OpenTelemetry Collector** over HTTP and gRPC, also what was sent while the collector hung.
- *Not tried yet:* gitlab.com, and Buildkite, Azure DevOps and Bitbucket on their real servers. All results are in the
  [test plan](macos-windows-test-plan.md#31-results-on-linux).

### 2026-12-26: the first jobs for Windows, in Windows containers

- **`docker.platform: windows/amd64` runs GitHub jobs in Windows containers**, each in a small Hyper-V VM of its own. It extends the Docker
  provider, so queue, scaling and clean-up are the ones that Linux jobs have. The Swift product has nothing like it.
- **Whatever does not work yet is refused by name**: other forges, several runners in one container, `strict`, tasks, benchmarks and images made by kinhin.
- *Learned:* PowerShell reads a script from standard input in the code page of the console, and goes on after an error. So the script travels as base64.
  A runner that inherits the pipes of `docker exec` keeps it open until the job ends.
- *Found on the way:* GitHub now refuses runners that are more than about a month old. The version that the Rust code falls back to when it cannot read
  the list of releases, 2.325.0, is one of them.
- **GitHub's Windows machine runs it for real**: CI starts a container with Hyper-V isolation, downloads GitHub's runner in it, checks it and asks GitHub with a
  wrong token, which GitHub refuses. We had expected that a hosted machine could not.
- *Not tried yet:* a real job of GitHub, and Windows 10 or 11. The [test plan](macos-windows-test-plan.md#64-docker-mode) has the steps, W49 to W54, W64 and W65.
- *Open:* whether the license of the Windows images allows CI on Windows 10 and 11. Alex reads it that way; the full text has not been checked.
- **The same day, five more forges.** Gitea, Forgejo, GitLab, Buildkite and Azure DevOps run their jobs in Windows containers too, and the output of a
  running job is shown live. Bitbucket stays refused, because nobody publishes a checksum of its runner for Windows.
- **`kinhin image prepare --docker` makes a Windows image** with Git, Bash, Node.js and the runners, and runs the user's own PowerShell script in it.
  *Learned:* Microsoft's Server Core has neither Git nor Node.js, so the usual `actions/checkout` could not work in it. Docker cannot commit a Hyper-V
  container that runs, so the container stops first.
- **The app offers Windows containers** on an x64 Windows PC, on the Docker card and in the wizard. A change between Linux and Windows resets the image,
  because an image is of one system.
- **Real jobs run in Windows containers on GitHub's Windows machine**, from a throwaway Gitea, in an image that kinhin made: one that works, one that
  fails, one that outlives a killed daemon and one that is cancelled. `scripts/rust/windows-container-test.sh` repeats it. Of the other forges, the real
  runners start there; no job of theirs has run.

### 2026-12-26: GitHub no longer takes our old runner

- **A Tart VM of a GitHub scale set downloads GitHub's newest runner** when its image has none, and checks its published SHA-256. It downloaded 2.325.0 before,
  which GitHub refuses by now. The version for the time when GitHub's list of releases cannot be read is 2.339.1.
- *Learned:* GitHub wants a runner that is at most some weeks old, so a version that is fixed in the code stops working by itself. The Swift product still
  has 2.325.0: [swift-bugs.md](swift-bugs.md).
- *Not tried yet:* a real scale set in a VM. The download ran in a real shell with a stand-in for GitHub.

### 2026-12-26: the first step of Hyper-V VMs

- **The Rust code can make throwaway Hyper-V VMs**, run scripts in them and remove them with their disks. Each VM only stores what differs from a base disk, so
  making one copies nothing. It is the first of [four steps](14-windows-host.md#hyper-v-vms): no fleet uses these VMs yet.
- *Learned:* a script and its values travel apart, both on standard input. So no name or password needs quoting, and none is in a text that Windows may log.
- *Learned:* a VM is taken for kinhin's by the folder its files are in, not by its name. An earlier mix-up with containers named `kinhin-*` showed why.
- *Not tried yet:* a VM with a Windows in it, on any machine. The [test plan](macos-windows-test-plan.md#64-docker-mode) has the steps, W55 to W57.

### 2026-12-26: a real Hyper-V runs the VMs

- **GitHub's Windows machine makes a real Hyper-V VM**, starts it again after a stop, removes it with its files and sweeps what a crash would leave, in under
  a minute. Its disk is empty, so no Windows ran in it.
- *Learned:* GitHub's hosted Windows machines have Hyper-V, so more of this can be tried in CI than we had planned for.

### 2026-12-26: a fleet runs GitHub jobs in Hyper-V VMs

- **A `hyperv:` section in the config gives each GitHub job a Windows VM of its own.** Queue, scaling, routes, doctor and clean-up are the ones that the other
  runtimes have. It is the second of [four steps](14-windows-host.md#hyper-v-vms). `strict` refuses these VMs until rules keep them off the network.
- **The password of the Windows in the VMs is stored like a token**, with `kinhin auth set --hyperv`, and never goes into the config file.
- *Decided:* the runner starts as a scheduled task in the VM. Nobody could tell whether a process outlives the session that started it, and a task does not
  depend on the answer.
- *Not tried yet:* a VM with a Windows in it, and so a job. The [test plan](macos-windows-test-plan.md#64-docker-mode) has the steps, W56 to W59.

### 2026-12-26: rules keep a Hyper-V VM off the network, tried on real VMs

- **A strict VM gets rules in the virtual switch of the PC**, out of reach of the job. It is the third of [four steps](14-windows-host.md#hyper-v-vms).
  `strict` stays refused on Windows until the attack has failed on a real Windows 11 Pro PC.
- **CI attacks the rules from inside a VM.** A small Linux tries the PC, a second VM and IPv6, first without the rules. On GitHub's Windows machine it reached all of
  them without the rules, and with them only names at the gateway and the internet.
- *Still open:* with the rules the guest could make a second VM take it for the PC for a few seconds, by a forged ARP claim. `strict` cannot be allowed before
  that is closed.
- *Learned:* the control run was worth it. It showed that the guest's `nc` never sent its UDP packet, which with the rules alone would have looked like a
  success. The guest also needs a kernel of its own: GitHub's Linux machines run on more than one cloud, and only the kernel for Azure knows Hyper-V.

### 2026-12-26: kinhin makes the base disk of its Windows VMs

- **`kinhin image prepare --hyperv` turns a Windows ISO of the user into a base disk**, with an administrator, GitHub's runner and what the user's own script installs.
  It is the last of the four steps. kinhin neither downloads nor hands out Windows.
- *Changed from the design:* all disks share one stored password, so a fleet goes on with its old disk until the config names the new one.
- *Not tried yet:* any of it with a real installer. The [test plan](macos-windows-test-plan.md#64-docker-mode) has the steps, W60 to W63.

### 2026-12-26: an ended job does not come back for a moment

- **An instance forgets its job and starts to be removed in one step.** Before, a late answer of the forge could come in between, and the app showed a job that
  had ended until the instance was gone. A test that failed once on GitHub's Linux machine showed it.

### 2026-12-27: the Windows app talks to its daemon

- **The app on Windows reaches the daemon.** Until now it looked for a Unix socket while the daemon served a named pipe, so it never showed a real fleet. The app now
  starts the `kinhin.exe` in its bundle, which carries the calls and already knew how to check that the pipe is the user's own.
- *Learned:* the package test had started the app and the daemon side by side since the first MSI and asked only the CLI whether the daemon answers. It now also asks the app's log.
- *Not tried yet:* by hand on a real Windows PC. The [test plan](macos-windows-test-plan.md) has the steps, W19 to W21 and W42 to W48.

### 2026-12-27: develop is merged again

- **The branch has all of `develop` up to `a46814c6`**: the queue ETA of the Swift product, its config reload that ends no jobs, the smaller search for GitHub runners
  that never register, and the code signing policy. Rust had these features already, so no behaviour was ported in this merge.
- **Both engines now share the contract of the queue ETA.** Its methods and the `eta:` settings are in the schemas that are generated from Swift, and no longer
  in the list of what only Rust has.
- *Learned:* the shared schema found a mistake in Swift at once. A misspelled key under `eta:` was ignored there; it is refused now, as in Rust.
- *Learned:* the design file cannot be merged by git. It was merged frame by frame, by the ids that both sides kept.

### 2026-12-27: the daemon answers everything the app asks

- **The health check says how kinhin was installed**: from which package, whether the program of the installed service is gone, and whether several copies are on `PATH`. The app shows it on
  Health and `kinhin doctor` prints it. It is advice and never stops a fleet.
- **The app's Isolation tab no longer says "not checked" for shared guests and the shared toolchain cache.** The Rust daemon now reports both, as the Swift doctor does.
- *Learned:* the plan still listed methods as missing that had been built days before. Comparing the schema, the daemon and the app's calls showed that only these parts of one answer were open.
- *Not tried yet:* on a real Mac or Windows PC.

### 2026-12-27: both engines decide the same

- **The Swift engine can write down what it decides, and Rust makes the same decisions again.** 30,000 random scaling plans and 1,860 random first passes of whole engines were
  compared: which job runs where, with which isolation and runners, and what is refused. What still differs was known and is [listed](06-fleet-engine.md#shadow-cutover-and-rollback).
- *Found in Rust and fixed:* on a Mac with VMs and a host route, the jobs on the Mac itself took the places of its two VMs, so a large Mac ran two runners where Swift ran five.
- *Still open:* a trace of a real fleet. The random queues do not have what only days of use bring.

### 2026-12-27: strict Bitbucket jobs run on a Mac

- **The Rust engine runs strict Bitbucket jobs in Tart VMs and Apple containers.** Until now it refused what the Swift engine runs, the last known difference in which jobs start. Atlassian's
  runner stays on the Mac in a sandbox, and each step gets a new VM or container.
- *Changed from Swift:* the runner, its sandbox and its disk are new for each step too, as on Linux. Swift keeps them and cleans up between two steps.
- *Learned:* Linux and macOS differ in only four things: the sandbox, how what is in it is ended, the disk, and how processes are listed. The rest is shared.
- *Not tried yet:* on a real Mac, or against the real Bitbucket. The [test plan](macos-windows-test-plan.md#59-apple-container-and-tart) has the steps, M78 and M79.

### 2026-12-27: what could still be checked on Linux

- **One test suite holds both daemons to the same contract.** The 81 RPC tests that only the Swift daemon had now run against the Rust daemon too, and all pass with both on Linux. CI runs them for Rust
  with Docker on Linux and with Tart stand-ins on a Mac.
- **The Rust fleet counts running tasks when it decides what fits on the machine**, as the Swift fleet does. A job waits while a task needs the room, and a task gets the place of an idle runner. Tried with a
  real Gitea, a real Docker and a real task on Linux.
  *Learned:* two idle runners could be ended for one task, because the first was still being removed. Running the same test hundreds of times found it.
- **Every state file has a sample that both engines read**: tokens, scale sets, the marker of a one-job runner, and the files of an outside runner.
- **The app says in its eight languages what it noticed about a file or folder** when it proposes a task. Until now these warnings were always in the daemon's English. The new texts are machine-made.
- *Not tried yet:* on a real Mac or Windows PC.

### 2026-12-27: the contract suite on a Mac

- **The contract suite's first full run with the Rust daemon on a Mac waited in vain for its fleet** ([PR 356](https://github.com/RabinApps/kinhin/pull/356) had been tried on Linux only). The test setup was
  wrong, not the daemon: the stand-in Tart had no base image, no VM of the default size fits on GitHub's Macs, and the queued jobs asked for a label that no runner has.
- *Learned:* a wait that runs out has to say what the daemon said. The suite now prints its last status and its log, which showed all three causes.

### 2026-12-27: the core of Kinhin Relay

- **The Rust engine can sign a machine in to Kinhin Relay and hold its connection** ([PR 357](https://github.com/RabinApps/kinhin/pull/357)): the messages, the code to approve in the browser, and a listener that
  takes runs, renews its token and reconnects. It follows the Swift code of [PR 200](https://github.com/RabinApps/kinhin/pull/200) before that is merged, and is held to the same contract file and 13 transcripts.
- *Learned:* a message too large for Relay would have been sent again for ever, so what a job says about itself is now cut at 2,000 characters.
- *Not usable yet:* no account can choose Relay. [What is left](04-forges.md#kinhin-relay-in-rust) comes next; caches and the app wait for PR 200.
- *Not tried yet:* against a real Relay.

### 2026-12-27: Kinhin Relay runs jobs

- **A machine can take jobs from Kinhin Relay with the Rust engine** ([PR 357](https://github.com/RabinApps/kinhin/pull/357)). `kinhin auth relay` signs it in, `kinhin start --relay URL` also starts the fleet, and `kinhin relay` shows
  and changes its workspaces, who may use it, its settings and its jobs.
- Relay sends a job together with its runner's config, which no other forge does. So the engine starts nothing ahead of a job, and asks the instance itself how its runner ended.
- *Changed from Swift:* a machine without a config file is told so before somebody approves it in the browser, not after.
- *Left out:* caches, the setting for the local network, the connection in `status`, and the app. They wait for [PR 200](https://github.com/RabinApps/kinhin/pull/200).
- *Not tried yet:* against a real Relay, or on a Mac.

### 2026-12-27: Kinhin Relay sends jobs of Gitea and GitLab

- **The Rust engine takes the jobs of Gitea and GitLab servers that Kinhin Relay sends** ([how](04-forges.md#kinhin-relay-in-rust)). Relay registers the runner, and the instance downloads and checks the server's own program.
- It was the first try with a real Relay: sign-in, connection and GitLab jobs in Docker on Linux.
- *Learned:* a job that takes less than two seconds is over before the script looks whether its runner started, which counted as a failed start. No stand-in had shown it; a real GitLab did at once.
- *Not tried yet:* Gitea's runner program, whose download was blocked, and anything on a Mac.
