# 13 Linux host

> **Phase:** P7 · **Status:** Started ahead of 12: Docker and host mode run real jobs, the systemd service and the deb and rpm packages exist. Not started: the support matrix, the VM provider · **Blocked by:** 12 · **Blocks:** none · **Gate:** G6
> **Primary sources:** `scripts/build-linux.sh`, `scripts/linux-test.sh`, `Fleet/Daemon/Daemon+Systemd.swift`, `docs/` Linux pages, `Runtimes/HostPlatform.swift`
> **Destination:** `kinhin-runtimes` providers, `kinhin-daemon` systemd installer, deb/rpm packaging

## Goal
Run the fleet on a Linux host with at least one non-Apple provider and ship Flutter on Linux.

**Non-goals:** macOS or Windows guests on Linux.

## Keep / replace
| Item | Fate |
|---|---|
| Docker provider (from [05](05-runtimes-images.md)) | Reused as the first Linux provider |
| Systemd installer | Ported from `Daemon+Systemd` |
| New: KVM or Firecracker VM provider, rootless Podman | Added behind the `Runtime` trait |
| Credential backend: Secret Service with sealed-file fallback | From [03](03-core-config-state.md) |

## Interfaces and contracts
Same RPC and config; Linux-only config keys must be additive and documented in the schema.

Host mode, which Windows gets in [14](14-windows-host.md), also works on Linux, with the same opt-in (decided on 2026-12-24). Docker stays the default. What such a job can reach is in [the guide](../../runtimes.md#host-mode-on-a-linux-host), and why nothing holds it in is in [05](05-runtimes-images.md#host-mode-in-rust). Swift runs Linux jobs in Docker only. The systemd unit has `KillMode=process`, so that a restart of the service leaves these jobs alone; a unit that is already installed gets it with the next install.

## Work breakdown
1. Linux host support matrix (distros, kernels, cgroup versions) and CI images. Exit: matrix documented, CI on two distros. Test: CI.
2. Systemd service and socket activation. Exit: install, start, stop, upgrade. Test: container-based systemd test.
3. Docker-backed fleet end to end on Linux. Exit: jobs run for GitHub and one more forge. Test: Linux e2e.
4. VM provider (KVM or Firecracker): spike, then implement `Runtime`. Exit: conformance suite green. Test: provider conformance suite.
5. Secret Service and sealed-file credential backends in production use. Exit: conformance green headless. Test: conformance suite.
6. deb and rpm packages and the Flutter Linux app. Exit: clean install and upgrade; app runs under X11 and Wayland. Test: packaging smoke tests.

## Test migration
`scripts/linux-test.sh` kept and extended; Linux-specific `KinhinKitTests` ported with [05](05-runtimes-images.md).

## Shadow, cutover and rollback
New platform: no shadowing. Ship as beta; rollback is not shipping the packages.

## Risks
| Risk | Mitigation |
|---|---|
| Distro fragmentation | Support matrix with CI per entry |
| Isolation weaker than Apple VMs | Document isolation levels per provider; keep strict mode opt-in as today |

## Definition of done
- [ ] G6 criteria in [README.md](README.md#7-gates) shown in CI.
- [ ] Every Linux cell of the e2e matrix in [test-strategy.md](test-strategy.md) passes, happy and unhappy.
- [ ] Docs for Linux hosts updated.

**Open questions:** KVM versus Firecracker first; Podman support.
