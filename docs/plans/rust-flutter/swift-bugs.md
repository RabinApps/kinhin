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
| `Images/RunnerVersions.swift:73` | GitHub's runner is fixed to 2.325.0 where the newest version cannot be read, and always in a Tart VM of a scale set whose image has no runner. GitHub no longer registers versions below 2.329.0 | Its version for the first case is 2.339.1; a VM of a scale set downloads the newest | Verified by reading; not tried against GitHub |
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
| `Forges/Gitlab/GitLabClient.swift:134` | Only `pending` and `running` jobs are read. From GitLab 17 on, a cancelled job is `canceling` while its `after_script` runs, so its runner looks idle and its container can be deleted. The job then stays `canceling` | Counts `canceling` as running, from GitLab 17 on | Seen in Rust on GitLab 19.7.0 before the fix; the Swift side verified by reading |
| `Forges/Gitlab/GitLabDescriptor.swift:129` | `releases/permalink/latest` is the release that was published last. When fixes for older versions come out on the same day, that is an older version (19.5.6 instead of 19.7.0 on 2026-12-16) | Reads the list and takes the highest finished version | The feed was read on 2026-12-26; the Swift side verified by reading |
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
| `Config/ConfigMigrator.swift:213`, `:239` | An old key in quotes, in braces or merged is reported as moved, although nothing was changed | Leaves it with a warning | Verified by reading |
| `Config/ConfigMigrator.swift:142` | Comments inside a replaced block, and keys there that kinhin does not know, are lost without a word | Keeps the comments, and names those keys | Verified by reading |
| `Config/ConfigMigrator.swift:157-159` | An empty `toolchains.cache:` is "dropped: toolchain_cache: already exists", also when there is none | Removes it without that warning | Verified by reading |
| `Sources/kinhin/Commands/ConfigCommands.swift:42` | `config migrate` says that the config "already uses the current schema" right after a warning that an old key was left in place | Says "nothing was migrated" | Verified by reading |
| `Sources/kinhin/Commands/ConfigCommands.swift:53` | `config migrate --write` writes with `String.write(to:atomically:)`, and first removes the backup of the last time | Writes both as private files, each in one step | Verified by reading |
| `Sources/kinhin/Commands/ImageCommand.swift:344`, `Images/ImagePreparer.swift:39` | `image prepare --runner-version` does nothing: nobody reads the option. [runtimes.md](../../runtimes.md) says that it pins the runner agents | Does not have it | Verified by reading |
| `Sources/kinhin/Commands/BenchCommand.swift:63` | A relative `--project` goes to the daemon as it is, which looks for it in its own working directory | Makes it a full path first | Verified by reading |
| `Benchmarks/BenchmarkRunner.swift:128-151` | The sweep before a run removes every `*-bench-*` guest. Two processes that measure at the same time, such as `kinhin bench` and the app's daemon, remove each other's | Lets one benchmark run at a time on the machine, by a lock on a file | Verified by reading |
| `Benchmarks/BenchmarkRunner.swift:199-206` | A plain `kinhin bench` wants room for a VM, 50 GB, also when Tart cannot run here | Counts VMs only when they can run | Verified by reading |

## `workflow route` and `mobile init`

| Place | What goes wrong | What Rust does | How sure |
|---|---|---|---|
| `Workflow/WorkflowRouteEditor.swift:166-187` | `workflow route` looks for `jobs:` and for jobs at exactly two spaces. A file with the line ends of Windows, other indentation, braces or a comment after `jobs:` ends in "could not locate job" | Looks at the YAML | Verified by reading |
| `Workflow/WorkflowRouteEditor.swift:107` | For `tart` it removes every label that begins with `kinhin-`, also one of the user, and can write `runs-on: []` | Removes only the markers of kinhin, and never leaves an empty list | Verified by reading |
| `Runtimes/RuntimeRouting.swift:345` | Only the labels of the default image or pool count, so `workflow route` drops those that lead to another one, such as `gpu` | Keeps the labels of the pool that has most of them | Verified by reading |
| `Sources/kinhin/Commands/WorkflowRoute/WorkflowRouteCommand+Routes.swift:84-91` | With a `runtimes:` section, `workflow route FILE host --consent` writes only the label `kinhin-host`. The machine itself takes jobs only with a route, so they wait for ever | Adds the route | Verified by reading |
| `Sources/kinhin/Commands/WorkflowRoute/WorkflowRouteCommand+Routes.swift:28,80` | Routes are compared by their case, but the router does not look at it, so one can be written twice with different runtimes | Compares as the router does | Verified by reading |
| `Sources/kinhin/Commands/WorkflowRoute/WorkflowRouteCommand+Routes.swift:28-63` | `--job` with a route moves every job of the workflow, also to the machine itself, without a word | Does the same and says so | Verified by reading |
| `Sources/kinhin/Commands/WorkflowRoute/WorkflowRouteCommand.swift:150` | With `--json` a line follows the document on standard output, so it is no JSON | Has only the document there | Verified by reading |
| `Sources/kinhin/Commands/WorkflowRoute/WorkflowRouteCommand.swift:52` | The route is always for the scope of the first account, whatever repository the file is in | The same | Verified by reading |
| `Mobile/MobileScaffold.swift:455` | A Gemfile with the line ends of Windows counts as one line, so fastlane is not seen there and is added again | Sees it | Verified by reading |
| `Mobile/MobileScaffold.swift:85-91` | A link out of the repository is only found when its file is written, so a part of the files is there already | Looks at all paths first | Verified by reading |
| `Workflow/WorkflowDocument.swift` | A workflow without `name:` gets a route with the name of its file. GitHub may call it by its path, and then the route never fits | The same | Unverified: needs a job of such a workflow |
