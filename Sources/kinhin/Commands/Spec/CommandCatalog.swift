import Foundation
import KinhinKit

// The CLI's command table. Every command, subcommand, alias and flag the
// binary accepts is declared here; anything not declared is a usage error.
// Keep one `name:` / `aliases:` per line: scripts/skills-lint.sh reads the
// command vocabulary out of this file with grep.

enum CommandCatalog {
    // MARK: - Shared flags

    static let jsonFlag = FlagSpec.bool("--json", "Machine-readable output on stdout")
    static let quietFlag = FlagSpec.bool("--quiet", aliases: ["-q"], "Print nothing; the exit code is the answer")
    /// `sandbox install` and `setup`: the full check of the srt package and its libraries.
    static let verifyHelp =
        "Re-copy Node, ripgrep and the srt package and its libraries from where they are, and check them"
    static let yesFlag = FlagSpec.bool("--yes", "Carry it out (without it, only report what would happen)")

    /// `--github`, `--gitlab`, …: which forge's token a command targets.
    static func forgeFlags(_ summary: String = "Which forge's token (default: GitHub)") -> [FlagSpec] {
        ForgeID.allCases.map { FlagSpec.bool("--\($0.rawValue)", summary, group: "forge") }
    }

    static let accountFlag = FlagSpec.value("--account", "NAME", "Target a named account from the config")
    static let tokenStdinFlag = FlagSpec.bool(
        "--token-stdin", "Read the token from stdin (for scripts and password managers)")
    static let fromFileFlag = FlagSpec.value(
        "--from-file", "PATH", "Read the secret value from a file")
    /// Still accepted for old scripts; the token lands in shell history, so it is not advertised.
    static let tokenFlag = FlagSpec.value("--token", "TOKEN", "Pass the token as an argument", hidden: true)

    // MARK: - The table

