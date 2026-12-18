# 11 Packaging and release

> **Phase:** P6 · **Status:** Not started · **Blocked by:** 08, 10 · **Blocks:** 12, 13, 14 · **Gate:** feeds G5
> **Primary sources:** `scripts/release.sh`, `release-artifacts.sh`, `build-app.sh`, `make-dmg.sh`, `notarize.sh`, `appcast.sh`, `install.sh`, `packaging/`, `npm/`, `Core/SelfUpdate*.swift`, `UpdateKey.swift`
> **Destination:** release scripts and CI; per-OS installers

## Goal
Produce signed, updatable artifacts for macOS, Linux and Windows from the Rust and Flutter builds without breaking existing installs.

**Non-goals:** changing the release cadence or channels.

## Keep / replace
| Item | Fate |
|---|---|
| Signing, notarization, DMG, appcast scripts | Kept; inputs change to the new bundle |
| `UpdateKey` and update signature verification | Kept: same key, same format, so old clients accept new updates |
| Homebrew formula and cask, `packaging/verify-signature.sh` | Kept; point to new artifacts |
| `npm/` wrapper packages | Kept; add `win32-x64` and `win32-arm64` |
| `build-app.sh`, `build-linux.sh` | Replaced by cargo and flutter builds |
| New | MSI (and winget), deb, rpm, AppImage or tarball |

## Interfaces and contracts
Update feed and signature format unchanged. Binary names `kinhin`, `kinhin-app`; install paths unchanged on macOS.

## Work breakdown
1. Build and sign macOS app bundle containing Flutter app, Rust daemon, CLI and helper. Exit: notarized DMG installs. Test: `install-test.sh`.
2. Update path: old Swift install updates to the new bundle through the existing appcast. Exit: upgrade preserves state and Keychain access. Test: upgrade test from the last Swift release.
3. npm and Homebrew packaging of Rust binaries. Exit: `npm i` and `brew install` run the new CLI. Test: `npm/test`.
4. Linux packages (deb, rpm, tarball) with systemd unit. Exit: install, upgrade, remove clean. Test: container-based install tests.
5. Windows installer (MSI) with service registration, signed. Exit: install, upgrade, uninstall clean. Test: Windows CI VM.
6. Release workflow producing all artifacts and the appcast. Exit: dry run produces the set. Test: release dry run in CI.

## Test migration
`scripts/install-test.sh`, `npm/test` extended; packaging smoke tests added per OS.

## Shadow, cutover and rollback
Ship the Rust CLI as an opt-in channel first. Rollback: appcast serves the previous Swift build.

## Risks
| Risk | Mitigation |
|---|---|
| Update key or signature format mismatch strands users | Keep the key and format; verify old clients against new feeds in CI |
| Windows signing cost and SmartScreen reputation | Start EV or Azure signing early; use winget and MSI |

## Definition of done
- [ ] Artifacts for the three OSes built and verified in CI.
- [ ] Upgrade from the last Swift release verified.
- [ ] Update feed unchanged for old clients.

**Open questions:** AppImage versus tarball for Linux; winget-only versus store listing on Windows.
