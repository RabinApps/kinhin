# 06 Fleet engine and daemon

> **Phase:** P3 · **Status:** In progress: the engine and the daemon are built and run real jobs; steps 5 and 6 (shadow and acting mode) are open · **Blocked by:** 03, 04, 05 · **Blocks:** 07, 08, 12 · **Gate:** G2
> **Primary sources:** `Sources/KinhinKit/Fleet/` (15.3k: `ScalePlan*`, `FleetReconcile*`, `FleetLifecycle*`, `Autoscaler`, `Placement/`, `Healing/`, `FleetAdoption`, `FleetStore`), `Fleet/RPC/`, `Fleet/Daemon/`
> **Destination:** `kinhin-fleet`, `kinhin-daemon`

## Goal
Port the scaling, reconcile and lifecycle engine plus the RPC server and daemon, run it in shadow against Swift, then let it act.

**Non-goals:** CLI ([08](08-cli.md)), the long tail of features ([07](07-features.md)).

## Keep / replace
| Swift | Fate | Destination |
|---|---|---|
| `ScalePlan*`, `PollCadence`, `SpawnBackoff`, `SpawnPacer`, `LabelMatch`, `ImageRouting` (pure logic) | Replace first | `kinhin-plan` |
| `FleetReconcile*`, `FleetLifecycle*`, `FleetIdleness`, `OneJobEnforcement` | Replace | `::reconcile`, `::lifecycle` |
| `Autoscaler`, `Placement/`, `UsageSampler` | Replace | `::autoscale`, `::placement` |
| `FleetStore`, `FleetAdoption`, `VMRecord*`, `VMPhase`, `RunnerDirectory` | Replace; formats unchanged | `::store`, `::adopt` |
| `Fleet/Healing/` core (agent, budget, journal, playbook, signals) | Replace here; advisors in [07](07-features.md) | `::healing` |
| `Fleet/RPC/`, `Daemon.swift`, `Daemon+Handler`, `+Drain`, `+Restart`, `DaemonLock` | Replace; wire format kept | `kinhin-daemon` |
| `Daemon+LaunchAgent` | Helper | [09](09-macos-helper.md) |
| `Daemon+Systemd` | Replace | [13](13-linux-host.md) |

## Interfaces and contracts
Every RPC method in [01](01-contracts.md) behaves identically. State files are shared with Swift; `FleetAdoption` lets either engine adopt the other's instances. Engine selection: `KINHIN_ENGINE=swift|rust`.