    static func all(on host: HostOS = .current) -> [CommandSpec] {
        let noun = HostPlatform.noun(isMacOSHost: host == .macOS)
        let tokenPlace = KeychainTokenStore.place(os: host)
        let tokenItem = KeychainTokenStore.itemNoun(os: host)
        return [
            // MARK: setup
            CommandSpec(
                name: "config",
                command: .configInit,
                group: .setup,
                summary: "Create and validate the config file",
                flags: [.bool("--force", "Overwrite an existing config", hidden: true)],
                subcommands: [
                    CommandSpec(
                        name: "init",
                        command: .configInit,
                        summary: "Write a starter config file",
                        flags: [.bool("--force", "Overwrite an existing config")]),
                    CommandSpec(
                        name: "validate",
                        command: .configInit,
                        summary: "Check the config without starting anything",
                        positionals: "[FILE]",
                        flags: [jsonFlag],
                        details: [
                            "With FILE, validates that config instead of this \(noun)'s default file.",
                            "Exits 3 when the config is invalid.",
                        ]),
                    CommandSpec(
                        name: "reload",
                        command: .configInit,
                        summary: "Make the running daemon re-read the config",
                        flags: [.bool("--yes", "Reload without asking while the fleet is running")],
                        details: [
                            "Validates the file first (exit 3 when invalid, so a bad edit never reaches the daemon). "
                                + "Telemetry and routing changes apply in place; other changes rebuild the engine. "
                                + "Running jobs and instances go on.",
                            "Asks first while the fleet is running; without a terminal it needs --yes (exit 2).",
                            "Refuses a config that removes or moves an account, or drops a runtime, that still has "
                                + "instances. Exits 1 when no daemon is running.",
                        ]),
                    CommandSpec(
                        name: "migrate",
                        command: .configInit,
                        summary: "Translate removed config keys to the current schema",
                        flags: [.bool("--write", "Replace the config (the original is kept as config.yml.bak)")],
                        details: ["Handles repo:, gitea:, forgejo: and toolchains:. Output to stdout; notes to stderr."]
                    ),
                    CommandSpec(
                        name: "export",
                        command: .configInit,
                        summary: "Write the config for another machine (no tokens)",
                        positionals: "[FILE]",
                        flags: [.bool("--force", "Overwrite FILE if it exists")],
                        details: [
                            "To stdout without FILE (or with -). Tokens stay on this \(noun).",
                            "One step over SSH: kinhin config export | ssh other-host kinhin config import - --yes",
                        ]),
                    CommandSpec(
                        name: "import",
                        command: .configInit,
                        summary: "Use a config exported on another machine",
                        positionals: "FILE",
                        flags: [yesFlag],
                        details: [
                            "Validates FILE (- reads stdin). With no config yet it is written; an existing one is only "
                                + "replaced with --yes and kept as config.yaml.bak. Lists the tokens to store here."
                        ]),
                ],
                defaultSubcommand: "init",
                docs: "website/guide/config.md"),
            CommandSpec(
                name: "auth",
                command: .auth,
                group: .setup,
                summary: "Store, check and remove forge tokens and accounts",
                subcommands: [
                    CommandSpec(
                        name: "set",
                        command: .auth,
                        summary: "Store (or replace) a token in \(tokenPlace)",
                        flags: forgeFlags() + [accountFlag, tokenStdinFlag, tokenFlag],
                        details: [
                            "With no forge flag this is the GitHub PAT. Without --token-stdin the token is read from a "
                                + "hidden prompt, after a list of the permissions it needs."
                        ]),
                    CommandSpec(
                        name: "add",
                        command: .auth,
                        summary: "Add an account to the config",
                        positionals: "NAME",
                        flags: forgeFlags("Which forge the account is for (exactly one)") + [
                            .value("--scope", "S", "Org or owner/name (required); the forge decides the form"),
                            .value("--instance", "URL", "Server URL for self-hosted forges"),
                            tokenStdinFlag, tokenFlag,
                        ],
                        details: [
                            "Pick exactly one forge flag. Store the token afterwards with `kinhin auth set --account NAME`."
                        ],
                        usage: ["auth add NAME --FORGE --scope S [--instance URL] [--token-stdin]"]),
                    CommandSpec(
                        name: "list",
                        command: .auth,
                        summary: "List accounts and whether their tokens are stored",
                        flags: [jsonFlag]),
                    CommandSpec(
                        name: "remove",
                        command: .auth,
                        summary: "Remove an account and delete its token",
                        positionals: "NAME"),
                    CommandSpec(
                        name: "repair",
                        command: .auth,
                        summary: "Restore this build's access to the Keychain tokens",
                        flags: [],
                        details: [
                            "Run this after rebuilding an ad-hoc-signed app. macOS ties Keychain access to the binary's "
                                + "signature, so the rebuilt daemon cannot read the saved tokens until you approve it. Run "
                                + "`kinhin auth repair` in Terminal.app, click Always Allow at the prompt, then restart the "
                                + "daemon. The command reads every token (forge, alerts and telemetry, including items "
                                + "left under the old com.orchard.runner service) with the prompt "
                                + "allowed, then reads it again from a new process, because a one-time Allow is "
                                + "remembered only by the process that asked; a one-time Allow is reported as still "
                                + "blocked."
                        ]),
                    CommandSpec(
                        name: "status",
                        command: .auth,
                        summary: "Check that stored tokens exist and work",
                        flags: forgeFlags() + [accountFlag, jsonFlag, quietFlag],
                        details: [
                            "With --json: the static report for every forge (no network probe), or just the one "
                                + "account with --account. Exits 0 when every reported account has a token, 1 until then."
                        ]),
                    CommandSpec(
                        name: "clear",
                        command: .auth,
                        summary: "Remove a stored token",
                        flags: forgeFlags() + [accountFlag]),
                    CommandSpec(
                        name: "relay",
                        command: .auth,
                        summary: "Sign this Mac in to Kinhin Relay as a machine",
                        flags: [
                            .value("--server", "URL", "The Relay server (default: https://relay.kinhin.dev)"),
                            .value("--account", "NAME", "Name of the account to add (default: relay)"),
                            .bool("--no-browser", "Print the approval link without opening a browser"),
                        ],
                        details: [
                            "Opt-in. Shows a code and opens the browser to approve it, then enrolls this Mac and saves "
                                + "the account and its machine token. Run it again to sign in afresh."
                        ]),
                ],
                defaultSubcommand: "set",
                docs: "docs/forges.md"),
            CommandSpec(
                name: "doctor",
                command: .doctor,
                group: .setup,
                summary: "Check prerequisites and the computed capacity",
                flags: [
                    .bool("--json", "One merged machine-readable diagnostics document"),
                    .optionalValue("--bundle", "FILE", "Write a redacted support bundle to attach to a bug report"),
                    .bool("--check-tokens", "Verify every account's token against its forge (network)"),
                    quietFlag,
                ],
                details: [
                    "Offline by default: tokens are only checked as stored. --check-tokens probes each one.",
                    "Exits 0 when everything is ready, 1 when something needs attention.",
                ]),
            CommandSpec(
                name: "setup",
                command: .setupRepair,
                group: .setup,
                summary: "First-run checklist and prerequisite installers",
                subcommands: [
                    CommandSpec(
                        name: "status",
                        command: .setupStatus,
                        summary: "Show the first-run checklist",
                        flags: [jsonFlag, quietFlag],
                        details: ["Exits 0 when ready, 1 while something needs attention."]),
                    CommandSpec(
                        name: "repair",
                        command: .setupRepair,
                        summary: "Install a missing prerequisite",
                        subcommands: [
                            CommandSpec(
                                name: "host-agent",
                                command: .setupRepair,
                                summary: "Install the runner agents for host runs",
                                details: [
                                    "Host runs are unisolated, on this Mac. The GitLab, Buildkite, Azure Pipelines and "
                                        + "Bitbucket agents are added only when such an account is configured."
                                ]),
                            CommandSpec(
                                name: "docker",
                                command: .setupRepair,
                                summary: "Install Docker",
                                flags: [
                                    .value(
                                        "--method", "desktop|orbstack|colima",
                                        "How to install on a Mac (default: the first it supports)"),
                                    .bool("--yes", "On Linux, run the commands without asking"),
                                ],
                                details: [
                                    "On Ubuntu it shows the sudo commands and asks before running them. On other "
                                        + "distributions it links to Docker's instructions."
                                ]),
                            CommandSpec(
                                name: "container",
                                command: .setupRepair,
                                summary: "Install Apple container and its service",
                                details: ["Needs Apple silicon and macOS 26 or later."]),
                            CommandSpec(
                                name: "tart",
                                command: .setupRepair,
                                summary: "Install tart for macOS VMs"),
                            CommandSpec(
                                name: "softnet",
                                command: .setupRepair,
                                summary: "Install softnet, which keeps runner VMs off your local network",
                                details: [
                                    "Installs it with Homebrew, then asks for your password to let it run as root, "
                                        + "which Tart needs. Kinhin Relay jobs use it unless the local network is allowed."
                                ]),
                        ],
                        requiresSubcommand: true),
                ],
                requiresSubcommand: true),
            CommandSpec(
                name: "setup-status",
                command: .setupStatus,
                summary: "First-run checklist (same as `setup status`)",
                flags: [jsonFlag, quietFlag],
                hidden: true),
            CommandSpec(
                name: "runtimes",
                command: .runtimes,
                group: .setup,
                summary: "Pools, capacity, budget, health and routes",
                flags: [jsonFlag, .bool("--no-health", "Skip the runtime health probes")],
                subcommands: [
                    CommandSpec(
                        name: "route",
                        command: .runtimes,
                        summary: "Edit the repo and workflow routes",
                        subcommands: [
                            CommandSpec(
                                name: "add",
                                command: .runtimes,
                                summary: "Route a repo or workflow to a runtime",
                                positionals: "<pattern> <runtime>",
                                flags: [.bool("--consent", "Required for host (jobs run unisolated on this Mac)")],
                                details: [
                                    "<pattern> is a repo (owner/repo) or a workflow (owner/repo@Name); "
                                        + "<runtime> is tart, appleContainer, docker or host."
                                ]),
                            CommandSpec(
                                name: "remove",
                                command: .runtimes,
                                summary: "Delete a route",
                                positionals: "<pattern>"),
                        ],
                        details: ["A running daemon reloads route changes live."],
                        requiresSubcommand: true),
                    CommandSpec(
                        name: "size",
                        command: .runtimes,
                        summary: "Show or change the CPUs and memory of instances",
                        positionals: "[<runtime>]",
                        flags: [
                            .value("--pool", "<name>", "An Apple container pool"),
                            .value("--cpu", "<n>", "CPUs per instance"),
                            .value("--memory", "<GB>", "Memory per instance"),
                            jsonFlag,
                        ],
                        details: [
                            "<runtime> is tart, appleContainer or docker; without it, every size is listed.",
                            "Running instances keep their size; a running daemon applies it to new ones.",
                        ]),
                ],
                docs: "docs/runtimes.md"),

            // MARK: images and toolchains
            CommandSpec(
                name: "image",
                command: .imagePrepare,
                group: .images,
                summary: "Build and manage runner images",
                subcommands: [
                    CommandSpec(
                        name: "prepare",
                        command: .imagePrepare,
                        summary: "Build the runner base image (slow, once)",
                        flags: [
                            .value(
                                "--provision-script", "FILE",
                                "Run this script in the image after the agents install (VM, docker, container)"),
                            .value("--image", "NAME", "Build one named image from the config's images: list"),
                            .bool("--all", "Build image: and every images: entry (--container: every pool)"),
                            .value("--project", "OWNER/NAME", "Bake that repo's toolchains into a derived image now"),
                            .value("--ref", "REF", "Branch or tag whose .kinhin.yml --project reads"),
                            .bool("--container", "Build the Linux image for apple container"),
                            .value("--pool", "NAME", "With --container: build that container.pools: entry's image"),
                            .bool(
                                "--clean-builder",
                                "With --container: delete the container builder (and its cache) after"),
                            .bool("--docker", "Build the Linux image for Docker"),
                            .value(
                                "--platform", "P",
                                "Platform for --docker or --container, e.g. linux/amd64 (emulated; default: the config's)"
                            ),
                            .value("--container-image", "REF", "Base OCI image for --container"),
                            .value("--docker-image", "REF", "Base OCI image for --docker"),
                            .bool("--linux", "Create a Linux tart VM from scratch (needs --target)"),
                            .value("--target", "NAME", "Name of the image or VM to write"),
                            .value("--iso", "FILE", "arm64 install ISO to attach with --linux"),
                            .optionalValue("--from", "REF", "Start --linux from a pre-configured image (bare: menu)"),
                            .value("--runner-version", "V", "Pin the runner agent version"),
                            .value("--timeout", "DURATION", "Limit for each build step, e.g. 1h (default 15m to 30m)"),
                            .value("--source", "NAME", "VM to bake the agents into", hidden: true),
                        ],
                        details: [
                            "Bakes the runner agents plus your provision script into the base image once, using the "
                                + "shared host download cache. A Tart image takes its images: entry's provision_script, "
                                + "else tart.macos or tart.linux by the guest's OS.",
                            "An image's `toolchains:` are baked in too; per-repo sets are separate (see --project). "
                                + "Jobs can also install their own with `kinhin-toolchain install`.",
                        ],
                        docs: "docs/toolchains.md"),
                    CommandSpec(
                        name: "list",
                        aliases: ["ls"],
                        command: .imageList,
                        summary: "Show installed images, their size and who uses them",
                        flags: [
                            jsonFlag,
                            .value(
                                "--runtime", "tart|container|docker", "Only that runtime (repeatable)"),
                        ]),
                    CommandSpec(
                        name: "delete",
                        aliases: ["rm"],
                        command: .imageDelete,
                        summary: "Delete installed images by name",
                        positionals: "<name>…",
                        flags: [yesFlag],
                        details: ["Refuses images runners are using; stop the fleet first."]),
                    CommandSpec(
                        name: "prune",
                        command: .imagePrune,
                        summary: "Sweep stale records and delete unused local images",
                        flags: [yesFlag],
                        details: [
                            "Considers every local image of each runtime, not only the ones kinhin built.",
                            "Configured images, the base_image, images any container uses (kinhin's or not) and the images "
                                + "isolation: strict needs (the firewall images, Apple's init image) are never touched.",
                        ]),
                    CommandSpec(
                        name: "digest",
                        command: .imageDigest,
                        summary: "Print the digest a registry serves, to pin base_image",
                        positionals: "<registry>/<repo>:<tag>",
                        flags: [.value("--ref", "REF", "The image reference", hidden: true)]),
                    CommandSpec(
                        name: "update",
                        command: .imageUpdate,
                        summary: "Check images for a newer version, or rebuild them",
                        flags: [
                            .bool("--check", "Only report (the default)"),
                            .bool("--apply", "Rebuild each image that has a newer version"),
                            .value("--image", "NAME", "Only this image (works whatever its update mode)"),
                            .bool("--all", "Every image whose update mode is not off (the default)"),
                        ],
                        details: [
                            "Asks the registry for the digest each image's base_image tag serves now and compares it with "
                                + "the digest the image was baked from. An image baked before digests were recorded gets a "
                                + "baseline first and is not called out of date. Images pinned to a digest are never touched."
                        ]),
                    CommandSpec(
                        name: "rollback",
                        command: .imageRollback,
                        summary: "Rebuild an image from its previous digest",
                        flags: [
                            .value("--image", "NAME", "The image to roll back (default: the primary image)")
                        ],
                        details: [
                            "Needs the registry to still serve the earlier digest. The image is rebuilt, so this takes "
                                + "as long as any bake."
                        ]),
                ],
                defaultSubcommand: "prepare",
                docs: "docs/toolchains.md"),
            CommandSpec(
                name: "toolchains",
                command: .toolchains,
                group: .images,
                summary: "Toolchain catalog, project selections and cache state",
                flags: [
                    jsonFlag,
                    .value("--project", "OWNER/NAME", "Show what that repo's toolchains resolve to"),
                    .value("--ref", "REF", "Branch or tag whose .kinhin.yml --project reads"),
                ],
                subcommands: [
                    CommandSpec(
                        name: "add",
                        command: .toolchains,
                        summary: "Add tools to an image and its running instances, no rebake",
                        positionals: "<id[@version]>...",
                        flags: [
                            .value("--pool", "NAME", "An images: entry, a container.pools: entry, container or docker")
                        ],
                        details: [
                            "Writes toolchains: in config.yaml and installs on the running instances as the guest's own user.",
                            "Then adds them on top of the prepared image, so new instances have them without a rebake.",
                        ]),
                    CommandSpec(
                        name: "detect",
                        command: .toolchains,
                        summary: "Scan a checkout for the toolchains it needs",
                        positionals: "[path]",
                        flags: [
                            jsonFlag,
                            .bool("--write", "Save the result as .kinhin/config.yml"),
                            .bool("--force", "Overwrite an existing .kinhin/config.yml (or .kinhin.yml)"),
                        ]),
                    CommandSpec(
                        name: "inspect",
                        command: .toolchains,
                        summary: "Scan the repos the projects: config selects",
                        flags: [
                            jsonFlag,
                            .value("--project", "OWNER/NAME", "Show one repo's dependencies and recommendations"),
                            .value("--ref", "REF", "Read each repo at this branch or tag (default: its branch)"),
                        ],
                        details: [
                            "Lists the repos each account can see, keeps those a projects: entry selects, and reads",
                            "their file trees through the forge. Nothing is cloned or changed.",
                        ]),
                    CommandSpec(
                        name: "list-images",
                        command: .toolchains,
                        summary: "Derived per-project images: size and last used"),
                    CommandSpec(
                        name: "prune",
                        command: .toolchains,
                        summary: "Expire stale cache entries and unused derived images",
                        flags: [.bool("--dry-run", "Report without deleting")]),
                    CommandSpec(
                        name: "helper",
                        command: .toolchains,
                        summary: "Print the per-job kinhin-toolchain helper script",
                        flags: [.bool("--linux", "The Linux variant")]),
                ],
                docs: "docs/toolchains.md"),

            CommandSpec(
                name: "mobile",
                command: .mobile,
                group: .images,
                summary: "Set up fastlane store releases for a mobile app",
                subcommands: [
                    CommandSpec(
                        name: "init",
                        command: .mobile,
                        summary: "Add fastlane lanes and the CI release workflow",
                        positionals: "[DIR]",
                        flags: [
                            .value(
                                "--framework", "NAME",
                                "auto (default), ios, android, native, flutter, react-native, expo, capacitor, kmp or maui"
                            ),
                            .value(
                                "--ci", "SYSTEM",
                                "auto (default: the repository's), github, gitea, forgejo, gitlab, bitbucket, azure or buildkite"
                            ),
                            .bool("--force", "Overwrite files that already exist"),
                            .bool("--dry-run", "Print what would be written and write nothing"),
                        ],
                        docs: "docs/mobile-fastlane.md")
                ],
                docs: "docs/mobile-fastlane.md"),

            // MARK: running
            CommandSpec(
                name: "start",
                command: .start,
                group: .running,
                summary: "Start the daemon's fleet, or run one in this terminal",
                flags: [
                    .value(
                        "--relay", "URL",
                        "Connect to this Kinhin Relay first, signing in when needed (or set KINHIN_RELAY_URL)")
                ],
                details: [
                    "With a daemon running, starts its fleet and returns; `kinhin stop` stops it.",
                    "With no daemon, runs the fleet in this terminal until Ctrl-C.",
                    "Exits 4 when the fleet does not start.",
                ]),
            CommandSpec(
                name: "daemon",
                command: .daemon,
                group: .running,
                summary: "Run the headless daemon in this terminal",
                subcommands: [
                    CommandSpec(
                        name: "install",
                        command: .daemon,
                        summary: "Install and start a LaunchAgent daemon"),
                    CommandSpec(
                        name: "restart",
                        command: .daemon,
                        summary: "Restart the installed daemon, draining first",
                        flags: [
                            FlagSpec(names: ["--force"], summary: "Do not wait for instances that are still starting")
                        ]),
                    CommandSpec(
                        name: "uninstall",
                        command: .daemon,
                        summary: "Stop and remove the LaunchAgent"),
                ]),
            CommandSpec(
                name: "status",
                command: .status,
                group: .running,
                summary: "Show fleet status (attaches to the daemon)",
                flags: [jsonFlag, quietFlag],
                details: [
                    "Exits 0 when a daemon is running, 1 when it is not. --json adds daemon, paused and autoResume fields."
                ]),
            CommandSpec(
                name: "pause",
                command: .pause,
                group: .running,
                summary: "Hold the fleet: no new runners start",
                flags: [jsonFlag, quietFlag],
                details: ["Exits 1 when no daemon is running."]),
            CommandSpec(
                name: "resume",
                command: .resume,
                group: .running,
                summary: "Let a paused fleet scale again",
                flags: [jsonFlag, quietFlag],
                details: ["Exits 1 when no daemon is running."]),
            CommandSpec(
                name: "stop",
                command: .stop,
                group: .running,
                summary: "Stop the fleet (works on a daemon)",
                flags: [jsonFlag, quietFlag],
                details: ["Exits 1 when no daemon is running (there was nothing to stop)."]),
            CommandSpec(
                name: "logs",
                command: .logs,
                group: .running,
                summary: "Show recent log lines",
                flags: [.value("-n", "N", "How many lines (default 50)")]),
            CommandSpec(
                name: "watch",
                command: .watch,
                group: .running,
                summary: "Live status view (refreshes every 2s)"),
            CommandSpec(
                name: "pipeline",
                aliases: ["pipelines"],
                command: .pipeline,
                group: .running,
                summary: "Live jobs and steps of the VMs that are busy",
                positionals: "[VM]",
                flags: [
                    .value("--job", "NAME|ID", "Just that job"),
                    .value("--step", "N|NAME", "Print one step's output"),
                    .bool("--log", "Print the whole job's output"),
                    .bool("--follow", aliases: ["-f"], "Keep streaming output until it finishes"),
                    .bool("--watch", "Refresh the pipeline view"),
                    jsonFlag,
                ],
                details: ["Needs a running daemon. With no VM, every busy VM is shown."]),
            CommandSpec(
                name: "jobs",
                command: .jobs,
                group: .running,
                summary: "Running and queued jobs, and where each came from",
                flags: [
                    .bool("--running", "Only the running jobs"),
                    .bool("--queued", "Only the queued jobs"),
                    .value("--forge", "NAME", "Only jobs from this forge account"),
                    .bool("--watch", "Refresh every 2s"),
                    jsonFlag,
                ],
                details: [
                    "Queued jobs are listed first in, first out: the job the forge created first is #1.",
                    "`kinhin queue` is the same as --queued.",
                    "Exits 0 when a daemon answers, 1 when none is running.",
                ],
                docs: "docs/requeue-skip.md"),
            CommandSpec(
                name: "queue",
                command: .queue,
                group: .running,
                summary: "The queued jobs, oldest first, with their forge",
                flags: [
                    .value("--forge", "NAME", "Only jobs from this forge account"),
                    .bool("--watch", "Refresh every 2s"),
                    jsonFlag,
                ],
                subcommands: [
                    CommandSpec(
                        name: "next",
                        command: .queue,
                        summary: "Start the next VM for this job's runtime",
                        positionals: "ID",
                        flags: [
                            .value("--at", "N", "Its place among the pinned jobs (1 = first); also moves a pinned job")
                        ]
                    ),
                    CommandSpec(
                        name: "clear",
                        command: .queue,
                        summary: "Clear a run-next pin",
                        positionals: "ID"),
                ],
                hidden: true,
                details: [
                    "Same as `kinhin jobs --queued`. Exits 0 when a daemon answers, 1 when none is running.",
                    "`next ID` pins a queued job (ID is the id the list prints, or a unique prefix): that job's "
                        + "runtime gets priority for the next VM when it can take one, but the forge still decides which job a "
                        + "free runner takes. A pin lasts until the job leaves the queue or the daemon restarts. Pinned jobs are "
                        + "ordered: the first one's runtime gets priority, then the second's; `next ID --at N` places or moves a job.",
                ],
                docs: "docs/queue.md"),
            CommandSpec(
                name: "requeue",
                command: .requeue,
                group: .running,
                summary: "Re-queue the fleet's queued jobs on a forge",
                positionals: "<forge>",
                flags: [yesFlag],
                docs: "docs/requeue-skip.md"),
            CommandSpec(
                name: "skip",
                command: .skip,
                group: .running,
                summary: "Mark the fleet's queued jobs as skipped on a forge",
                positionals: "<forge>",
                flags: [yesFlag],
                docs: "docs/requeue-skip.md"),
            CommandSpec(
                name: "eta",
                command: .eta,
                group: .running,
                summary: "Shared ETA store status, clear and rebuild",
                flags: [jsonFlag, quietFlag],
                subcommands: [
                    CommandSpec(
                        name: "status",
                        command: .eta,
                        summary: "Show the ETA store status and queue-clear estimate",
                        flags: [jsonFlag, quietFlag]),
                    CommandSpec(
                        name: "clear",
                        command: .eta,
                        summary: "Clear the ETA store's history",
                        flags: [yesFlag, jsonFlag, quietFlag],
                        details: [
                            "Clears the finished-job timing store under Application Support/kinhin/eta.sqlite. Rebuild it with `kinhin eta rebuild`."
                        ]),
                    CommandSpec(
                        name: "rebuild",
                        command: .eta,
                        summary: "Rebuild the ETA store's history",
                        flags: [yesFlag, jsonFlag, quietFlag],
                        details: [
                            "Rebuilds the finished-job timing store from the engine's captured job traces. Use after a config change that enables ETA, or to grow the store beyond the engine's live traces."
                        ]),
                ],
                defaultSubcommand: "status",
                details: [
                    "The ETA store keeps finished-job timings in Application Support/kinhin/eta.sqlite (no credentials). "
                        + "`kinhin eta status` reports whether it is enabled, whether it has history, and a queue-clear estimate "
                        + "from the current queue depth, effective job capacity and the store's mean finished-job duration. "
                        + "`clear` and `rebuild` mutate the store; both need --yes unless the intent is to report only. "
                        + "The store is off by default; turn it on with `eta:` in config.yaml."
                ],
                docs: "website/guide/eta.md"),
            CommandSpec(
                name: "heal",
                command: .heal,
                group: .running,
                summary: "What the healing agent fixed, and what waits on you",
                flags: [jsonFlag, quietFlag],
                subcommands: [
                    CommandSpec(
                        name: "approve",
                        command: .heal,
                        summary: "Carry out a fix that waits for approval",
                        positionals: "ID"),
                    CommandSpec(
                        name: "dismiss",
                        command: .heal,
                        summary: "Close a pending or surfaced entry",
                        positionals: "ID"),
                ],
                details: [
                    "Safe fixes (a vanished warm VM, a full cache, a detached account) run on their own; destructive "
                        + "ones (pruning images, reinstalling a runtime) wait for heal approve. Exits 0 when nothing "
                        + "waits on you, 1 when something does or no daemon runs."
                ],
                docs: "docs/healing.md"),
            CommandSpec(
                name: "telemetry",
                command: .telemetry,
                group: .running,
                summary: "OpenTelemetry export: what runs and what fails",
                flags: [jsonFlag, quietFlag],
                details: [
                    "Asks the daemon, which owns the exporters. Never prints header values or URL credentials. Exits 0 when "
                        + "telemetry is off or healthy, 1 when exports are failing or the config enables telemetry but no daemon runs."
                ],
                docs: "docs/telemetry.md"),
            CommandSpec(
                name: "alerts",
                command: .alerts,
                group: .running,
                summary: "Outbound alerts: send a test, store a webhook token",
                subcommands: [
                    CommandSpec(
                        name: "test",
                        command: .alerts,
                        summary: "Send a test alert through the configured webhooks",
                        flags: [.value("--webhook", "NAME", "Only this webhook (default: every one)")]),
                    CommandSpec(
                        name: "set-token",
                        command: .alerts,
                        summary: "Store the webhook's bearer token in \(tokenPlace)",
                        positionals: "NAME",
                        flags: [tokenStdinFlag],
                        details: [
                            "NAME is a webhook's headers_keychain value. Without --token-stdin the token is read "
                                + "from a hidden prompt."
                        ]),
                ],
                details: [
                    "The daemon sends alerts while alerts.enabled is true. test works before that, ignores a webhook's "
                        + "events filter, and exits 3 when no webhook is configured (or --webhook names none) and 4 when "
                        + "an endpoint does not accept the message."
                ],
                docs: "docs/alerts.md"),
            CommandSpec(
                name: "relay",
                command: .relay,
                group: .running,
                summary: "Kinhin Relay machine settings (opt-in)",
                subcommands: [
                    CommandSpec(
                        name: "workspaces",
                        command: .relay,
                        summary: "Which workspaces this Mac takes Relay jobs from",
                        positionals: "[add|remove NAME]",
                        flags: [accountFlag, jsonFlag]),
                    CommandSpec(
                        name: "share",
                        command: .relay,
                        summary: "Who may send it jobs: only-me or anyone",
                        positionals: "[only-me|anyone]",
                        flags: [accountFlag]),
                    CommandSpec(
                        name: "settings",
                        command: .relay,
                        summary: "Show or change its Relay settings (caches, local network…)",
                        positionals: "[KEY VALUE]",
                        flags: [accountFlag, jsonFlag],
                        details: [
                            "Keys: sharing, workspaces (comma-separated ids), cache-gb, cache-total-gb, cache-days, "
                                + "docker-cache-gb, local-network (on|off)."
                        ]),
                    CommandSpec(
                        name: "jobs",
                        command: .relay,
                        summary: "A week of this Mac's Relay jobs, or one job's steps",
                        positionals: "[ID]",
                        flags: [
                            accountFlag, jsonFlag,
                            .value("--repo", "OWNER/NAME", "Only this repository's jobs"),
                            .value("--workflow", "NAME", "Only this workflow's jobs"),
                            .value("--result", "RESULT", "Only jobs with this result (success, failure, …)"),
                            .value("--limit", "N", "At most N jobs"),
                            .value("--before", "MS", "Jobs finished before this time (the next page)"),
                            .value("--since", "MS", "Jobs finished after this time"),
                        ]),
                    CommandSpec(
                        name: "feedback",
                        command: .relay,
                        summary: "Send feedback or a crash report to Kinhin Relay",
                        positionals: "MESSAGE",
                        flags: [
                            accountFlag,
                            .value("--category", "NAME", "bug, confusing, feature_request or other (default: other)"),
                        ]),
                    CommandSpec(
                        name: "cache",
                        command: .relay,
                        summary: "Show the Relay jobs' caches on this Mac, or clear them",
                        positionals: "[clear]",
                        details: [
                            "Each repo keeps a tool cache and, on Docker pools, a Docker cache; only default-branch jobs "
                                + "write them. Sizes and expiry are machine settings (kinhin relay settings)."
                        ]),
                ],
                details: [
                    "Needs a Kinhin Relay account (kinhin auth relay). With several, pick one with --account."
                ],
                docs: "docs/relay.md",
                requiresSubcommand: true),
            CommandSpec(
                name: "sandbox",
                command: .sandbox,
                group: .running,
                summary: "A separate macOS user for strict sandboxed tasks",
                subcommands: [
                    CommandSpec(
                        name: "setup",
                        command: .sandbox,
                        summary: "Install or update the sandbox users and tools (run with sudo)",
                        flags: [
                            .value("--users", "N", "How many tasks can run at once (default 2, at most 8)"),
                            .bool("--dry-run", "Print what it would do as root, and change nothing"),
                            .bool("--verify", verifyHelp),
                        ],
                        details: [
                            "Provisions Node, ripgrep and srt into a system-wide location the sandbox users can read, "
                                + "then creates the users. One command for the whole setup."
                        ]),
                    CommandSpec(
                        name: "install",
                        command: .sandbox,
                        summary: "Create or update the sandbox users (run with sudo)",
                        flags: [
                            .value("--users", "N", "How many tasks can run at once (default 2, at most 8)"),
                            .bool("--dry-run", "Print what it would do as root, and change nothing"),
                            .bool("--verify", verifyHelp),
                        ],
                        details: [
                            "Creates hidden users with no password, their own group, and a sudoers rule that lets you "
                                + "run a shell as them and as nobody else. --dry-run needs no sudo."
                        ]),
                    CommandSpec(
                        name: "uninstall",
                        command: .sandbox,
                        summary: "Remove what install created (run with sudo)",
                        flags: [.bool("--dry-run", "Print what it would do as root, and change nothing")]),
                    CommandSpec(
                        name: "status",
                        command: .sandbox,
                        summary: "Whether the sandbox users are usable",
                        flags: [jsonFlag, quietFlag]),
                    CommandSpec(
                        name: "allow-own-user",
                        command: .sandbox,
                        summary: "Let tasks run in the sandbox as your own user (run with sudo)",
                        details: [
                            "Off by default: a task sandboxed as your own user (isolation: shared) can read the "
                                + "variables of your other programs. The answer is kept in a file only root can write."
                        ]),
                    CommandSpec(
                        name: "refuse-own-user",
                        command: .sandbox,
                        summary: "Refuse tasks sandboxed as your own user again (run with sudo)"),
                ],
                details: [
                    "isolation: strict tasks with runtime: sandboxed run as these users, so they cannot read your "
                        + "processes, environment or home. Exits 1 from status when they are missing or broken."
                ],
                docs: "docs/isolation.md",
                requiresSubcommand: true),
            CommandSpec(
                name: "task",
                command: .task,
                group: .running,
                summary: "Scheduled and ad-hoc tasks: add, check, run, logs",
                subcommands: [
                    CommandSpec(
                        name: "add",
                        command: .task,
                        summary: "Add a task to the config",
                        positionals: "NAME",
                        flags: [
                            .value("--run", "COMMAND", "The command line or script to run (required)"),
                            .value("--cron", "EXPR", "Schedule as a cron expression, e.g. \"0 3 * * *\""),
                            .value(
                                "--timezone", "ZONE", "IANA time zone for --cron (default: this \(noun)'s)"),
                            .value("--every", "DURATION", "Schedule as an interval, e.g. 6h (instead of --cron)"),
                            .value("--isolation", "TIER", "strict (default), shared or none"),
                            .value("--runtime", "NAME", "tart, container, docker or sandboxed"),
                            .value("--image", "IMAGE", "The image to run in"),
                            .value("--profile", "NAME", "Sandbox profile: generic (default), node or xcode"),
                            .value("--timeout", "DURATION", "Stop a run after this long (default 1h)"),
                            .value("--retries", "N", "Extra attempts after a failed one"),
                            .value("--concurrency", "MODE", "forbid (default), queue or allow"),
                            .value("--missed", "MODE", "skip (default) or run-once"),
                            .value("--env", "NAME=VALUE", "An environment variable (repeatable)"),
                            .value(
                                "--secret", "NAME=ITEM",
                                "A secret file NAME from a \(tokenItem) (repeatable)"),
                            .value(
                                "--env-secret", "NAME=ITEM",
                                "A secret file NAME, also exported as $NAME (repeatable); needs isolation strict"
                            ),
                            .value("--network", "HOST", "A host the task may reach (repeatable)"),
                            .bool(
                                "--inspect-tls",
                                "Sandboxed tasks: decrypt HTTPS in the sandbox's proxy and refuse requests for another host"
                            ),
                            .value("--artifact", "PATH", "A file or glob to keep after the run (repeatable)"),
                            .bool("--no-notify", "Do not alert when a run fails or is missed"),
                            jsonFlag,
                        ],
                        details: [
                            "A task with neither --cron nor --every is ad hoc: it runs only on kinhin task run. "
                                + "The edit is validated like the whole config before it is written.",
                            "Each secret is an owner-only file the run reads: "
                                + "cat \"$KINHIN_SECRETS_DIR/NAME\". --env-secret also exports $NAME for the run and "
                                + "needs isolation strict; it is refused under isolation shared and isolation none.",
                        ]),
                    CommandSpec(
                        name: "analyze",
                        command: .task,
                        summary: "Suggest a task from a file or folder",
                        positionals: "PATH",
                        flags: [jsonFlag],
                        details: [
                            "Scans a folder's manifests, or reads a script's shebang, extension and commands, and prints "
                                + "the suggested tasks: entry on stdout, with the tools it found and its warnings on stderr. It writes "
                                + "nothing.",
                            "A \(HostPlatform.taskRunner(isMacOSHost: host == .macOS)) sees no folder of this \(noun): a script's text is inlined, and a folder without a git "
                                + "remote becomes an unisolated task on this \(noun).",
                        ]),
                    CommandSpec(
                        name: "check",
                        command: .task,
                        summary: "Run a task once and report the tools it needs",
                        positionals: "NAME|PATH",
                        flags: [
                            .value("--timeout", "DURATION", "Stop the check after this long (default 10m)"),
                            jsonFlag,
                        ],
                        details: [
                            "Runs on the task's own runner (VM, container, sandbox or this \(noun)) with a probe that looks "
                                + "for each tool it needs, then the task's script as written. It is a real run: side "
                                + "effects and all, with no retries.",
                            "Exit 0 when every tool was found and the run succeeded, 1 otherwise. PATH analyzes a file or "
                                + "folder first; the task is not added to the config.",
                        ]),
                    CommandSpec(
                        name: "list", command: .task, summary: "Tasks, their schedules and last runs", flags: [jsonFlag]
                    ),
                    CommandSpec(
                        name: "run",
                        command: .task,
                        summary: "Run a task now",
                        positionals: "NAME",
                        flags: [jsonFlag],
                        details: [
                            "With a daemon running, the request is queued and the daemon applies the task's concurrency "
                                + "policy. Without one, the task runs in this process and its output streams here."
                        ]),
                    CommandSpec(
                        name: "logs",
                        command: .task,
                        summary: "The log of a task's latest (or chosen) run",
                        positionals: "NAME",
                        flags: [
                            .value("--run", "ID", "A run id from task history (default: the latest)"),
                            .value("--tail", "N", "Only the last N lines"),
                            jsonFlag,
                        ]),
                    CommandSpec(
                        name: "history",
                        command: .task,
                        summary: "Recent runs of a task (or of every task)",
                        positionals: "[NAME]",
                        flags: [.value("--limit", "N", "How many runs (default 20)"), jsonFlag]),
                    CommandSpec(
                        name: "enable",
                        command: .task,
                        summary: "Resume a task's schedule",
                        positionals: "NAME",
                        flags: [jsonFlag]),
                    CommandSpec(
                        name: "disable",
                        command: .task,
                        summary: "Pause a task's schedule (keeps its history)",
                        positionals: "NAME",
                        flags: [jsonFlag]),
                    CommandSpec(
                        name: "set-secret",
                        command: .task,
                        summary: "Store a task secret in \(tokenPlace)",
                        positionals: "ITEM",
                        flags: [tokenStdinFlag, fromFileFlag],
                        details: [
                            "ITEM is the \(tokenItem) a task's secrets: entry names. The value is read from a hidden "
                                + "prompt, or from stdin with --token-stdin, or from a file with --from-file; it never goes on a command line.",
                            "A run gets the value as a file, $KINHIN_SECRETS_DIR/NAME, removed after the run. A secrets: "
                                + "entry with env: true in config.yaml also exports it as $NAME; that needs isolation strict.",
                        ]),
                    CommandSpec(
                        name: "secrets",
                        command: .task,
                        summary: "List, check, rotate or delete stored task secrets (names only)",
                        positionals: "list|delete ITEM|check ITEM|rotate ITEM",
                        flags: []),

                ],
                details: [
                    "The daemon runs scheduled tasks and keeps the last 50 runs of each, with their logs. Failed and "
                        + "missed runs go through the configured alert webhooks."
                ],
                requiresSubcommand: true),
            CommandSpec(
                name: "cleanup",
                command: .cleanup,
                group: .running,
                summary: "Reclaim disk: leftover VMs, the base image, the cache",
                flags: [
                    .bool("--vms", "Leftover runner VMs"),
                    .bool("--image", "The base image"),
                    .bool("--cache", "The toolchain cache"),
                    .bool("--all", "All of the above (the default)"),
                    yesFlag,
                    jsonFlag,
                ],
                details: ["Reports only unless --yes is given. Stop the fleet first. --json reports only."]),
            CommandSpec(
                name: "bench",
                command: .bench,
                group: .running,
                summary: "Benchmark runtimes, workloads and toolchains here",
                positionals: "[SUITE]…",
                flags: [
                    .bool(
                        "--quick", "Small payloads, 1 iteration (default); thorough: larger, 3, cold installs",
                        group: "intensity"),
                    .bool(
                        "--thorough", "Larger payloads, 3 iterations; toolchains time the cold install",
                        group: "intensity"),
                    .value("--iterations", "N", "Boot iterations (1 to 10)"),
                    .value("--runtime", "tart|appleContainer|docker|host|all", "Only these runtimes (comma-separated)"),
                    .value("--toolchains", "ID,…", "Scope the toolchains suite to these tools or stacks"),
                    .bool("--all-toolchains", "Run the toolchains suite over the whole catalog"),
                    .bool("--include-host", "Also benchmark the unisolated host runtime"),
                    .value("--network", "URL", "Time a shallow git clone of this https, ssh or git URL"),
                    .value("--project", "PATH", "Copy this checkout into the macOS guest and build it with Xcode"),
                    .bool("--keep", "Keep the host scratch directory for debugging"),
                    .bool("--force", "Do not wait for busy fleet VMs to finish"),
                    .bool("--yes", "Agree to pause a running fleet without asking"),
                    jsonFlag,
                ],
                details: [
                    "SUITE is boot, casual, xcode, large, toolchains or video. Bare `kinhin bench` runs the first four; the "
                        + "toolchains suite takes 15 to 30 minutes when thorough and the video suite builds a short video in a "
                        + "container runtime, so both are opt-in. A running fleet is paused while the benchmark runs (--yes "
                        + "agrees to that without a prompt). Bench VMs and containers are named kinhin-bench-* and are "
                        + "deleted afterwards, also when the run fails or is cancelled.",
                    "The JSON report is kept under Application Support/Kinhin/bench (the newest 20). Exits 1 when a "
                        + "suite or toolchain failed.",
                ],
                docs: "docs/benchmarks.md"),
            CommandSpec(
                name: "reset",
                command: .reset,
                group: .running,
                summary: "Reset config, the daemon install, or everything",
                flags: [
                    .value("--scope", "config|daemon|sandbox|all", "What to reset (asked interactively if omitted)"),
                    .bool("--yes", "Skip the confirmation prompts"),
                ],
                details: ["Asks twice. There is no undo."]),

            // MARK: workflows
            CommandSpec(
                name: "video",
                command: .video,
                group: .other,
                summary: "Make a narrated video of your product from a config",
                subcommands: [
                    CommandSpec(
                        name: "init",
                        command: .video,
                        summary: "Create a starter video in .kinhin/videos/",
                        positionals: "[name]",
                        flags: [
                            .value("--dir", "PATH", "The repository (default: the current directory)"),
                            .bool("--workflow", "Also write the CI pipeline that builds it on a kinhin runner"),
                            .value(
                                "--ci", "SYSTEM",
                                "auto (default: the repository's), github, gitea, forgejo, gitlab, bitbucket, azure or buildkite"
                            ),
                            .value(
                                "--runs-on", "LABELS",
                                "Runner labels for that pipeline (default: a self-hosted Linux runner, e.g. self-hosted,linux)"
                            ),
                            .value("--image", "REF", "The video image the workflow runs"),
                        ],
                        details: [
                            "With --workflow and no name, only the pipeline is written. Nothing is overwritten. "
                                + "GitHub's goes to .github/workflows/kinhin-video.yml, for --on-fleet; the other systems' are "
                                + "started by hand."
                        ]),
                    CommandSpec(
                        name: "list",
                        command: .video,
                        summary: "List the videos in .kinhin/videos/",
                        flags: [
                            .value("--dir", "PATH", "The repository (default: the current directory)"),
                            jsonFlag,
                        ]),
                    CommandSpec(
                        name: "build",
                        command: .video,
                        summary: "Build a video from its config",
                        positionals: "[name]",
                        flags: [
                            .value("--dir", "PATH", "The repository (default: the current directory)"),
                            .value("--theme", "NAME", "paper, clean, midnight, blueprint, chalk or your own"),
                            .value("--format", "RATIO", "16:9, 9:16, 4:5 or 1:1"),
                            .value("--captions", "on|off|all", "Burn captions into the picture"),
                            .value("--caption-style", "STYLE", "outline, box, shadow, bold, minimal or karaoke"),
                            .value("--music", "TRACK", "A catalog track, a file in the repository, or off"),
                            .bool("--fast", "A preview: quicker encode, no WebM"),
                            .value(
                                "--scene", "IDS", "Build only these scenes (comma-separated ids) as a quick preview"),
                            .bool("--watch", "Rebuild whenever the video's files change (Ctrl-C to stop)"),
                            .value(
                                "--quality", "draft|standard|high", "Encode quality (draft is --fast; high is slower)"),
                            .value("--fps", "24|30|60", "Frames per second (default 30)"),
                            .value("--runtime", "container|docker", "Which container runtime builds it"),
                            .value("--image", "REF", "Use this video image instead of the released one"),
                            .bool("--on-fleet", "Build on a runner via the repository's GitHub workflow (uses gh)"),
                            .value("--ref", "BRANCH", "Branch to run the workflow on (default: the current one)"),
                            .value("--ci", "SYSTEM", "With --on-fleet: the repository's CI system (default: detected)"),
                        ],
                        details: [
                            "Builds in a container with the video suite from a published image (pulled on first use), "
                                + "so there is nothing to copy into your repository. The repository is mounted read-only; "
                                + "the video and the render cache land in .kinhin/videos/out and .kinhin/videos/.cache. "
                                + "With one video in the folder the name may be left out."
                        ]),
                    CommandSpec(
                        name: "validate",
                        command: .video,
                        summary: "Check a video's config without rendering it",
                        positionals: "[name]",
                        flags: [
                            .value("--dir", "PATH", "The repository (default: the current directory)"),
                            .bool("--all", "Check every video in the repository"),
                            .value("--runtime", "container|docker", "Which container runtime runs the check"),
                            .value("--image", "REF", "Use this video image instead of the released one"),
                        ],
                        details: [
                            "Runs the build's own checks (the config, theme, captions, music, text limits and claims) and "
                                + "that each device or terminal scene's clip is in its adapter. It renders nothing, so it is "
                                + "quick once the image is there. Exit 3 when a video has a problem."
                        ]),
                    CommandSpec(
                        name: "theme",
                        command: .video,
                        summary: "List themes or start one of your own",
                        subcommands: [
                            CommandSpec(
                                name: "list",
                                command: .video,
                                summary: "List the built-in themes and yours",
                                flags: [
                                    .value("--dir", "PATH", "The repository (default: the current directory)"),
                                    jsonFlag,
                                ]),
                            CommandSpec(
                                name: "new",
                                command: .video,
                                summary: "Write a starter theme file",
                                positionals: "<name>",
                                flags: [
                                    .value("--dir", "PATH", "The repository (default: the current directory)"),
                                    .value("--from", "THEME", "Built-in theme to start from (default: paper)"),
                                ],
                                details: [
                                    "Writes .kinhin/videos/themes/<name>.yml: it extends the built-in theme and lists the values most "
                                        + "people change, commented out with that theme's own values. Never overwrites."
                                ]),
                        ],
                        requiresSubcommand: true),
                    CommandSpec(
                        name: "record",
                        command: .video,
                        summary: "Record one app window as a clip, no pointer",
                        positionals: "<app or title>",
                        flags: [
                            .value("--window", "ID", "Record this window id instead (see --list-windows)"),
                            .value("--seconds", "N", "How long to record (default 10, at most 600)"),
                            .value(
                                "--out", "PATH",
                                "Where to write the .mov (default: the app's name in the current folder)"),
                            .value(
                                "--pointer", "PATH",
                                "Also write where the pointer was and where it clicked, as JSON, for a video's autoZoom"
                            ),
                            .bool("--list-windows", "List the windows that can be recorded, with their ids"),
                            jsonFlag,
                        ],
                        details: [
                            "Captures only that window's pixels, so the pointer and the windows over it stay out of the clip. "
                                + "The first run asks for Screen Recording permission for the app that runs kinhin (Terminal, iTerm or "
                                + "kinhin); allow it in System Settings and run the command again. Docs: video-adapters.md#recording-clips."
                        ]),
                    CommandSpec(
                        name: "music",
                        command: .video,
                        summary: "Find music and add it to a video",
                        subcommands: [
                            CommandSpec(
                                name: "search",
                                command: .video,
                                summary: "Search openly licensed music",
                                positionals: "<words>",
                                flags: [
                                    .value("--limit", "N", "How many results (default 10, at most 50)"),
                                    .value(
                                        "--min-seconds", "N",
                                        "Shortest result (default 20; shorter ones are mostly sound effects)"),
                                    .value("--max-seconds", "N", "Longest result"),
                                    .value(
                                        "--license", "cc0|cc-by",
                                        "cc0 (default: CC0 and public domain) or cc-by (also CC BY, with credit)"),
                                    jsonFlag,
                                ],
                                details: [
                                    "Searches Openverse (Freesound, Wikimedia Commons and others) and the tracks built into the video image. "
                                        + "No account is needed (200 searches a day). The results are numbered for `add` and `preview`. "
                                        + "Licenses are as declared by each source; you are responsible for how you use a track."
                                ]),
                            CommandSpec(
                                name: "preview",
                                command: .video,
                                summary: "Listen to a search result",
                                positionals: "<number|id>"),
                            CommandSpec(
                                name: "add",
                                command: .video,
                                summary: "Download a track into the repository and use it",
                                positionals: "<number|id|name>",
                                flags: [
                                    .value("--dir", "PATH", "The repository (default: the current directory)"),
                                    .value("--video", "NAME", "The video to edit (default: the only one)"),
                                    .value("--volume", "V", "Music volume, 0 to 1.5 (default 0.35)"),
                                    .value(
                                        "--license", "cc0|cc-by",
                                        "Allow CC BY tracks too; the credit line is added to the config"),
                                    .bool("--no-config", "Only download it and print the music: block"),
                                ],
                                details: [
                                    "Saves the audio to .kinhin/videos/music/ with a .json file recording its source and license, then sets "
                                        + "music: in the video's YAML config, keeping the rest of the file as it is. A built-in track is "
                                        + "named in the config and downloads nothing."
                                ]),
                            CommandSpec(
                                name: "list",
                                command: .video,
                                summary: "Show the music each video uses",
                                flags: [
                                    .value("--dir", "PATH", "The repository (default: the current directory)"),
                                    jsonFlag,
                                ]),
                        ],
                        requiresSubcommand: true),
                ],
                defaultSubcommand: "build",
                details: [
                    "A video is one YAML or JSON file in .kinhin/videos/: scenes, a voice-over, music, captions, a theme."
                ],
                docs: "docs/videos-for-your-project.md"),
            CommandSpec(
                name: "workflow",
                command: .workflow,
                group: .workflows,
                summary: "Run or route GitHub Actions workflows",
                subcommands: [
                    CommandSpec(
                        name: "test",
                        command: .workflow,
                        summary: "Run a workflow locally on this \(noun) (host execution)",
                        positionals: "[FILE]",
                        flags: [
                            .value("--job", "NAME", "Run one job (its needs are not run)"),
                            .bool("--list", "Print the jobs and exit"),
                            .bool("--lenient", "Exit 0 on a partial result (skipped unsupported work)"),
                            jsonFlag,
                        ],
                        details: [
                            "No VM, token or config: the YAML is parsed and jobs run sequentially in `needs` order, "
                                + "each script step through bash directly on this \(noun) (not isolated). FILE defaults to "
                                + "the only workflow in .github/workflows.",
                            "Matrix jobs, other `uses:` actions and unsupported `if:` conditions are skipped and make "
                                + "the result partial: exit 1 unless --lenient. A failed job always exits 1.",
                        ],
                        docs: "docs/workflow-testing.md"),
                    CommandSpec(
                        name: "route",
                        command: .workflow,
                        summary: "Route a workflow's jobs to a runtime",
                        positionals: "<FILE|name> <runtime>",
                        flags: [
                            .value("--job", "NAME", "Route one job instead of every job"),
                            .value("--pool", "NAME", "With appleContainer: route to one container.pools: entry"),
                            .bool("--dry-run", "Print what would change; write nothing"),
                            jsonFlag,
                            .bool("--consent", "Required for host (jobs run unisolated on this Mac)"),
                        ],
                        details: [
                            "<runtime> is tart, appleContainer, docker or host. Edits the workflow's runs-on: labels "
                                + "(comment-preserving; ${{ }} and mapping forms are refused) and, when precedence "
                                + "needs it, adds an owner/repo@Workflow route to the config.",
                            "With container.pools:, --pool NAME adds that pool's kinhin-container-NAME label; without "
                                + "it the job lands in the pool its labels select.",
                        ],
                        docs: "docs/runtimes.md"),
                ],
                requiresSubcommand: true),

            // MARK: other
            CommandSpec(
                name: "support",
                aliases: ["sponsor"],
                command: .support,
                group: .other,
                summary: "Show ways to donate or sponsor kinhin"),
            CommandSpec(
                name: "issue",
                command: .issue,
                group: .other,
                summary: "Submit an issue on GitHub",
                flags: [
                    .bool("--print", "Print the URL instead of opening a browser"),
                    .bool("--json", "Print the URL as JSON"),
                ],
                details: [
                    "Opens GitHub's issue chooser (bug report, feature request, forge report). "
                        + "Attach `kinhin doctor --bundle FILE` to a bug report."
                ]),
            CommandSpec(
                name: "mcp",
                command: .mcp,
                group: .other,
                summary: "Serve MCP over stdio for AI agents",
                details: [
                    "Exposes status, doctor, setup status, auth status, runtimes, pipeline, logs and "
                        + "pause/resume/stop as JSON tools. stdout carries the protocol only; reset, "
                        + "`cleanup --yes` and token entry are never exposed."
                ]),
            CommandSpec(
                name: "update",
                command: .update,
                group: .other,
                summary: "Update kinhin itself to the latest release",
                flags: [
                    .bool("--check", "Only report whether another release is available"),
                    .bool("--force", "Skip the restart wait and the running-app check"),
                    .value("--version", "vX", "Move to that release, older or newer"),
                ],
                details: [
                    "Updates the way this copy was installed: brew and npm installs are handed to brew or npm, others run "
                        + "the release's signed install script. An installed daemon is then restarted. Exits 1 when "
                        + "--check finds another release, or for a copy kinhin cannot update. Images: image update."
                ],
                docs: "docs/install.md"),
            CommandSpec(
                name: "version",
                aliases: ["--version", "-v"],
                command: .version,
                group: .other,
                summary: "Print the version"),
            CommandSpec(
                name: "keychain-verify",
                aliases: ["--keychain-verify"],
                command: .keychainVerify,
                group: .other,
                summary: "Verify Keychain access in a fresh process",
                hidden: true),
            CommandSpec(
                name: "help",
                aliases: ["--help", "-h"],
                command: .help,
                group: .other,
                summary: "Show this help, or `help <command>` for one command",
                positionals: "[command]"),
        ]
    }

    // MARK: - Lookup

    /// The top-level spec a token names (a name or alias), if any.
    static func topLevel(_ token: String) -> CommandSpec? {
        all().first { $0.matches(token) }
    }
}
