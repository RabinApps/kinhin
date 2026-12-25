# 09 macOS helper

> **Phase:** P2 · **Status:** `ping`, `sandbox.check` and `detach` are made (2026-12-24, `Sources/kinhin-macos-helper`). The Keychain waits for [a decision](#who-may-ask-for-a-token) · **Blocked by:** 02 · **Blocks:** 05, 12 · **Gate:** feeds G2
> **Primary sources:** `Sources/KinhinKit/Core/TokenStore*.swift`, `TokenKeySeal.swift`, `Sources/KinhinKit/Sandbox/` (4.2k), `Sources/CKinhinSandbox/`, `Fleet/Daemon/Daemon+LaunchAgent.swift`, `Sources/kinhin-app/Intents/`
> **Destination:** `kinhin-macos-helper` (Swift, small `Package.swift` target), bundled in the app

## Goal
Keep, as a minimal Swift process, exactly the Apple-only calls Rust cannot or should not make: Keychain, sandbox probes and service registration.

**Non-goals:** any engine logic; growing the API without a README gate review.

## Keep / replace
| Swift | Fate |
|---|---|
| Keychain access (`TokenStore`, repair, timed SecItem) | Kept in the helper |
| `Sandbox/`: `sandbox_check`, `csops`, sandbox user, macOS reaper, and `CKinhinSandbox` | Kept in the helper |
| `Sandbox/`: policy, read rules, `SrtLauncher`, and the bubblewrap side that Linux uses | Moves to Rust ([rust-core.md](rust-core.md#2-crates)) |
| LaunchAgent and SMAppService registration | Kept in the helper |
| App Intents (`Intents/`) | Kept, but not in the helper: in the Flutter app's Runner (`app/macos/Runner/Intents/`), where they ask Dart ([Flutter architecture](flutter-architecture.md#6-native-code)) |
| Everything else in these files | Moves to Rust |

## Interfaces and contracts
JSON over stdio (XPC later if needed). Versioned. Methods (the entire allowed surface): `credential.get/set/delete/list`, `credential.repair`, `sandbox.check`, `sandbox.user.create/delete`, `service.register/unregister/status`, `ping`. Adding a method requires updating this file and the README risk table.

### What the sandbox needs from it

Each call that Swift makes to C for the sandbox (`Sources/CKinhinSandbox`, `SandboxDetach`), and who does it now:

| Call | What for | Who does it |
|---|---|---|
| `sandbox_check` | Tells the processes of a run by what they may read | The helper, `sandbox.check`: no program of the system and no safe crate does it |
| `sysctl` for all processes, `kill` | Ends them, however fast they fork | The helper too, in the same method: between two looks nobody else may be asked |
| `task_set_special_port`, `mach_ports_register` | A run gives `launchd` up before it starts | The helper as a program, `detach`: a process can only do it to itself |
| `csops`, wiping the first environment | Hides the variables of kinhin | [Nobody yet](#the-environment-of-kinhin-itself) |
| `openat` and the like | Files that a task cannot swap | Rust, with `rustix` |
| Users, groups, `sudo`, `launchctl`, flags of files | Sandbox users | Rust, through programs of the system |

So `sandbox.user.create/delete` can go from the list of methods above. `detach` is no method, because it never answers. **It
is new, so it needs the review that this page asks for.**

The client is `crates/kinhin-features/src/sandbox/helper.rs`. kinhin looks for `kinhin-macos-helper` beside its own program and
nowhere else, and starts it for each question as `kinhin-macos-helper rpc`, with one line on standard input:

```json
{"protocol":1,"id":1,"method":"sandbox.check","params":{"readable":"/run/marker","unreadable":"/outside","end":true}}
{"protocol":1,"id":1,"result":{"processes":[4711],"isComplete":true}}
{"protocol":1,"id":1,"error":{"code":"unknownMethod","message":"…"}}
```

- `ping` answers `{"version":"…"}`.
- `sandbox.check` finds the processes of this user that may read `readable` and not `unreadable`. With `end` it stops each one, looks again, kills it, and goes on until 50 looks in a row find none, for 8 seconds at most (`SandboxReaper.swift`). `isComplete` is false when time ran out or a process could not be examined. The run then fails.
- `kinhin-macos-helper detach PROGRAM ARGUMENTS…` becomes that program, without `launchd` and without registered ports. When it cannot, it ends with 98 and starts nothing.

While the helper is missing or speaks another version, every sandboxed run on a Mac is refused by name.

Both files of `sandbox.check` have to be there, or it answers `noSuchFile`. The system says "denied" about a file that is
gone, for every process, so without the `unreadable` one all programs of the user would look like the run's. The helper asks
about itself before it ends anything, and ends nothing once it is denied too.

### Who may ask for a token

**Open: this has to be decided before `credential.*` is made.** After "Always Allow", macOS gives the helper every token
without a question. So the helper has to know that kinhin is asking, or any program of the user could ask it instead.

Looking at its parent does not tell. Tried on 2026-12-24 on macOS 27.2 with harmless programs: a program opens a pair of
sockets, starts the helper from a child, and that child becomes the real program with `exec`. The helper then sees the real
program as its parent, by process id and by the audit token of the socket, with a good signature, and answers the one who
holds the other socket. Pipes do not say who holds them.

| Way | For | Against |
|---|---|---|
| **kinhin asks the Keychain itself**, with the safe crate `apple-native-keyring-store` for `keyring-core`, which the store for Windows uses already | No second program holds the tokens, so there is nothing to guard. The entry of the Swift CLI is bound to the name and signature that this CLI gets too | Changes the decision of 2026-12-18. Not tried: whether old entries open without a question, the time limit, and a question that is not shown |
| The helper as an XPC service that checks the signature of each message | The way Apple means it | Rust has no safe way to call it, and it needs a service that is registered |
| No guard | Least work | Any program of the user can read every token without a question |

### The environment of kinhin itself

macOS shows a program's first environment to all programs of the same user. Swift wipes it in its own memory, and sets the
restricted flag on itself. Rust can do neither without unsafe code. Two things together do the same:

1. kinhin starts itself again with harmless variables only, before anything else, and gets the others through a pipe.
2. The program is signed with the restricted flag (`codesign --options runtime,restrict`).

Neither is made. The first one touches every program that kinhin starts, as they need the other variables, so it has to be tried
on a Mac. Until then a task that would run as the own user is refused while there is something to read.

### The sandbox tests on a Mac

**All 9 passed on 2026-12-24**, in a Tart VM with macOS 26.6.2, and `uninstall` left no user, no file and no process. They need
the helper, and a Mac that is there for tests:

```bash
cargo build -p kinhin-cli                          # and put kinhin-macos-helper into target/debug
sudo target/debug/kinhin-rs sandbox allow-own-user
sudo target/debug/kinhin-rs sandbox install
scripts/rust/sandbox-mac-test.sh
sudo target/debug/kinhin-rs sandbox uninstall
sudo target/debug/kinhin-rs sandbox refuse-own-user
```

`sandbox install` checks every file of `sudo` and stops when one of them is wrong, also one that is not kinhin's. The Tart image had such
a file (`/etc/sudoers.d/admin-nopasswd` with mode 0640). The users were made by then, and stayed until `uninstall`; `sandbox status`
names what is missing.

They only go for decoys that they made themselves: files under all their names, a keychain, `launchd`, other processes, ports and
sockets, shared memory, and a strict run as a user of its own. Not ported yet are the Swift tests of the `xcode` profile, of TLS
inspection and tunnels, of what a run leaves for the next user, of git hooks, and of the environment of a sibling.

## Work breakdown
1. Define the protocol and the Rust client in `kinhin-core`. Exit: ping and version negotiation. Test: client-helper contract tests.
2. Extract Keychain code into the helper unchanged. Exit: `credential.*` passes the shared conformance suite from [03](03-core-config-state.md). Test: conformance suite on a Mac runner.
3. Extract sandbox probes and user management. Exit: sandboxed task e2e green. Test: sandbox e2e and `CTestSandbox` tests.
4. Extract service registration. Exit: login item or LaunchAgent installs and removes cleanly. Test: install-test script.
5. Package, sign and notarize with the app ([11](11-packaging-release.md)). Exit: helper passes Gatekeeper inside the bundle. Test: `packaging/verify-signature.sh`.
6. App Intents: built in the Flutter app's Runner (2026-12-24). Exit: Shortcuts actions work against the Rust daemon. Test: Dart tests and a manual checklist.

## Test migration
Keychain and sandbox tests in `KinhinKitTests` stay with the helper; `CTestSandbox` stays.

## Shadow, cutover and rollback
Helper ships first, used by the Swift engine too, so Keychain access is exercised long before cutover. Rollback: the Swift engine calls the same code in process.

## Risks
| Risk | Mitigation |
|---|---|
| Keychain "Always Allow" breaks when the helper's signature differs | Sign the helper with the same identity as the app; test upgrade path (see `scripts/dev-run.sh`) |
| API creep | Fixed method list reviewed in every PR touching the helper |

## Definition of done
- [ ] Protocol documented; method list closed.
- [ ] Swift and Rust engines both use the helper for Keychain.
- [ ] Signed and notarized in the app bundle.

**Open questions:** Stdio versus XPC.
