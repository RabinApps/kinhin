# Per-job VM and container resources

A workflow asks for the CPUs and memory its job needs, and kinhin starts a VM or container of that size for it.
Status: built in Swift (from `develop`) and Rust (from `feat/rust-rewrite`), behind `job_resources.enabled`.

## What a workflow writes

```yaml
jobs:
  build:
    runs-on: [self-hosted, macos, arm64, kinhin-cpu-8, kinhin-memory-16gb]
```

| Label                 | Meaning                              |
| --------------------- | ------------------------------------ |
| `kinhin-cpu-<n>`      | `n` CPUs, a whole number from 1      |
| `kinhin-memory-<n>gb` | `n` GB of memory, a whole number from 1 |

Either one can stand alone; the other value is the configured size of the target. A job with neither runs exactly as
before.

**Why labels.** Labels are the one thing every forge tells kinhin about a queued job. A key in the workflow file would
have to be fetched and evaluated (matrices, reusable workflows, expressions) for each job, and a forge hands a job only
to a runner that carries every label it asks for, so the label also makes sure that the job lands on the instance that
was sized for it. Steps cannot have their own size: a job runs in one VM or container.

**Why not only named sizes.** `placement.sizes` already names sizes, but it picks among targets that are configured at
least that large. It does not resize anything. The two work together: `runs-on: [kinhin-linux, kinhin-cpu-8]` lets
placement pick the target and gives that instance 8 CPUs.

## Config

```yaml
job_resources:
  enabled: true       # default false
  max_cpus: 8         # most one job may ask for; default: what the runtime may use
  max_memory_gb: 32
```

