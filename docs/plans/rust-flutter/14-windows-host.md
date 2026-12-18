# 14 Windows host

> **Phase:** P8 · **Status:** Not started · **Blocked by:** 12 · **Blocks:** none · **Gate:** G7
> **Primary sources:** none in Swift (new platform); [windows-vms-apple-silicon.md](../windows-vms-apple-silicon.md) is separate and out of scope
> **Destination:** `kinhin-runtimes` providers, `kinhin-daemon` service and named-pipe RPC, MSI

## Goal
Run the fleet on a Windows host with at least one provider and ship Flutter on Windows.

**Non-goals:** Windows guests on Apple Silicon (a later Rust provider, built after G5).

## Keep / replace
| Item | Fate |
|---|---|
| Docker provider with Windows or Linux containers | Reused |
| New: Hyper-V or WSL2 provider | Added behind the `Runtime` trait |
| Credential backend: Credential Manager | From [03](03-core-config-state.md) |
| Windows service and named-pipe RPC | New in `kinhin-daemon` |

## Interfaces and contracts
RPC identical, transport is a named pipe with ACLs equal to the Unix socket's `0600` rule; config paths under `%LOCALAPPDATA%`.

## Work breakdown
1. Support matrix (Windows 10, 11, Server) and CI images. Exit: documented, CI on one client and one server. Test: CI.
2. Named-pipe RPC and Windows service. Exit: contract suite green on Windows. Test: contract suite.
3. Process and path handling differences (shell, signals, file locking). Exit: core parity suites green. Test: `kinhin-core` suite on Windows.
4. Docker-backed fleet on Windows. Exit: jobs run. Test: Windows e2e.
5. Hyper-V or WSL2 provider: spike then implement. Exit: conformance green. Test: provider conformance suite.
6. MSI, winget and the Flutter Windows app. Exit: clean install and upgrade; app runs. Test: packaging smoke tests.

## Test migration
Windows variants of the contract, conformance and packaging suites are new.

## Shadow, cutover and rollback
New platform; beta first. Rollback is not shipping.

## Risks
| Risk | Mitigation |
|---|---|
| Licensing and image availability for Windows guests | Scope to runners on the host and containers first |
| Antivirus and SmartScreen friction | Signing plan from [11](11-packaging-release.md) |

## Definition of done
- [ ] G7 criteria in [README.md](README.md#7-gates) shown in CI.
- [ ] Docs for Windows hosts written.

**Open questions:** Hyper-V versus WSL2 first; whether Windows guests on Windows hosts are in G7.
