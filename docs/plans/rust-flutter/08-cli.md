# 08 CLI

> **Phase:** P4 · **Status:** In progress: every command but `video record`; `scripts/golden` has not run against it · **Blocked by:** 06 · **Blocks:** 12 · **Gate:** G3
> **Primary sources:** `Sources/kinhin/` (10.2k; `Commands/*`, `MCP/`, `Spec/`), `scripts/golden/`, `Tests/KinhinCLITests/` (7.9k), `npm/`
> **Destination:** `kinhin-cli` (clap)

## Goal
A Rust `kinhin` binary with the same command tree, flags, output and exit codes as the Swift CLI.

**Non-goals:** new commands or renamed flags.

## Keep / replace
| Swift | Fate |
|---|---|
| `Commands/` (status, start, stop, pause, doctor, config, auth, task, image, runtimes, toolchains, queue pin, jobs, pipeline, heal, bench, telemetry, update, video, mobile, workflow, sandbox, reset, cleanup, issue, alerts, setup) | Replace |
| `CLIExit`, `ExitRule`, `Output`, `JSONOutput`, `StatusDocument`, `HelpText` | Replace; output formats kept |
| `Commands/MCP/`, `Spec/` | Replace |
| `scripts/golden/cli-help.txt` | Kept; the acceptance suite |
| `npm/` wrappers | Kept; ship the Rust binary |

## Interfaces and contracts
RPC for daemon-backed commands; in-process crate calls for offline commands (config, doctor, image). Shell completions and `--help` text identical. Exit codes unchanged.

## Work breakdown
1. Scaffold clap with the full command tree and `--help` generated to match goldens. Exit: help diff empty. Test: golden help diff.
2. Daemon-backed commands (status, start, stop, pause, resume, drain, queue, eta). Exit: JSON output equal. Test: contract plus golden JSON.
3. Config, auth and setup commands. Exit: identical output and exit codes. Test: ported CLI tests.
4. Task, image, runtimes, toolchains, jobs, pipeline commands. Exit: golden equal. Test: golden plus ported tests.
5. Heal, bench, telemetry, update, video, mobile, workflow, sandbox, reset, cleanup, issue, alerts. Exit: golden equal. Test: same.
6. MCP server mode and spec export. Exit: spec output equal. Test: spec golden.
7. Completions, error messages and interrupt handling (`InterruptBridge`). Exit: manual checklist plus `scripts/e2e.sh`. Test: e2e with the Rust CLI.

### What exists

The Rust `kinhin` has `version`, `update`, `issue`, `daemon`, `daemon install`, `daemon restart`, `daemon uninstall`, and the commands that control a fleet. A service has the same name
as Swift's, so installing one replaces the other. What differs from Swift:

- It has the name of the Swift program. Cargo builds it in `target/`, Swift in `.build/`, and the scripts name the one that they mean by its path. `--version`, `-v` and `version`
  print the line that Swift prints. A debug build never installs itself as a service and is never replaced by an update, so it cannot take the place of a release by accident.
