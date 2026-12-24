# R11: how fast is the Swift kinhin today?

## Question
What must the Rust core match or beat, measured on the Swift CLI, daemon and Gitea client against a real Gitea?

## Method
A release build of `fac7048b` (0.0.1-beta-10, Swift 6.3.3, static standard library, debug info stripped) against Gitea 1.26.4 in a container on the same
machine, with [the R11 spike](R11-spike/README.md). It has the exact commands and the raw output.

| | |
|---|---|
| Machine | Cloud VM, 4 vCPUs of an Intel Xeon at 2.30 GHz, 15 GB of RAM, x86_64 |
| System | Ubuntu 24.04.5, kernel 6.18.44, Docker 29.10.1 (overlayfs, cgroup v1) |
| Server | `gitea/gitea:1.26.4`, SQLite, 201 repositories |
| Fleet | One Gitea account, Docker runtime, `isolation: shared`, `max_runners: 3`, `poll_interval: 5` (the default is 20), `gitea-runner` 3.5.0 |
| Date | 2026-12-24 |

One suite ran at a time. Everything but the job and container suites ran twice: medians of the two runs were within 17% of each other, except the
sub-millisecond RPC calls (up to 55%). The tables show the first run. Compare a Rust build only with a Swift build measured on the same machine.

## Evidence

### Build and size
| Measure | Value |
|---|---|
| Clean release build, 4 vCPUs | 9 min 30 s (17 min of CPU) |
| Binary, stripped of debug info | 135 MB (43 MB as `.tar.gz`) |

The build shared the machine with image pulls and Gitea's set-up, so read its time as approximate.

### CLI, no daemon running
| Command | Median | p95 | Peak memory |
|---|---|---|---|
| `version` | 7.7 ms | 8.7 ms | 25 MB |
| `help` | 8.4 ms | 9.5 ms | 26 MB |
| `status --json` | 8.3 ms | 8.9 ms | 29 MB |
| `config validate` | 17 ms | 21 ms | 35 MB |
| `auth status --json` (10 runs) | 16 ms | 16 ms | 36 MB |
| `doctor --json` (10 runs) | 228 ms | 246 ms | 43 MB |

The other commands ran 40 times. `doctor` spends part of its time in `docker` calls.

### Daemon, empty fleet
| Measure | Median | p95 |
|---|---|---|
| Start to first `ping` answer (10 starts, one Gitea account) | 79 ms | 186 ms (the slowest) |
| `ping` | 0.22 ms | 0.44 ms |
| `status` without usage | 0.31 ms | 0.49 ms |
| `status` with usage | 0.34 ms | 0.55 ms |
| `logs` | 0.26 ms | 0.49 ms |

RPC times are 300 calls each, a new connection per call, one client. Over an idle minute, the daemon used 53 to 54 MB of memory and 0.1% of one CPU, and
sent Gitea 46 requests in about 12 polls.

### Gitea client
| Call | Swift client | p95 | Same requests, plain HTTP |
|---|---|---|---|
| `version` | 5.1 ms | 5.9 ms | 4.8 ms |
| Registration token (a refused GET, then a POST) | 11.4 ms | 12.6 ms | 10.1 ms |
| List runners | 5.7 ms | 7.4 ms | 5.0 ms |
| List 201 repositories (5 pages) | 86 ms | 110 ms | 88 ms |

200 calls each, 20 for the repositories. The last column is Python over one kept-alive connection, so nearly all of the time is Gitea's. The first Swift
call, which opens the session, took 9 ms.

### Real jobs, `echo ok`, from the push
| Measure | Result |
|---|---|
| One job: running (6 jobs) | median 4.0 s, 1.8 to 6.0 s |
| One job: runner container removed | median 19 s, 17 to 24 s |
| 12 jobs at once: first running, last done | 5.2 s, 5.8 s |
| 12 jobs at once: all containers removed | 20 s |
| Daemon CPU for the 12 jobs | 0.21 s |

The job itself takes about 0.1 s, so "running" and "done" are nearly the same moment. kinhin started three runners for the 12 jobs, but the first one ran
all 12 before the others were ready, so this does not measure parallel work.

### Containers (`kinhin bench boot casual large --runtime docker --thorough`)
| Step | Result |
|---|---|
| `start` / `exec-ready` / `boot-total` (3 runs) | 137 ms / 95 ms / 232 ms |
| `exec-overhead` (50 runs) | 75 ms |
| `git-commit` | 129 ms |
| `file-create`, `tar-gzip`, `untar`, `checksum` | 994, 41.5, 194, 304 MB/s |
| `disk-write`, `disk-read` (cached), `disk-checksum`, `cpu-gzip` | 2294, 2522, 319, 43 MB/s |

These mostly measure Docker and the machine, with 1 CPU and 2 GB per container. They should not move with the port.

## What it means for the port
- **Little to win on speed.** RPC calls take under a millisecond, the Gitea client adds about 1 ms to a call, and the wait for a job is mostly
  `poll_interval`. A faster language changes none of that.
- **Room to win on size:** the 135 MB binary, the 53 MB idle daemon, the 25 MB a bare `kinhin version` needs, and the build time.
- **Requests to keep, or change on purpose.** With Gitea 1.26 each poll sends four requests: queued jobs, waiting tasks, runners and running tasks. It asks
  both queue endpoints though the first one answers. Replay fixtures will pin this.
- **`kinhin-` is a reserved name.** The first test server was a container called `kinhin-baseline-gitea`. The starting daemon adopted it as one of its own
  runners and deleted it (`FleetReconcile.swift` adopts any instance whose name starts with `kinhin-`). A user who names their Gitea container
  `kinhin-gitea` would lose it the same way. The port should ask for a label or the generated name's full shape before it deletes.

## Not measured
- **Needs a Mac:** the app, Tart VMs, Apple `container`, host mode, the Keychain and the `xcode` suite.
- **`isolation: strict`,** the default: under it jobs reach only public addresses, and this Gitea is on a private one.
- **`kinhin image prepare --docker`:** gitea.com was not reachable from this machine. The runner image was built by hand instead.
- **`bench toolchains` and `bench video`,** which download into containers that had no way out to the internet here.
- **A busy daemon:** `status` with many instances, several clients at once, memory after days, and any forge but Gitea.
- **Parallel jobs:** needs jobs that run for longer than a container takes to start.

## Decision
None needed: this is the reference for later comparisons. Measure the Rust binary with the same scripts, next to a Swift build on the same machine.
