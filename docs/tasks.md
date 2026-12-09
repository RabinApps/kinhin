# Scheduled and ad-hoc tasks

Run cron jobs and one-off commands on your Mac, each in its own fresh, isolated instance, the same way kinhin runs a CI job.

[← Back to README](../README.md) · [Isolation](isolation.md) · [Why kinhin](why.md)

> **Planned, not shipped.** Tasks are under development and not in any release yet. This page is the design the
> implementation is being built against, so key names, flags and defaults can still change. Until the feature lands,
> nothing here works in a `kinhin` build. Everything that depends on it is marked `pending` in the page source.
> What runs today is [CI jobs from your forge](forges.md).
> <!-- pending: tasks-module (config keys, CLI, scheduler) -->

## What a task is

A task is a command that kinhin runs for you, with no forge in the loop. It can run on a schedule (a cron job) or when you
ask for it (an ad-hoc task, such as a script or an agent run). Each run is one instance from the same runtime layer as a
CI job: a fresh [Tart](runtimes.md) VM, container or sandboxed process, deleted when the run ends. How strong the
boundary is depends on the `isolation` setting, see [Isolation](isolation.md).

| Source | Triggered by | Status |
| ------ | ------------ | ------ |
| CI job | A queued job on a [forge](forges.md) | Shipped |
| Scheduled task | A cron expression or `every:` interval in `config.yaml` | Planned <!-- pending: tasks-module --> |
| Ad-hoc task | `kinhin task run` | Planned <!-- pending: tasks-module --> |

kinhin runs the scheduler inside the daemon, so there is no launchd job per task. Tasks need the daemon running
(`kinhin daemon install` keeps it up across reboots).
<!-- pending: tasks-module (scheduler inside the daemon) -->

## Defining a task

Tasks live under a top-level `tasks:` list in `config.yaml`. `kinhin config validate` checks them like the rest of the file.
<!-- pending: tasks-module (config keys below are the planned set) -->

```yaml
tasks:
  - name: nightly-backup
    run: ./scripts/backup.sh
    schedule:
      cron: "30 2 * * *"
      timezone: Europe/Berlin
    runtime: tart
    isolation: strict
    timeout: 30m
    retries: 2
    concurrency: forbid
    missed: run-once
    env:
      REGION: eu
    secrets:
      - BACKUP_TOKEN          # read from the Keychain, never passed as an argument
    network:
      allow: [api.example.com]
    artifacts: [out/backup.log]
    notify: true
```

| Key | Meaning | Default |
| --- | ------- | ------- |
| `name` | Unique name. Used by every `kinhin task` command. | required |
| `run` | The command or a script path. | required |
| `schedule` | `cron:` (five-field expression) with an optional IANA `timezone:`, or `every: 6h`. Leave it out for an ad-hoc task you start by hand. | none |
| `runtime` | `tart`, `container`, `docker` or `sandboxed`. | the route's runtime |
| `image` | Base image for the instance. | the runtime's default |
| `isolation` | `strict`, `shared` or `none`; see [Isolation](isolation.md). | `strict` |
| `timeout` | Kill the run after this long. | to be decided |
| `retries` | Re-run a failed run this many times. | `0` |
| `concurrency` | `forbid` skips a run that would overlap the previous one, `queue` waits for it, `allow` runs both. | `forbid` |
| `missed` | What to do about a run that came due while the Mac was asleep or kinhin was stopped: `skip` or `run-once`. | `skip` |
| `env` / `secrets` | Plain variables, and names of Keychain secrets. Secrets never travel on the command line. | none |
| `network` | An allow-list of hosts the task may reach. | to be decided |
| `artifacts` | Paths copied out of the instance before it is deleted. | none |
| `notify` | Raise an [alert](alerts.md) when a run fails or is missed. | `false` |

The defaults in the last column are the intended ones and are not final. Defer to `kinhin config validate` and the
generated [CLI reference](https://kinhin.dev/cli/commands) once the feature ships.
<!-- pending: tasks-module (final defaults: isolation, timeout, network) -->

## Running and watching tasks

```bash
kinhin task list                     # every task, its schedule, next run and last result
kinhin task run nightly-backup       # run now, outside the schedule
kinhin task logs nightly-backup      # output of the latest run
kinhin task history nightly-backup   # past runs with result and duration
kinhin task disable nightly-backup   # keep it in the config but stop scheduling it
kinhin task enable nightly-backup
```

`kinhin task add` writes a new entry to `config.yaml` for you. Output of each run is kept in a size-bounded log store, and
`kinhin doctor` reports tasks whose isolation is `none` or `shared`.
<!-- pending: task-cli (kinhin task add|list|run|logs|enable|disable|history, doctor coverage) -->

## When a run is missed

A Mac sleeps, restarts and gets updated. kinhin stores each task's last and next run, so after a gap it can tell what it
missed. `missed: skip` ignores it and waits for the next slot. `missed: run-once` runs it one time when kinhin is back,
however many slots passed. This is different from launchd's `StartCalendarInterval`, which coalesces a run missed during
sleep and starts it on wake (see `man launchd.plist`); kinhin makes
the choice yours.
<!-- pending: tasks-module (missed policy, persisted history) -->

## Examples

**A nightly job that must not touch your files.** `isolation: strict` runs it in a fresh Tart VM, so a bug in the script
cannot reach your home folder or Keychain:

```yaml
tasks:
  - name: nightly-report
    run: ./report.sh
    schedule: { every: 24h }
    isolation: strict
    runtime: tart
```

**An ad-hoc agent task.** Run a script once, in a sandbox, with only its worktree writable:

```bash
kinhin task run --isolation sandboxed -- ./scripts/agent-task.sh
```

<!-- pending: tasks-module, sandbox-tier (the --isolation flag on task run and the sandboxed runtime) -->

## What tasks do not do

- **No dependencies between tasks.** There are no DAGs or "run after" rules.
- **One Mac.** Tasks run on the Mac that runs the daemon, with no scheduling across machines.
- **Not a replacement for your CI.** CI jobs still come from your forge; see [Why kinhin](why.md).

See also: [Isolation](isolation.md) for what each tier does and does not protect, [Alerts](alerts.md) for failure
notifications, and [Security](security.md) for the current known limits.