## Work breakdown
1. Port `ScalePlan*` as pure functions. Exit: identical output on all Swift unit-test inputs and on recorded traces. Test: ported `ScalePlan` tests plus trace replay. Done in `kinhin-plan` with the ported tests, together with poll cadence, start backoff and label matching. Trace replay is done too ([how](rust-core.md#recording-and-replaying)). `SpawnPacer` is in `kinhin-fleet` (`pacer.rs`).
2. Port reconcile and lifecycle against the fake runtime and forge. Exit: scripted scenarios equal Swift. Test: ported reconcile tests, and 31 configs whose first pass is compared with Swift's (`crates/kinhin-fleet/tests/engine/decisions.rs`).
3. Port `FleetStore` and adoption. Exit: Swift-started fleet adopted by Rust and the reverse. Test: round-trip test.
4. Implement the RPC server and daemon (socket, lock, drain, restart). Exit: contract suite green against the Rust daemon. Test: the suite from [01](01-contracts.md). Done: all 81 tests pass on Linux (2026-12-27).
5. **Shadow mode:** Rust computes decisions from the same inputs while Swift acts. Exit: zero diffs over 7 days of traces. Test: diff report in CI nightly. The traces and their replay exist; a week of a live fleet is still to be recorded.
6. **Acting mode** per runtime and account behind the flag. Exit: 7 days of a real fleet with no e2e regressions. Test: `scripts/e2e.sh`, `scripts/hostile.sh`, soak run.
7. Setup mode and the added RPC methods the Flutter app needs ([rust-core.md](rust-core.md#what-the-flutter-app-adds)); each method lands with the slice that owns its code. Exit: a daemon with no config serves setup and then starts its fleet without a restart. Test: contract suite cases with no config, a bad config and no token.
8. Port healing and placement; wire telemetry hooks. Exit: parity on healing journals from traces. Test: healing tests.
9. Queue ETA: the history store, recording, rebuild and the three RPC methods ([rust-core.md](rust-core.md#queue-eta)). Done. Every forge but Forgejo lists its finished jobs, so far only tested against mock servers. Exit: Swift and Rust read each other's `eta.sqlite` and answer `eta_status` alike. Test: store fault tests, contract suite, a Gitea end-to-end run.

## Test migration
`KinhinKitTests/Fleet*`, `ScalePlan*`, `Reconcile*`, `Daemon*`, `RPC*`, `Healing*`; trace corpus becomes a permanent regression suite.

## Shadow, cutover and rollback
Steps 5 and 6 are the cutover for the engine. A diff counts as a bug in Rust unless it is listed as a deviation here. Deviations:
- With no usable config or token the Rust daemon keeps running in setup mode; Swift exits.
- An instance whose record was lost is kept until its forge says that it runs no job. Swift takes it over for its first account or removes it.
- The free disk is looked at for each new instance only, so a fleet that starts on a full disk gets runners once there is room.
- `replace_account_token` with a token the forge refuses answers with the reason. Swift answers `ok` and only logs it.
- The alert `credentials` names every account without a usable token and goes away when each has one. Swift names one of them and never clears it.
- `forge: gitea` on a Forgejo server raises an alert that says so. Swift shows an empty queue and starts nothing.
- An instance shows no job any more once its runner is idle or gone. Swift shows it until the running jobs are read again.
- A teardown that failed is tried again only when no job can run in the instance, or after six hours; a delete that a client asked for does not wait. Swift removes the instance with the job.
- An idle runner whose labels lack one that the config gives it now is replaced, such as after `placement` was turned on. A job could wait for that label for ever while the old
  runner counts as free. Swift keeps it. A record from Swift or an older build does not name its labels, and counts as good.
- Host mode also runs on Linux. Swift allows it on a Mac only.
- No third macOS VM is planned, since macOS runs two. Swift plans it, and shares out the rest of `max_runners` as if it ran.
- A job goes to the pool that has its labels, and nothing starts for one that no pool can take, also when the only pool with its label is switched off. Swift starts a runner that
  can never take it ([more](05-runtimes-images.md#suspected-bugs-in-the-swift-runtimes)).
- An account that serves many repositories is refused on the host again when a runner registers, not only when the config loads.
- Healing never removes Docker images, because it cannot tell kinhin's from the user's. Swift removes any unused one after a yes.
- After a repair healing looks at the setup and the runtimes anew, and forgets the failed starts of the runtime it installed. Swift judges the repair by what it found before.
- Open healing events expire when the fleet stops, and their alert goes away.
- `healing` shows the image as a problem only once Docker works.
- The memory in use on a Mac is what Activity Monitor shows; Swift leaves out some inactive pages. A `docker stats` that keeps failing is logged once.
- An instance waits for room behind the tasks, and an idle one goes for a task that waits, also in Docker, because tasks run there. Swift does so for VMs and Apple containers only.
  Rust doesn't count the VMs that the user started with Tart themselves; Swift does.
- The history of finished jobs differs in the points listed under [Queue ETA](rust-core.md#queue-eta).
- A fleet can have pools of Docker, Apple containers, Tart VMs and the host at once (`crates/kinhin-fleet/src/settings/pools.rs`). In these points Rust differs:
  - Docker keeps its `max_slots` also without a share in `runtimes.budget`.
  - `scale_set` together with `container.pools` is refused by name.
  - An account on a private server, whose jobs a host route takes, gets no strict container either, as with Docker.

Rollback: flip `KINHIN_ENGINE=swift` and restart; state is untouched.

## Suspected bugs in the Swift scaling code
Found by reading while porting, not reproduced in Swift. The Rust port behaves the same, so that shadow mode shows no diffs. Fix each in both engines, or list it as a deviation.
- With one account on a classic forge and no Tart `min_idle`, a busy VM counts as serving a queued job for its image. The next VM then clones the base image, which cannot take that job (`ScalePlan+MinIdle.swift`, used by `ScalePlan+Account.swift`).
- With `runners_per_vm` above 1, jobs are compared with instances, so the wrong account can get the next instance (`ScalePlan+Account.swift`).
- `min_runners` can pass a runtime's cap, Tart's limit of two VMs included (`ScalePlan.swift`). This may be intended.
- While borrowing, `topUpOverfills` leaves out the reserved instances (`ScalePlan+Resized.swift`).

## Suspected bugs in the Swift start
Found with the app and a real forge, read in Swift. Rust does not have them.
- A fleet that starts while its forge is down never starts later: `start` gives up after one attempt (`FleetEngine+Control.swift`, `prepareStart`). Rust tries again with growing pauses.
- `start` answers `ok` also when the fleet did not start (`Daemon+Handler.swift`, `.start`). Rust answers why.

Both engines take a changed `config.yaml` over on `reload_config` only. Rust shows in `status` that a changed file waits (`configChanged`).

## Suspected bugs in the Swift healing code
Found by reading while porting, not reproduced in Swift.
- `prune_images` offers every unused Docker image of the user, not only kinhin's, and the text to approve does not say so (`ImageInventory.swift:302-318`, `ImagePrunePlan.swift:75-98`). Rust does not have this repair.
- A model's reply with a huge probability ends the daemon: `Int(...)` traps (`OllamaDecisionAdvisor.swift:74`). Rust limits it to 0 to 1.
- What a check found counts for 300 seconds, a repair is judged after 120, so a repair that worked can look as if it did not (`HealingAgent.swift:31`, `:37` and `:126`). Rust checks again after a repair.
- After a runtime is repaired its starts still wait up to ten minutes for the earlier failures, with the same effect (`FleetEngine+Healing.swift:219-223`). Rust forgets them.
- A repair that a model chose and that was put off is neither tried again nor shown (`HealingAgent+Escalation.swift:75`).
- "re-attached account" is also said of an account that was attached all along (`FleetEngine+Healing.swift:208`). Rust says that nothing was changed.

## Suspected bugs in the Swift queue ETA
Found by reading `origin/feat/eta-design-ui` at `919b18a2` (pull request 284), not reproduced in Swift. Rust does not have them, except the last.
- A rebuild gives a job of a forge the forge's id instead of the account's name, so with another account name it counts jobs twice (`FleetEngine+ETA.swift:356`, `:381-384`).
- A rebuild also doubles jobs without an id: the stored and the remembered one (`FleetEngine+ETA.swift:371-376`).
- A job that ends while a rebuild asks the forges is lost (`FleetEngine+ETA.swift:64-69`).
- A rebuild deletes the history before it writes the new one, without a transaction (`TimingStore.swift:88-101`).
- A write that fails is not logged, and `storeBuilt` is true all the same (`TimingStore.swift:62-73`, `:243-303`). There is no busy timeout.
- After a restart `storeBuilt` is false when all stored jobs failed (`TimingStore.swift:51-53`), and an outcome the engine does not know counts as good after a
  rebuild (`:385`).
- Every write looks through all jobs for every step, which is slow with a high `max_samples` (`TimingStore.swift:326-333`).
- Steps are matched to jobs without the forge, so two forges with the same ids mix (`TimingStore+Steps.swift:27`).
- Only the first job of an instance is recorded, also with several runners in it (`JobTrace.attach`).

## Risks
| Risk | Mitigation |
|---|---|
| Concurrency differences (actors vs tokio) change timing | Deterministic core with injected clock; shadow compares decisions, not timings |
| Trace corpus misses rare states | Record continuously from beta users with opt-in; add adversarial scenarios from `hostile.sh` |

## Definition of done
- [ ] Contract suite and e2e green with the Rust daemon.
- [ ] Shadow diff zero for 7 days; acting soak 7 days.
- [ ] State round-trip proven both ways.
- [ ] G2 criteria shown in CI or a recorded run.

**Open questions:** Whether remote (TCP) RPC ships with the first Rust daemon or in [13](13-linux-host.md) and [14](14-windows-host.md).
