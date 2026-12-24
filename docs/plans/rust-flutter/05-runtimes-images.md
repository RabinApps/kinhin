# 05 Runtimes and images

> **Phase:** P2 · **Status:** Not started · **Blocked by:** 03, 09 · **Blocks:** 06 · **Gate:** feeds G2
> **Primary sources:** `Sources/KinhinKit/Runtimes/` (13.1k), `Sources/KinhinKit/Images/` (12.9k), `firewall/`, `docs/runtimes.md`
> **Destination:** `kinhin-runtimes`, `kinhin-images`, `kinhin-bootstrap`, `kinhin-outside`

## Goal
Port the `Runtime` abstraction, the four existing providers and image preparation so Rust provisions, watches and tears down instances exactly as Swift does.

**Non-goals:** new providers (Linux KVM in [13](13-linux-host.md), Windows VMs and Windows guests on Apple Silicon later). Docker and host must not assume macOS: [14](14-windows-host.md) extends both to Windows.

## Keep / replace
| Swift | Fate | Destination |
|---|---|---|
| `Runtimes/Runtime.swift` (protocol, `RuntimeID`, `RuntimeHealth`, `InstanceState`) | Replace; the trait is the extension point for later providers | `kinhin-runtimes` |
| Tart runtime and controller (`TartControlling`) | Replace; wraps the `tart` CLI | `kinhin-runtimes::tart` |
| `AppleContainerRuntime*`, `AppleContainerInstall` | Replace; wraps `container` | `::apple_container` |
| `DockerRuntime`, `DockerDaemonConfig`, registry and build caches | Replace | `::docker` |
| `HostRuntime/` (per-forge host agents) | Replace | `::host` |
| `ContainerManager*`, pools, routing, networks, hardening, `InstanceLedger`, `Capacity+Config` | Replace | `kinhin-runtimes` |
| `Runtimes/GuestFirewall/` wrapper | Replace; `firewall/` Go binary kept | `kinhin-runtimes` |
| `Runtimes/OutsideRunner/` (4.4k), `Runtimes/StepEnvironment/` (0.7k): Bitbucket under `isolation: strict` | Replace | `kinhin-outside` |
| `Images/RunnerBootstrap/` (5.2k), `RunnerAgentSpec` | Replace the code that builds the scripts; the script text stays identical | `kinhin-bootstrap` |
| `Images/` preparers, baked store, inventory, bootstrap, project detection | Replace logic | `kinhin-images` |
| Runner bootstrap shell scripts and image specs | Keep as embedded assets | `kinhin-images` |

## Interfaces and contracts
Trait methods mirror `Runtime`: `health`, `provision`, `await_ready`, `exec_registration`, `stream_exec`, `existing_instance_ids`, `state(s)`, `registration_script`, `teardown`. Compatibility: instance IDs, ledger files and baked-image digests are readable by both engines. Failed listings must error, never read as "no instances".

## Work breakdown
1. Define the `Runtime` trait and error types; port `RuntimeHealth`, `InstanceState`. Exit: trait compiles with a fake. Test: fake-provider conformance suite.
2. Port the shared process runner and CLI wrappers with output parsing. Exit: parsing matches Swift on recorded CLI output. Test: CLI-output fixtures.
3. Port Docker. Exit: conformance suite plus e2e on Linux CI. Test: `scripts/e2e.sh` Docker path.
4. Port Apple container. Exit: conformance suite plus e2e on a Mac runner. Test: e2e container path.
5. Port Tart and image preparation (`ImagePreparer`, baked store, scratch VMs). Exit: baked digest and image selection equal Swift. Test: image parity suite and Tart e2e.
6. Port host runtime and the guest firewall wrapper. Exit: host runner registers per forge. Test: host e2e per forge.
7. Port pools, routing, networks, ledger and capacity config. Exit: placement inputs equal Swift on traces. Test: trace comparison.
8. Port step environments and the outside runner: helper process, broker, sandbox (Seatbelt, bubblewrap and Landlock), step disk. Needs the `outside-runners/` contract from [01](01-contracts.md) step 3. Exit: a Bitbucket job runs under `strict`, and each engine stops a helper the other started. Test: ported outside-runner tests, `BitbucketStrict*` e2e, `OutsideRunnerHostileLiveTests`.

## Test migration
`KinhinKitTests/Runtimes*`, `Images*`, `Container*`, `Tart*`; fakes from `KinhinTestSupport`.

## Shadow, cutover and rollback
Rust lists and reads runtime state in shadow ([06](06-fleet-engine.md)) and compares to Swift; provisioning is enabled per runtime behind `KINHIN_ENGINE=rust`: Docker first, then Apple container, then Tart. Rollback: flag; instances remain adoptable.

## Risks
| Risk | Mitigation |
|---|---|
| CLI output formats of tart, container and docker drift | Fixture corpus plus a version-gated health check |
| Orphaned VMs on a failed switch | Adoption test: kill the Rust daemon mid-provision, Swift adopts |

## Definition of done
- [ ] Conformance suite green for all four providers where the OS allows.
- [ ] e2e green with `KINHIN_ENGINE=rust` for each runtime, happy and unhappy ([test-strategy.md](test-strategy.md)).
- [ ] Adoption both ways tested.

**Open questions:** Whether `FoundationModels`-based healing needs any runtime hooks (see [07](07-features.md)).
