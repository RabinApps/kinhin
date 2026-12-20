# R10: drop Rust and write the daemon in Dart?

## Question
Should the engine and daemon be Dart, the same language as the Flutter UI, instead of Rust?

## Options
1. Rust daemon and core, Flutter UI (current plan).
2. All Dart: daemon compiled with `dart compile exe`, Flutter UI, native calls through `dart:ffi`.

## Method
Two spike daemons with the same protocol shape (newline JSON over a Unix socket, base64 payload), in [R10-spike](R10-spike/README.md): Dart 3.14.2 and
Rust 1.100.1 with tokio. A third variant moves Dart's CPU work to worker isolates. One Go load generator, 5 alternating rounds, medians. Apple Silicon,
18 cores, macOS. The machine was busy (load average 20 to 56), so read differences under about 1.5x as noise. Small probes checked the OS features the
daemon needs. This is a synthetic workload, not the fleet engine.

## Evidence

### Performance (median of 5)
| Measure | Dart, one isolate | Dart, worker isolates | Rust |
|---|---|---|---|
| Cold start, ms | 16 | 14 | 18 |
| Idle memory, MB | 14 | 14 | 24 |
| `ping`, 8 clients, req/s | 18200 | 20100 | 17700 |
| Status with 20 VMs, req/s | 4500 | 8600 | 19200 |
| Status with 500 VMs, req/s | 237 | 720 | 3660 |
| Spawn a process and parse its JSON, req/s | 800 | 2950 | 3780 |
| Parse 2.8 MB of JSON, req/s | 41 | 52 | 216 |
| `ping` p99 during that parsing, ms | 77 | 3.6 | 1.8 |
| Memory after load, MB | 67 | 202 | 87 |

Binary size: Dart 6.0 MB, Rust 0.65 MB. Clean release build of the spike: Dart 3 s, Rust 15 s.

The daemon serves a few local clients and reconciles on a 20 s interval. At that load every variant is fast enough. Dart needs worker isolates to stay
responsive during CPU work, which is a design rule to enforce, not a blocker.

### OS features
| Need | Dart | Rust |
|---|---|---|
| Exclusive lock shared with Swift's `flock` (`daemon.lock`, ledger) | `File.lock` excluded a `flock` holder on macOS, but it is a per-process record lock: a second lock in the same process succeeds and closing any handle drops it. `flock` through FFI behaved correctly | `flock` directly |
| Peer uid check | Works: `RawSocket.getRawOption` (raw platform constants) | Available on tokio's Unix stream (not probed) |
| File modes 0600/0700 | No API; FFI `open`/`chmod` (new files default to 0644) | Standard library |
| Kill a job's whole process tree | `Process.kill` left the grandchild running; no process-group option, needs FFI spawning | `process_group` plus `killpg` removed it |
| Windows named pipes | None in `dart:io`; Unix sockets are Linux, macOS and Android only. Needs Win32 FFI with blocking calls on isolates, or loopback TCP with a token | `tokio::net::windows::named_pipe` (not run) |
| `SIGTERM` | Not on Windows | Windows needs its own handling too |

### Linux
Both spikes built and ran in containers (`dart:3.14.2`, `rust:1.100-slim-bookworm`, arm64, Docker on the same Mac). The host was heavily loaded (load
average 60 to 75), so only large differences mean anything.

| Measure (median of 5) | Dart, one isolate | Dart, worker isolates | Rust |
|---|---|---|---|
| Cold start, ms | 9 | 8 | 27 |
| Idle memory, MB | 6 | 6 | 7 |
| Status with 20 VMs, req/s | 2860 | 3000 | 3620 |
| Status with 500 VMs, req/s | 318 | 425 | 1400 |
| Spawn a process and parse its JSON, req/s | 566 | 396 | 603 |
| Parse 2.8 MB of JSON, req/s | 38 | 42 | 162 |
| `ping` p99 during that parsing, ms | 35 | 11 | 17 |
| Memory after load, MB | 57 | 69 | 107 |

Binary size: Dart 6.6 MB, Rust 0.73 MB. Rust stays about 3 to 4 times faster on large payloads; elsewhere the two are close.

- **Locks:** on Linux, Dart's `File.lock` and `flock` do not see each other: each took the lock while the other held it. A Dart daemon must call `flock`
  through FFI, which worked, or it cannot exclude `flock` users such as the `flock` tool or a Rust process.
- **Process tree:** `Process.kill` left the grandchild running; Rust's `process_group` plus `killpg` removed it, as on macOS.
- **Peer uid:** `getRawOption(SO_PEERCRED)` worked.

### Cross-platform builds
`dart compile exe` offers `--target-os linux|macos|windows`. Rust cross-compiles with an added target and a linker. The Linux builds above were native builds in containers, not cross-compiles. x86-64 Linux was not
run. **Windows is untested.**

## Decision (recommended, not yet accepted)
Keep Rust for the daemon and core. Speed does not settle it. The daemon's job is locks, sockets, permissions, process trees and per-OS APIs, and Dart
reaches most of those only through hand-written FFI that we would own on three platforms. Sharing one language and model types with the UI is Dart's
real advantage; schema-generated types cover much of it.

## Consequences
- No change to the plan.
- Still open: build and run both spikes on Windows and x86-64 Linux (with R1), and measure a Windows named pipe in each.
- Reconsider if Windows support is dropped and the team would rather keep one language.