It is off by default: whoever can edit a workflow (on some forges, a fork's pull request) can otherwise claim the whole
runtime share. Off means that nothing changes, including for a pool whose own labels happen to look like these. On, the
loader refuses labels and `placement.sizes` names that would collide.

## Data model

| Type                  | Holds                                                                                         |
| --------------------- | --------------------------------------------------------------------------------------------- |
| `JobResources`        | What was asked: optional `cpus`, optional `memoryGB`. Gives back its labels.                    |
| `ForgeJob.resources`  | The request, or why its labels are not one. The size labels are taken out of the job's labels, so routing, images, pools and placement see the job as if it had none. |
| `JobSizing`           | What each runtime may give, and the checks below.                                               |
| `ScalePlan.SizedJob`  | A valid request with its account, target, full size, queue date and pin.                        |
| `VMRecord.requested`  | The request an instance was started for. Persisted, so a restart registers the same labels and keeps the size. The existing `cpus` and `memoryGB` hold the full size. Optional: old records and old clients are unaffected. |
| `RepoRoute.size`      | The size a runtime applies instead of its configured one.                                     |

## Flow

1. **Read.** Each forge's queued jobs are parsed. Bitbucket (`kinhin.cpu.8`), Azure (`kinhin_cpu_8`) and Buildkite
   (`kinhin-cpu=8`) spell the labels their own way, translated in their adapters.
2. **Route and place** as today, without the size labels.
3. **Validate** against the target (next section). An invalid job is listed in the queue with the reason and starts
   nothing.
4. **Plan** (below), one instance per sized job.
5. **Start.** The record is stamped with the request and size, and the runtime applies it. The runner registers with the
   target's labels plus the size labels, and is always the only runner of its instance.
6. **Remove.** An idle sized instance whose job is gone is deleted, after the same check with the forge as any scale-down.

## Limits in each runtime

| Runtime         | How                                                            | Enforced by        |
| --------------- | -------------------------------------------------------------- | ------------------ |
| Tart VM         | `tart set --cpu --memory` on the clone, before its first boot  | the virtual machine |
| Apple container | `container run --cpus --memory`                                | the container's own micro-VM |
| Docker          | `docker run --cpus --memory`                                   | cgroups. Tools that count CPUs may still see all of the host's |
| Hyper-V (Rust)  | processor count and startup memory of the VM                   | the virtual machine |
| Host mode       | refused: a process on the Mac has no such limit                 |                    |

A Bitbucket `strict` runner, which starts a fresh guest per step, gives each of them the size.

## Validation

Checked in this order. The reason appears on the queued job in `kinhin status`, `kinhin jobs`, the app, and once in
the log. kinhin cannot fail a job on the forge, so it waits there until it is cancelled or the config changes.

| Request                                                                   | Result  |
| ------------------------------------------------------------------------- | ------- |
| Not a number, 0, no unit (`kinhin-memory-16`), capital letters (runners register lowercase, and some forges compare exactly) | refused, naming the right spelling |
| Two different values of one kind                                          | refused |
| Routed to host mode                                                       | refused |
| Less than the guest needs: 1 GB in Docker, 2 GB in an Apple container or Linux VM, 4 CPUs or 4 GB for a macOS VM (or the configured size when that is smaller) | refused |
| More than `max_cpus` or `max_memory_gb`                                   | refused |
| More than the runtime can ever have (host minus `reserve`, times its `budget` share; all of it with `borrow_idle` for containers; a bigger job never overcommits) | refused |
| Valid, but the room is taken now                                          | waits   |

## Planning

Sized instances take room but serve no ordinary demand, which is how a retiring instance already counts. So the
ordinary plan is unchanged, except for the room it finds.

The plan for ordinary jobs is `ScalePlan.ordinary`, untouched; `ScalePlan.make` (`ScalePlan+Sized.swift`) wraps it.

- **Room** is counted in CPUs and memory against the runtime's share (or the idle host with `borrow_idle`), and in
  instances against `max_runners`, `docker.max_slots` and a pool's `max:`.
- **Order** is first in, first out. A sized job older than the oldest ordinary job that still waits goes first, and when it
  does not fit yet its room is **reserved**: without that, a stream of small jobs would keep a large one out for ever. A
  younger one takes what the ordinary jobs leave. Pinned jobs go first. Gitea and Forgejo report no dates, so their sized jobs go first. A job larger than the runtime's own share (it borrows) reserves nothing: the lender's queue would hold it out, and the reservation would hold the lender.
- **Warm VMs** have the configured size, so a sized job never claims one. They are evicted when it needs their room.
- **Idle `min_runners` and `min_idle` runners** give way to a sized job at the front of the line, once removing them
  makes it fit. They would otherwise hold it out for ever. The floor fills again when there is room.

While a job waits for its runner, its instance already takes the room of the target that `placement:` picked. So the next
pass looks for that instance first, and the job stays where it is instead of starting a second one elsewhere.

A forge may hand a sized runner to an ordinary job, since that runner has all its labels. The sized job then stays queued
and gets a new instance in the next pass. The same is true of `placement.sizes` today.

## Forges

GitHub (without `scale_set:`), Gitea, Forgejo, GitLab, Bitbucket, Azure Pipelines and Buildkite. A GitHub scale set has a
fixed list of labels and hands out jobs by set, so it stays unsupported.

Forgejo lists only the jobs that fit in the labels it is asked about, so kinhin asks with every size up to the limits (above
64 GB in steps of 8). A larger or misspelled request is not listed there, so it cannot be reported.

## Compatibility

Off by default, optional record and status fields only, no key renamed. Turning it off again lets running sized
instances finish. An older version that reads the state file ignores the request and treats the instance as ordinary.

## Swift and Rust

Same keys, labels, checks, order of checks and messages, tested with the same table of cases. Rust also covers Hyper-V.

## Tests

- Unit: label parsing, config loading and collisions, every row of the validation table, planning (room, order, reservation,
  pins, warm VMs, borrowing, pools), the arguments each runtime passes, record round trips, each forge's spelling.
- Engine: a queued job through to a registered runner with fake runtimes and forges, an unservable one, and a restart.
- Real (Rust): `scripts/rust/live-test.sh a_job_gets_the_size` runs jobs on a throwaway Gitea in Docker on Linux. Each reads its
  own cgroup limits, and a size that is refused is explained and holds up nobody.
- Needs a Mac: Tart and Apple container. Needs Windows: Hyper-V.

## Out of scope

- **Disk.** A container's disk is not capped by any of the runtimes, and a Tart disk can only grow, so one label could not
  mean the same everywhere. `vm.disk_gb` stays the setting.
- GPU, network and I/O limits, and raising limits for a job that is already running.
- Learning sizes from past usage.
- Switches in the apps. `placement:` has none either; both could share one page later.
- Tasks (`tasks:`), which are not workflow jobs and keep the configured size.
