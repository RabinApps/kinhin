# Bugs found in the Swift product

Found while its code was compared with the Rust port. The Swift code is not changed here: it only gets bug fixes, each in a PR of its own. "Verified by
reading" means that both sides were read and nothing was run. "Unverified" means that it depends on something that was not tried.

This list has only what no other plan has. More of them stand beside the Rust code that differs: [03](03-core-config-state.md), [04](04-forges.md),
[05](05-runtimes-images.md), [06](06-fleet-engine.md), [07](07-features.md), [08](08-cli.md) and [isolation parity](isolation-parity.md).

The paths are below `Sources/KinhinKit/`, unless they begin with `Sources/`.

## Security

| Place | What goes wrong | What Rust does | How sure |
|---|---|---|---|
| `Tasks/TaskAnalyzer.swift:44` | A login or token in the address of `origin` is copied into the command of the task, and so into `config.yaml` | Leaves the login out | Verified by reading |
| `Tasks/TaskAnalyzer.swift:122` | Whatever `origin` holds goes to `git clone`. It has to be checked to be the address of a server first | Takes only addresses of another host; anything else counts as no remote | Verified by reading |
| `Tasks/TaskAnalyzer.swift:150` | The path of the script is put into a comment as it is. Control characters have to be replaced, because a line break ends the comment | Replaces them with `?` | Verified by reading |
| `Sources/kinhin/Commands/SupportBundle.swift:39-40` | The file is written with the usual rights and made private afterwards. It has to be private from the start | Creates it private | Verified by reading |
| `Config/ConfigTransfer.swift:74` | An export holds the addresses of `alerts.webhooks` as they are. Such an address is often a secret | Leaves a gap for each, and an import refuses the gap | Verified by reading |
| `Config/ConfigTransfer+Trust.swift:8` | The review of an import does not name the servers of `alerts.webhooks`, `telemetry.endpoint` and `healing.ollama.host`, which get data from this machine | Names them, with the address of a webhook masked | Verified by reading |
| `Images/ContainerImagePreparer.swift:99-106` | The folder of a build, which holds the provision script of the user, stays when the process is killed. Nothing removes it later | Removes its own (`container-bake-*`) at the next bake or sweep, and leaves those of Swift alone | Verified by reading |

## Wrong results