- `bench` makes a relative `--project` a full path before the daemon gets it. More about it is in [Benchmarks](../../benchmarks.md#kinhin-in-rust).
- `update` also works for an MSI and for the tar archive of the app. It has no `--version` and no `--force`, because it never goes back to an older version, and it cannot be pointed at another
  server ([11](11-packaging-release.md#linux-and-windows)).
- `doctor` has the document of the RPC, so it leaves out the same parts and names them in "not checked". It asks no daemon. `--bundle [FILE]` writes the file for a bug report,
  which no other user can read at any moment, and which names the system it is on.
- `video` has all but `record`, which is refused by name ([what differs](../../videos-for-your-project.md#kinhin-in-rust)).
- `issue` opens the page also on Windows, and on Linux when there is a desktop. It sends nothing.
- `image` has `prepare`, `digest`, `update`, `list`, `delete`, `prune` and `rollback`, for Docker and, on a Mac, for Tart and Apple's `container`. `prepare` without `--docker` or `--container` makes the image
  of the VMs, with Swift's `--image`, `--all`, `--source`, `--target`, `--linux` and `--project`
  ([what differs](05-runtimes-images.md#tart-images-in-rust)). Swift has `rollback` for Tart alone. `delete` and `prune` leave out a runtime that does not answer, with a
  warning, unless none answers. A config that is wrong ends each of them, where Swift goes on without it in the last three.
- `workflow test` runs each job in Docker with a copy of the folder, where Swift runs the steps on the machine itself ([what differs](../../workflow-testing.md#kinhin-in-rust)).
- `workflow route` changes the labels of a workflow file by its YAML, not by its lines, and adds the route that they need ([what differs](../../runtimes.md#route-a-workflow-with-kinhin-in-rust)).
  As in Swift, the repository is always that of the first GitHub account, or else of the first account.
- `mobile init` writes the same files as Swift ([what differs](../../mobile-fastlane.md#kinhin-in-rust)).
- `heal` without a daemon shows no old events, because they are read over the RPC.
- `status --json` has `eta` while estimates are on. `telemetry` shows what the export does.
- `reset` has the scopes `config`, `daemon` and `all`, and on a Mac `sandbox` for the sandbox users. Its plan says what happens to the fleet: `config` stops the engine, and the running jobs end with it. A daemon then waits for a new config,
  where Swift goes on with the tokens it just removed. It refuses to empty the home folder or a folder above it, follows no links, and claims only what it did.
- `cleanup` has Swift's flags, texts and document, with `notes` in the document and `--dry-run` for what it does without `--yes`. It says "instance" where Swift says "VM", because it also removes
  containers. It is stricter than Swift:
  - Nothing goes while a fleet runs, also one in a terminal. A daemon with a stopped fleet keeps its instances, and only images and the cache go.
  - An instance goes only when kinhin's own record says that it made it. Others with such a name are listed in a warning and stay.
  - Of the images those go that kinhin made or downloaded, with those for projects. One that the user made stays, also when the config names it, and so does one that is in use.
  - A cache folder that the config names is emptied only of the parts that kinhin made.
  - `--image` may list a `kinhin-firewall-init:<digest>` image of another kinhin on this machine: it is named after its content, all of them share
    it, and whoever needs it next builds it again.
  - It exits with 1 when something of the plan stays, and with 4 when it refuses.
- The words fit the system: a LaunchAgent, a systemd user unit, or a scheduled task on Windows.
- An install that fails leaves nothing behind: it removes the service, or puts back the service that was there and starts it again. Swift leaves the new file.
- The service file is only readable by its user, and a variable that is not text is left out of it instead of dropping all of them.
- A debug build refuses to install itself because of how it was built, not because of its path.
- Windows has the three commands too, which Swift does not ([below](#the-daemon-on-windows)).
- `status` without a daemon says how many instances and jobs there is room for, as Swift does, and lists what no daemon manages: the instances of every runtime with a record of kinhin,
  each with its runtime, VMs in which an image is made, and what only has such a name. Swift lists VMs only, by name and state. An instance that nobody can look for is a warning.
- `watch`, `jobs`, `queue` (with `next` and `clear`), `pipeline`, `requeue`, `skip`, `runtimes` (with `route` and `size`), `support`, `mcp` and `kinhin` alone are there, with Swift's texts,
  documents and exit codes. The usage texts are clap's. A name from a forge is shown on one line, so it cannot look like another row. What else differs:
  - `pipeline --job NAME --json` has only that job, and only the instances that run it. Swift prints every job.
  - `runtimes` with a config that no fleet can come of exits with 3 and says why, where Swift shows an empty list. `availability` names only the runtimes that this system can have.
    `repo` is the scope of the first GitHub account.
  - `mcp` has the tools, schemas and descriptions of Swift, byte for byte. `arguments` that are not an object are refused, also a list. A message has at most 4 MiB and 64 levels. Every text
    of an answer goes through the redaction and loses its control characters, and only a string or a number comes back as `id`.
- The systemd unit has `KillMode=process`, so that a restart of the service leaves the runners of [host mode](13-linux-host.md) alone.
- `eta status`, `clear` and `rebuild` are those of pull request 284 ([rust-core](rust-core.md#queue-eta)). The flags can also come before the subcommand.
- `alerts test` and `alerts set-token` work without a daemon.
- `auth` has `set`, `add`, `remove`, `clear`, `list`, `status` and `repair`. A daemon that runs stores the token itself and uses it at once; without one the command writes the store. A token comes from
  a hidden prompt or, with `--token-stdin`, from a pipe, never from an argument. A Ctrl-C at the prompt ends with 130 and shows again what is typed. On Windows the prompt cannot hide the token yet, so it
  asks for `--token-stdin`. No part of a token is shown, and `status --json` has the shape of `auth` in `doctor`.
- `auth relay`, `relay` and `start --relay` are those of pull request 200 ([Kinhin Relay](04-forges.md#kinhin-relay-in-rust)), without `relay cache`. Texts say "this machine". What else differs:
  - Without a config file `auth relay` ends before anybody is asked to approve a machine. The account is written before the token, so that a daemon never uses the new token for the old machine.
  - `start --relay` gives a second Relay on the same host a name with a number. Swift would replace the account of the first.
  - `relay feedback --category` takes only the four categories that Relay knows. A job without a start is shown as waiting, also when Relay sends `null` for it.
- `task list` takes the last run from the history, so a run without a daemon shows too, and masks `run` in `--json`. `task add` warns when the task cannot run on this machine, `task run` refuses such a task at
  once with exit code 4, and a number that is none is a usage error (2). Ctrl-C ends the run first, then `task run` exits with 130.
- The value of `task set-secret` comes from a hidden prompt or a pipe; `--from-file` is gone, because `--token-stdin < FILE` does the same. `secrets check` exits with 1 when
  there is no value.
- `sandbox status` works on every system and is about the [task sandbox](isolation-parity.md#4-the-task-sandbox-and-sandbox-users). The other `sandbox` commands are about the sandbox users of a Mac and refuse.
- `config init` writes the starter file. It ends with a line break, and the one for Windows talks about Windows.
- `config validate [FILE]` has Swift's texts, document and exit codes, for any file. It also lists the notes as text. `config migrate` translates every old key that Swift's does. What differs:
  - It keeps the comments inside the blocks that it replaces, and names each key there that it does not know. Swift drops both without a word.
  - A key that it cannot move, such as one in braces, stays and is a warning. It then says "nothing was migrated", where Swift says that the config is up to date.
  - `--write` writes a private file in one step, keeps the old one as `config.yaml.bak`, and refuses when the file changed meanwhile or is a link. A second run changes nothing.
- `config export` has no secret. Tokens are never in a config, and what else is one in it, such as the address of a webhook, is cut out as `[REDACTED]`, with one more
  line in the header and a warning on standard error. Swift writes it as it is. It does not overwrite the config file itself, also not with `--force`.
- `config reload` asks first while the fleet runs (`--yes` leaves the question out, and a script needs it), and says afterwards what still runs. Swift does not ask. It never
  ends a job: the daemon refuses a config that removes an account with instances, or moves it to another server or scope, and goes on with the old one. That holds for
  every reload, also after an edit in the app. Swift removes those instances.
- `config import` writes `config.yaml` and `config.yaml.bak` in the support folder and nothing else. It checks everything first, and refuses more than 1 MiB, text that is not UTF-8, a file
  that is a link or no regular file, a config that does not load on this machine, one that still has `[REDACTED]` (it names the lines), and a `config.yaml` that is a link or changed
  meanwhile. When it fails, the old config stays. Its review also lists the servers of webhooks, telemetry and Ollama, which Swift leaves out. Its last line names `kinhin doctor`.
- `keychain-verify`, also as `--keychain-verify`, prints one row for each token (`account`, `legacy`, `ok`) and never lets macOS ask. It works with the store of every system. An
  empty store says so, where Swift speaks of the environment. A debug build on macOS has no code that opens the Keychain, so it exits with 2.
- `auth repair` on macOS looks at the tokens again with `keychain-verify` in a new process, as Swift's does: "Allow" is only for the process that asked. It has not run on a Mac yet.
- `setup repair` has `host-agent`, `docker`, `container` and `tart`. The first installs Gitea's runner on every system; Swift's does that on macOS only. On Windows `docker` says where
  to download it. On Linux `container` and `tart` say that they need a Mac, where Swift compares the version of the kernel with that of macOS. The installs were only tried with
  stand-ins for Homebrew, `apt-get` and `sudo`.
- `setup status`, also as `setup-status`, shows the checks of `kinhin doctor` as Swift's list, with the same marks, words and commands. It creates no starter config, and has one more row, `daemon`: whether a
  fleet can start. `ready` is that of `doctor`, so an isolation that this machine cannot give counts too; when every row is good, the last line names `kinhin doctor`. `host-agent` is
  named, as `not checked:` and in `notChecked`, while no config says whether host mode is used. The row of a provision script also has the reason. `clt` is only in the way while Tart is missing: nothing but
  Homebrew needs these tools. They were only tried with a stand-in.
- `toolchains` works without a daemon: alone, with `--json`, and with `--project OWNER/NAME [--ref REF]`; `detect`, `inspect`, `list-images`, `helper` and
  `prune` ([what it does](05-runtimes-images.md#images-for-single-projects-in-rust)); and so does `image prepare --project OWNER/NAME [--ref REF]`. The documents are Swift's. The
  exit codes are 0, 2 for a wrong command line, 3 when the config or the project is the problem, 4 for a forge or Tart. What differs:
  - The file of a repository is read on GitHub, GitLab, Gitea and Forgejo. Swift only asks GitHub for `--project`. One that is too large or wrong is ignored with a warning, as for a job.
  - An overview with a config that does not load says so on stderr. Swift shows it as one without projects.
  - `list-images` and the documents show times in UTC.
  - `helper` needs `--linux`: the images of macOS VMs do not have that command yet.
  - `detect --write` follows no link inside the project, and the new file is only for its owner to read. `--json` and `--write` exclude each other.
  - `inspect` has a line `ignored:` for a repository whose own file is wrong.
- `toolchains add` does all of its work in the process of the command, also while a daemon runs, as `image prepare` does. The same file locks keep the two from working on one image
  of Tart or Apple's `container`; Docker has none, so the command compares the number of the image before it commits. Afterwards it asks the daemon to reload the config. Exit codes:
  0, 1 when an instance or the image lacks the tools, 2 for an unknown id or pool, 3 for the config, 4 when the list of instances cannot be read, 130 after Ctrl-C. What differs from
  Swift is in [toolchains.md](../../toolchains.md#add-a-tool-to-running-runners). It has not run on a Mac: Tart and `container` were only tried with stand-ins.

### Flags of Swift that are missing or differ

`crates/kinhin-cli/src/arguments/parity.rs` compares this command line with the commands, aliases and flags of Swift in `swift-commands.txt`, and fails when one is
neither there nor one of its named exceptions. Everything that is not in this table is the same.

| Swift | Here | Why |
|---|---|---|
| `auth set --token`, `auth add --token` | Missing | Every user of the machine can read an argument with `ps`, and it stays in the history of the shell. `--token-stdin` does the same |
| `image prepare --runner-version` | Missing | It does nothing in Swift ([bugs](swift-bugs.md)). Each image gets the newest agents |
| `image prepare --linux` without `--from` and `--iso` | Refused | It makes a VM without a system, which nothing can use |
| `sandbox setup --verify`, `sandbox install --verify` | Missing | It checks copies of Node, ripgrep and `srt`. This version copies none, and `sandbox status` looks at those that are there |
| `task set-secret --from-file` | Missing | `--token-stdin < FILE` does the same |
| `update --force`, `update --version` | Missing | An update has to be newer than what is installed, and is the newest release |
| `reset --scope sandbox` | Refused, except on a Mac | No other system has sandbox users |
| `video record` | Refused by name | It needs a Mac and is not ported |
| `help`, `--keychain-verify`, `--version` and `-v` | The same | They are read before or beside the commands, so the comparison names them |

### The daemon on Windows

Tested with stand-ins for `schtasks` and `whoami`, and with the real Task Scheduler on GitHub's Windows machine, where the MSI's test installs, restarts and removes the daemon (2026-12-25). Not tried: a logon on somebody's own PC.

- **A task of the Task Scheduler that starts at logon**, not a Windows service: a service runs as another user, who sees neither the tokens in the user's Credential
  Manager nor Docker Desktop. The task is for this user alone, so it needs no administrator. It has no time limit and also runs on battery. Its name is `kinhin-daemon-` and the SID of the user,
  because all users share the names. `schtasks.exe /Create /XML` registers it; the file for that is private and goes afterwards.
- **No window.** The daemon is a program for a terminal, so the task runs `kinhin-background.exe`, which has to lie beside `kinhin.exe` ([packaging](11-packaging-release.md#the-daemon-on-windows)).
  It starts `kinhin daemon` with a hidden console. Five seconds after a daemon that failed it starts the next, because the Task Scheduler takes any exit code for a success. When Windows ends
  the launcher, the daemon ends too, but not the runners on the machine itself.
- **`daemon-service.json` in the support folder** says that the daemon is installed, and holds what a unit or a LaunchAgent would: the program and a few variables. These are `KINHIN_SUPPORT_DIR`,
  `KINHIN_INSTANCE_PREFIX`, `DOCKER_HOST`, `DOCKER_CONTEXT`, `DOCKER_CONFIG`, `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY`, `OTEL_EXPORTER_OTLP_ENDPOINT` and `OTEL_EXPORTER_OTLP_PROTOCOL`. Tokens
  are not among them, and an address with a user or a password is left out with a warning.
- **A gentle end.** `restart` and `uninstall` drain as elsewhere and ask the daemon with [`shutdown`](../../rpc-protocol.md). They wait 30 seconds before they have Windows end the task.
- **`install` waits for an answer** and takes itself back without one. It refuses when a daemon runs in a terminal, when the launcher is missing, and for a path with `%`, `$(` or quotes, which the Task
  Scheduler would change.
- **`update --restart-daemon`** ends the daemon after the download was checked, installs, and starts the daemon again, also the old one when Windows Installer failed. When the new daemon does not
  answer, the command says so and exits with 4. It does not go back to the old version, as on the other systems.
- **`doctor` and `setup status`** have a row `daemon-task`: whether the task runs, waits, is switched off or is gone.
- **The environment.** A task has no variables of its own, so what the systemd unit and the LaunchAgent hold has to go into a file that the daemon reads.
- **An update** cannot replace a program that runs: stop, replace, start.

The rest is there: `Installed` has one file per system, with the wait for the answer and the way back after a failure.

## Test migration
`KinhinCLITests/*` ported; `scripts/golden` is the cross-implementation suite; the Swift CLI keeps running them until deleted.

## Shadow, cutover and rollback
Until G5 the releases ship the Swift `kinhin`, and the packages of the Flutter app the Rust one. Rollback: the Swift binary stays the default.

## Risks
| Risk | Mitigation |
|---|---|
| clap formats help and errors differently | Custom help templates; golden diffs are gating |
| Scripts depend on undocumented output | Golden coverage of `--json` and human output; changelog calls out any deviation |

## Definition of done
- [ ] Golden diff empty, all commands present.
- [ ] e2e green with the Rust CLI.
- [ ] npm wrapper launches the Rust binary on three OSes.