| Place | What goes wrong | What Rust does | How sure |
|---|---|---|---|
| `Tasks/TaskCheck.swift:73` | A tool that is asked for its `--version` has the rest of the script as its standard input, on the host and in a VM. One that reads it swallows the task | Gives it an empty input | Verified by reading |
| `Tasks/TaskCheck.swift:95` | Lines that the task itself prints can replace what was found out about the tools | Stops looking for tools when the task starts | Verified by reading |
| `Runtimes/Tart.swift:291` | The wait for an address ends by the wall clock, so a change of the clock or a sleeping Mac cuts it short | Uses a clock that only goes forward | Verified by reading |
| `Images/ContainerImagePreparer.swift:155` | The step that failed is guessed from the path of a script anywhere in the output. A later failure can be reported as one of the provision script | Looks for the message of the builder that names the script which did not complete | Unverified: needs the output of a real builder |
| `Fleet/FleetEngine/FleetEngine+Control.swift:200` | One marker decides for the toolchain cache, the images for projects and the cache of Tart. A bake that swept the toolchain cache holds back the other two for a day | Has a marker for each cache | Verified by reading |
| `Images/ProjectDetection/RepoInspector.swift:193` | Repositories of the same name on two servers count as one | The same: the first account that lists the name counts | Verified by reading |
| `Images/ProjectDetection/RepoInspector.swift:265` | Files that the detection reads are not fetched, such as `.nvmrc`, `.python-version`, `.ruby-version` and `mise.toml`. So the versions in them are missing for a repository on a forge, but not for a folder | Fetches every file that its detection reads | Verified by reading |
| `Sources/kinhin/Commands/ToolchainsCommand.swift:254` | `toolchains prune` says that nothing was pruned when only images for projects were deleted | Leaves those images to the daemon, so the text is about downloads alone | Verified by reading |
| `Sources/kinhin/KinhinCLI.swift:128` | `keychain-verify` calls an empty Keychain "environment mode" | Says that no tokens are stored | Verified by reading |
| `Images/ToolchainAdd+Host.swift:36` | Running VMs with Linux count towards the two VMs that Apple allows with macOS | Counts only those with macOS | Verified by reading |
| `Images/ToolchainAdd+Host.swift:46-80` | Nothing notices that a bake replaces the image while a layer is added, so the newer image can be lost | Holds the lock of the image, and with Docker compares its id before the commit | Verified by reading |
| `Video/VideoFleet.swift:239,266,273` | `gh` runs in the folder of the command, not in that of the repository, so `--dir` can start and download the wrong one | Runs it in the folder of the repository | Verified by reading |
| `Video/VideoStarter.swift:19`, `Video/Music/VideoConfigEditor.swift:54` | The title goes into YAML without escapes in one place, and `quoted` leaves `\r` and control characters as they are | Escapes both | Verified by reading |
| `Video/Music/VideoMusicService.swift:186` | The lines to add by hand are YAML, also for a video whose file is JSON | Gives JSON for JSON | Verified by reading |
| `Video/VideoRunPlan.swift:53,88` | The container has no name, so nothing can remove it when the build is cancelled and the client dies first | Names it, and removes it | Verified by reading |
| `Cache/CleanupPlan.swift:78,148` | `cleanup --yes` deletes every VM whose name looks like one of kinhin, also while the fleet runs its jobs. Only a text says to stop it first | Refuses while a fleet runs, and wants a record of the instance | Verified by reading |
| `Cache/CleanupPlan.swift:89` | `cleanup --image` deletes the images that the config names, also one that the user made and kinhin cannot make again | Deletes only images that kinhin made or downloaded | Verified by reading |
| `Cache/CleanupPlan.swift:155` | `cleanup --cache` empties the folder of `toolchain_cache_path`, whatever else is in it | Removes only the parts whose names kinhin gives | Verified by reading |
| `Runtimes/ContainerManager.swift:136-167` | The app stops and deletes containers of running instances without the fleet, so the job dies and the runner stays on the forge | Refuses and names `delete_vm` | Verified by reading |
| `Runtimes/ContainerManager.swift:45` | A container of the user whose name begins with `kinhin` counts as a runner | Goes by the records | Verified by reading |

## `workflow run`

| Place | What goes wrong | What Rust does | How sure |
|---|---|---|---|
| `Workflow/LocalWorkflowRunner.swift:207` | When the shell of a step with `continue-on-error` cannot start, the failure of an earlier step is forgotten, and the job goes on as good | A failure stays | Verified by reading |
| `Workflow/LocalWorkflowRunner.swift:227` | Notices about `GITHUB_ENV` are added after the result of the step was made, so nobody sees them | Tells them as notices of the job, before the step ends | Verified by reading |
| `Workflow/LocalWorkflowRunner.swift:264`, `Workflow/ExpressionEvaluator.swift:29` | `RUNNER_OS`, `RUNNER_ARCH`, `runner.os` and `runner.arch` are always `macOS` and `arm64`, whatever the job runs on | Has those of the container | Verified by reading |
| `Workflow/LocalWorkflowRunner.swift:317` | The file of `GITHUB_PATH` is not emptied between the steps, so its entries are added again after each | Reads the whole file each time and replaces what it had | Verified by reading |
| `Workflow/WorkflowDocument.swift:109` | With `runs-on: {group: X, labels: Y}` the group is shown as `group`, not as `X` | Shows `X` | Verified by reading |
| `Sources/kinhin/Commands/PipelineCommand.swift:234` | `pipeline --job NAME --json`, and so the `pipeline` tool of `kinhin mcp` with `job`, prints every job, although its help says "Only this job's steps" | Prints only that job | Verified by reading |
| `Sources/kinhin/Commands/BenchCommand.swift:63` | A relative `--project` goes to the daemon as it is, which looks for it in its own working directory | Makes it a full path first | Verified by reading |
| `Benchmarks/BenchmarkRunner.swift:128-151` | The sweep before a run removes every `*-bench-*` guest. Two processes that measure at the same time, such as `kinhin bench` and the app's daemon, remove each other's | Lets one benchmark run at a time on the machine, by a lock on a file | Verified by reading |
| `Benchmarks/BenchmarkRunner.swift:199-206` | A plain `kinhin bench` wants room for a VM, 50 GB, also when Tart cannot run here | Counts VMs only when they can run | Verified by reading |
