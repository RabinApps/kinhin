# Contributing

kinhin is built by one developer with a bunch of help from AI. Bug reports, feature requests and pull requests are welcome. `swift build` and
`swift test` need no VMs or network. The package layout is in [docs/architecture.md](docs/architecture.md).

Everyone taking part is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

Not writing code? You can also [add your project to the list](docs/used-by.md) of who uses kinhin, or
[support the project](docs/support.md).

Single Swift package (Swift 6.2 tools, Swift 6 language mode / strict concurrency, macOS 15+): `KinhinKit` (engine
library), `kinhin` (CLI), `kinhin-app` (AppKit menu bar app; `AppState/` holds the `@Observable`
`FleetController`/`UpdateController`, and the main window, tabs, forms, wizard, Diagnostics and Logs are SwiftUI hosted
in one `NSHostingView`, see `Sources/kinhin-app/UI/SwiftUI/`).

## Requirements

Full Xcode 26 or later (Swift 6.2+), not only the Command Line Tools: `swift test` needs XCTest, which ships with
Xcode. If the build stops with `unable to resolve module dependency: 'XCTest'`, point the toolchain at Xcode:

```bash
sudo xcode-select -s /Applications/Xcode.app    # or: export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

A standalone swift.org or mise toolchain works only together with Xcode's SDK for the same reason. The self-hosted CI
runner is a kinhin-provisioned Tart VM, so its base image must include Xcode (for example
`ghcr.io/cirruslabs/macos-tahoe-xcode:latest`); see [Toolchains](docs/toolchains.md). The CI "Check toolchain" step
fails fast with this hint.

## Build, test, format

```bash
scripts/check.sh                  # everything CI runs, in one command, failing fast (build, test,
                                  # format lint, l10n lint, docs lint, docs-sync --check, skills lint,
                                  # installer tests, npm package tests)
scripts/check.sh --fast           # same, skips the ~2 min test run — iterate with this
scripts/check.sh --rust           # only the Rust workspace; see "Rust" below
swift build
swift test                        # ~3100 XCTest tests, ~5 min with --parallel; no VMs or network needed
scripts/tsan.sh                   # ThreadSanitizer run (serial); recipe below
scripts/e2e.sh                    # end-to-end suite against real forges and runners; see docs/e2e-testing.md
scripts/e2e-forges-setup.sh all   # create the Buildkite, Bitbucket and Azure DevOps e2e fixtures and their CI secrets; see docs/e2e-hosted-forges.md
scripts/e2e-mac-setup.sh check    # set up the dedicated e2e Mac (check, create-user, prepare, register; --dry-run); see docs/e2e-runner-mac.md
scripts/e2e-token-expiry.sh        # open an issue for any hosted-lane e2e token expiring soon; runs weekly in CI with the repo's
                                  # KINHIN_E2E_*_TOKEN_EXPIRES variables. Locally, export them first and add --dry-run, or run the workflow
scripts/l10n-lint.sh              # String Catalog vs. the app's sources; --sync adds/drops entries
scripts/dev-run.sh                # debug app, signed with a stable identity so Keychain "Always Allow" survives rebuilds
swift package --disable-sandbox dev   # same, as a SwiftPM command plugin (Plugins/Dev)
scripts/dev-run.sh --env-tokens   # debug app with tokens from env vars (.env.dev) instead of the Keychain
```

**Always run the debug app from a terminal.** Do not run `scripts/dev-run.sh` via
launchd (`launchctl submit`), an Xcode scheme, or any other process supervisor.
launchd restarts the script every time the app exits, creating an infinite loop.
The script now detects non-terminal runs (no TTY) and exits with an error instead.
If a restart loop ever gets going, run `launchctl remove kinhin-dev-app` to stop it.

`scripts/dev-run.sh` signs the build with a stable identity (your first Apple Development certificate, or
`CODESIGN_IDENTITY`) so the Keychain's **Always Allow** answer survives rebuilds instead of prompting after every one.
Extra arguments go to the app, e.g. `scripts/dev-run.sh -kinhin.autoStartFleet NO` overrides the auto-start preference
for that run only. `swift package --disable-sandbox dev` does the same from the repo root (the sandbox must be off
because it signs and launches the app); arguments pass through.

With `--env-tokens`, forge tokens are read from environment variables (`KINHIN_TOKEN_GITHUB`, `KINHIN_TOKEN_GITEA`, …,
and `KINHIN_TOKEN_<ACCOUNT>` for named accounts, upper-cased with non-alphanumerics as `_`), loaded from a gitignored
`.env.dev` (copy `.env.dev.example`). The same works for the CLI: `KINHIN_TOKEN_STORE=env KINHIN_TOKEN_GITHUB=… swift
run kinhin auth status`. Tokens typed into the app in this mode last for that run only. It exists only in debug builds;
release builds always use the Keychain.

```bash
swift format lint --strict -r Sources Tests
swift format format -i -r Sources Tests
bash scripts/skills-lint.sh       # skills/*/SKILL.md frontmatter + command drift (in check.sh too)
bash scripts/warnings-check.sh     # clean build of Sources/Tests; fails on any compiler warning (in check.sh and CI too)
bash scripts/rules-lint.sh        # try!, as!, force unwraps, locks, uncommented try?, files over 450 lines (in check.sh too)
bash scripts/install-test.sh      # install.sh against a fake signed release in temp folders; needs OpenSSL 3 or newer
node --test npm/test/*.test.js    # builds the npm packages from a fake release and runs them
```

**Which CI jobs a PR runs.** `scripts/ci-changes.sh` (table-tested by `scripts/ci-changes-test.sh`, which `check.sh` runs)
picks the Swift work from the changed files. A PR that touches only `docs/`, `website/`, `skills/`, `video/`, `design/`,
`npm/`, `packaging/`,
the Rust workspace, `Tests/E2E`, a workflow other than `ci.yml` or Markdown skips the Swift jobs (except the few files tests read from the repo, such as `video/themes`, `video/music` and `docs/telemetry`, which run everything); one confined to `Sources/kinhin` + `Tests/KinhinCLITests` or `Sources/kinhin-app`
+ `Tests/KinhinAppTests` runs only that test target (`swift test --filter`), and an app-only one skips the Linux jobs; anything else (KinhinKit, `KinhinTestSupport`,
`Package.swift`, `scripts/`, `.github/workflows/ci.yml`, an unrecognized path) runs everything. Pushes to `main`/`develop`, the nightly run and
manual dispatches always run everything. The same script also gates the non-Swift work: the `npm` job runs only for `npm/`,
`packaging/` or an unrecognized path, and the docs job's rules lint, video suite and script tests run only when Swift, `video/`/`docs/`
or `scripts/`/`.github/` changed, so a `website/`-only PR runs the cheap lints and `website-check.sh`. The `gate` job is the one to require in branch protection: it passes when jobs are
skipped and fails when any job fails. When you add a test target, a new top-level directory, or a test that reads a file from the repo, update the mapping and its test.

Formatting is configured in `.swift-format` (4 spaces, 120 columns). Run the formatter before committing; CI lints with `--strict`.

### Clean up after use

Always remove what you create once you are done with it. This is a gate: a change is not done while its files are still
lying around.

- **Tests** delete their temporary files, folders, VMs, containers, users, Keychain items and launchd jobs in `tearDown`,
  `defer` or `addTeardownBlock`, also when the test fails. Use a unique name, so a run never removes another's files.
- **Scripts** make temporary files with `mktemp` and remove them in `trap ... EXIT`.
- **kinhin itself** removes what a job or task leaves, and checks that it is gone. If something is left, fail or log it;
  do not discard the error.
- **By hand or as an agent**, delete scratch scripts, logs, test VMs (`tart list`), containers and images you made. Before
  you finish, `git status` shows only files that belong to the change.

Delete only what you made. Leave anything you do not recognize, and ask its owner.

### ThreadSanitizer testing (scripts/tsan.sh)

Run `scripts/tsan.sh` when touching shared state, actors/locks, or anything `nonisolated(unsafe)`.
The script is `swift test --sanitize thread` (debug, ~5–10 min) and never `--parallel`:

- **Serial only.** Under TSan, `--parallel` makes the worker bundles collide on the tests' fixed
  temp paths (e.g. two suites writing the same file in a shared temp dir): suites fail at
  random, and the default target can exit 0 while other bundles are still mid-run. Serial is the
  only stable mode.
- **Exit code ≠ test result.** TSan aborts the run at exit the moment it holds a report, so a
  target whose tests all pass still exits 1. Read the script's summary: test failures with no
  sanitizer reports are a regression; reports mean a race, and the script fails on any report —
  there is no tolerated-race list. The stubs that swap global behavior across threads
  (`StubProtocol.handler`) keep their storage behind a `Mutex`, which is what keeps the run
  clean; give any new test global the same treatment instead of `nonisolated(unsafe)`.

### Demo videos and screenshots (video/)

A debug build can replay a scripted fleet (`KINHIN_DEMO=launch`) so the app can be screen-recorded with no forge, token or
VM, and `video/` builds narrated videos from a config file with open-source tools, in a container: one command
(`video/scripts/build.sh --container`), themes, formats, a dozen examples ([gallery](docs/video-gallery.md)). Its unit tests
run in `scripts/check.sh` (`video/scripts/test.sh --smoke` builds real videos); an opt-in CI workflow can build them on
releases and pull requests ([docs/ci-video.md](docs/ci-video.md)). See [docs/making-a-video.md](docs/making-a-video.md) (kinhin's own video) and [docs/videos-for-your-project.md](docs/videos-for-your-project.md) (the suite for any product).

### Daemon contract suite (Tests/Contract)

`node --test Tests/Contract/*.test.mjs` drives [docs/rpc-protocol.md](docs/rpc-protocol.md) against a real debug daemon
with a fake tart and forge; `scripts/check.sh` and CI run it (about 2.5 minutes). It tests the Swift daemon or the Rust one. Change the protocol, the document and
the suite together. See [Tests/Contract/README.md](Tests/Contract/README.md).

### CLI goldens (scripts/golden)

`node --test scripts/golden/*.test.mjs` runs the debug binary inside macOS `sandbox-exec` and compares every command's
and `--json` shape's output and exit code with `scripts/golden/expected/`; `scripts/check.sh` and CI run it. A new
command or `--json` flag fails it until it has a case. After a deliberate output change, rerun with
`KINHIN_UPDATE_GOLDEN=1` and review the diff. See [scripts/golden/README.md](scripts/golden/README.md).

### End-to-end tests (scripts/e2e.sh)

`swift test` proves kinhin agrees with its fakes; `Tests/E2E` proves the fakes agree with reality. It is a **separate
Swift package** (Swift Testing, driving the real `kinhin` binary) so `swift test` and `scripts/check.sh` never load it,
and it is **not part of per-PR CI**: it runs real forges in containers and real jobs in real guests on a dedicated Mac
(`.github/workflows/e2e.yml`). **Run `scripts/e2e.sh` in CI, not on your own machine.** Local runs are the exception: only when the user asks for a
specific local test, and then with `KINHIN_E2E_LOCAL=1` (the script refuses to run otherwise). Start the
`e2e.yml` workflow by hand (`workflow_dispatch`, with the tier you need) and read the run's logs. The suite boots
containers and VMs, drives the Docker daemon and runs jobs on the Mac it is on, so a local run can disturb your fleet
and your Docker setup. The quick tier needs no Docker, but it still runs in CI. See
[docs/e2e-testing.md](docs/e2e-testing.md) for the tiers, switches and what each suite proves.

- **A fake that disagrees with the real thing is a bug in the fake.** When an e2e run finds one, fix the product, then
  fix the unit test that pinned the wrong behavior, and add a regression test at the unit level too.
- **Adding a forge or a CLI command** fails `CoverageTests` until you classify it there. That is the point.
- The e2e suite sandboxes itself with `KINHIN_SUPPORT_DIR` (support files, daemon socket) and the debug-only
  `KINHIN_TOKEN_STORE=env`; it never touches your real config or Keychain.
- The e2e Mac is set up with `scripts/e2e-mac-setup.sh` (a standard macOS account, the tools, the runner and its login
  item, with `--dry-run` on every step); [docs/e2e-runner-mac.md](docs/e2e-runner-mac.md) has the steps and the
  security settings the repository needs before a runner may live on it.

### Mobile release tooling (scripts/mobile-e2e.sh)

`kinhin mobile init` scaffolds fastlane into an iOS, Android, Flutter, React Native, Expo, Capacitor, Kotlin Multiplatform or .NET MAUI project. Its Swift code lives in
`Sources/KinhinKit/Mobile/`, and its templates are embedded there. After any change under `templates/mobile/`, run
`python3 scripts/mobile-templates-embed.py` and commit the regenerated `MobileTemplates.swift`; `MobileScaffoldTests` fails
if the two drift. `swift test` covers the scaffolding.

`scripts/mobile-e2e.sh` checks the whole flow on a clean copy of the working tree's `examples/` (committed or not, so run it
before you commit). Without flags it needs Ruby 3.2+ (set `RUBY_BIN` if it is not on the usual path), and it builds the
`kinhin` binary with `swift build` if the binary is missing. `--with-builds` also needs JDK 17 (for `jarsigner` too), an
Android SDK (`ANDROID_HOME`), Xcode, XcodeGen, Flutter, and for the React Native and Expo steps `npm` and CocoaPods. It is
slower, since it builds each example. Nothing is uploaded and no store credentials are read. Regenerate the examples with the CLI after a template change
(`kinhin mobile init --force examples/<app>`), or the drift stage fails. The reference is
[docs/mobile-fastlane.md](docs/mobile-fastlane.md).

## Linux

The engine (`KinhinKit`) and the CLI also build on Linux, where jobs run in Docker. The menu bar app, Tart, Apple
`container`, host mode and window recording are macOS only, and `Package.swift` leaves the app targets out there.
Release binaries (arm64 and x86_64) start with v0.0.1-beta-10; the user guide is
[Install](docs/install.md#linux). `scripts/build-linux.sh <version>` builds a release archive, in Docker when run
on a Mac; `Version.swift` must already name that version. CI tests Linux on arm64. The unit tests also pass on x86_64
(Ubuntu 24.04, Swift 6.3), except the three `RPCHostile*` suites, which were not part of that run.

Build and test in the official Swift image, from the repository root (a named volume keeps Linux build products apart
from your Mac's `.build`):

```bash
docker run --rm --init -v "$PWD":/src -v kinhin-linux-build:/src/.build -w /src \
  swift:6.3-noble \
  bash -c 'apt-get update -qq && apt-get install -y -qq curl libsqlite3-dev && scripts/linux-test.sh'
```

- A test names the host it describes (`host: .macOS()` or `.linux`, from `KinhinTestSupport`), so the same suite runs
  on either OS without an environment variable. Code that reads the machine itself takes `HostFacts.current()`.
- CI runs `scripts/linux-test.sh --linux-host`: a few suites as a real Linux host. A test about one platform must name
  it (`isMacOS`, `isMacOSHost`, `SandboxHost.mac()`) rather than take the host's. What kinhin decides by itself on Linux
  goes in `LinuxHostDefaultsTests`.
- Guard Apple-only code with `#if canImport(…)`; ask `RuntimeID.isAvailable(on: host)` with the host you were given
  before offering a runtime.
- Tokens go in an owner-only, unencrypted file (`TokenFile`), and `KINHIN_TOKEN_<NAME>` variables override it.
- `kinhin daemon install` writes a systemd user unit instead of a LaunchAgent.
- XCTest on Linux can lose the timer it waits on and stop for good; `Tests/CLinuxTestWake` wakes the main run loop so it
  doesn't. It rides along with `KinhinTestSupport`, so a new test target must depend on that.
- On a socket, read with `availableChunk()`, not `availableData`, which crashes on Linux when the peer resets.
- In tests, wait for a child with `waitForExit()`, not `waitUntilExit()`, which on Linux can never return.
- Launch children with `runWithClearSignalMask()`, not `run()`: on Linux a child otherwise ignores SIGTERM.
- Read subprocess pipes with `readPipe`, never `readabilityHandler`: on Linux it can miss end-of-file.

## Rust

The Rust rewrite is the Cargo workspace in `crates/`. Its design and coding rules are in
[docs/plans/rust-flutter/rust-core.md](docs/plans/rust-flutter/rust-core.md).

You need [rustup](https://rustup.rs) and Node 22 or newer. rustup installs the compiler that `rust-toolchain.toml` names.
The gate also needs `cargo-llvm-cov`, `cargo-nextest` and `cargo-deny`:

```bash
scripts/rust-check.sh --install-tools          # once: builds the tools at the versions CI uses
scripts/rust-check.sh                          # everything CI runs; scripts/check.sh --rust does the same
scripts/rust-check.sh --fast                   # skips the tests and the coverage gate; iterate with this
scripts/rust-check.sh --package kinhin-core    # lints and tests one crate
scripts/rust/cross-clippy.sh x86_64-pc-windows-msvc    # lints for another system (rustup target add it first)
cargo llvm-cov clean --workspace               # when the gate reports covered code after a change of dependencies
```

- `scripts/check.sh` also runs this gate when `cargo` is installed. CI runs it on Linux, macOS and Windows
  (`.github/workflows/rust.yml`). On Windows, run it in Git Bash from a clone made with `core.autocrlf` off.
- **Coverage is 100%.** Every line, function and region must run in a unit or integration test, on each system that
  compiles it. The gate prints the file and line of what never ran. A region that runs in only one copy of a generic
  function counts as run.
- Test code inside `src/` counts too, so do not compute a value inside an assertion message: it runs only when the
  assertion fails. Files in `tests/` do not count.
- Only generated code may be left out, with a reason, in `crates/coverage-exclusions.json`. The gate refuses any other
  path. If a line cannot be reached, change the code so that it does not exist.
- A new dependency between two crates needs a line in `crates/allowed-dependencies.json` and in the table in the design.
  Any crate may use `kinhin-testkit` in `[dev-dependencies]`, and nowhere else.
- A debug build of the Rust `kinhin` runs the `docker` that `KINHIN_DOCKER_PATH` names, so that a test can bring a fake one.
  Release builds ignore the variable.
- **Tests never touch the real `tart`, `container` or `docker`** of the machine: in a test they look as if they were not
  installed, and starting one ends the test with exit code 70 (`crates/kinhin-core/src/runtime_guard.rs`). Put a fake in a
  temporary folder. Mark a test that needs the real one `#[ignore]` and give it a script that runs it with `--ignored`.
  Code that starts a program without `SystemRunner` calls `runtime_guard::check_start` first.
- `scripts/rust/live-test.sh` runs real jobs: it starts a throwaway Gitea or Forgejo, builds a runner image, drives the real
  the Rust `kinhin` through crashes, a full disk and a missing server or Docker (`crates/kinhin-cli/tests/live`), and removes
  what it made. Run it after a change to jobs, containers or state files. It needs Docker and takes about seven minutes;
  as root on Linux it also covers the full disk and `isolation: strict`, which are otherwise skipped with a message. Its
  first lines list the options, such as another server image or a single scenario. After a change to how kinhin talks to
  the server, run it on Gitea and on Forgejo 11 and 15: 11 has no list of runners. One scenario sends telemetry to a real
  OpenTelemetry Collector.
- `scripts/rust/gitlab-live-test.sh` does the same with a throwaway GitLab, in Docker, under `isolation: strict` and in host
  mode with the runner that kinhin downloads. Run it after a change to `crates/kinhin-forges/src/gitlab` or to GitLab's
  scripts in `crates/kinhin-bootstrap`. It needs Linux, root, 5 GB of memory and about ten minutes.
- `scripts/rust/sandbox-test.sh` attacks the real sandbox for tasks (`crates/kinhin-features/tests/sandbox_live`) with decoys
  that it makes itself. Run it after a change to `crates/kinhin-features/src/sandbox`. It needs Linux and the programs in
  [the guide to tasks](docs/tasks.md#sandboxed-runs-on-linux). Its first lines list the options.
- `scripts/rust/sandbox-mac-test.sh` does it on a Mac that is there for tests, such as a VM: see
  [the plan](docs/plans/rust-flutter/09-macos-helper.md#the-sandbox-tests-on-a-mac).
- `scripts/rust/outside-test.sh` runs steps with a runner that stays outside its containers, as strict Bitbucket has it on Linux
  (`crates/kinhin-cli/tests/outside`): the real bubblewrap, Landlock, `fuse2fs` and Docker, and stand-ins for Bitbucket's server
  and runner. Run it after a change to `crates/kinhin-outside`. It needs root. Its first lines list the options.
- `scripts/rust/container-test.sh` runs the Apple container runtime over the real `container` of a Mac: its life cycle, a strict
  container with its firewall and its own network, and what strict refuses. Run it after a change to
  `crates/kinhin-runtimes/src/apple` or `firewall`. It needs Apple silicon, macOS 26 and a started container system. It
  passed on macOS 27 on 2026-12-24.
- `KINHIN_TART_IMAGE=NAME scripts/rust/tart-test.sh` does the same for the Tart runtime over the real `tart`. Run it after a
  change to `crates/kinhin-runtimes/src/tart`. It needs Apple silicon, Tart and Softnet. Nobody has run it yet: it was
  written on Linux.
- `unsafe` is not allowed. Each crate root starts with `#![forbid(unsafe_code)]`.
- `deny.toml` lists the licenses a dependency may have. Two versions of one crate give a warning.

## Flutter app

The Flutter app is in `app/`. How it is put together, and how to add a page, is in
[docs/plans/rust-flutter/flutter-architecture.md](docs/plans/rust-flutter/flutter-architecture.md).

You need the [Flutter](https://docs.flutter.dev/install) version that `app/pubspec.yaml` names, and on Linux `clang`,
`cmake`, `ninja-build`, `pkg-config` and `libgtk-3-dev`.

```bash
cd app && KINHIN_DEMO=running flutter run -d linux   # a fleet in memory; or -d macos, -d windows
scripts/app-check.sh                                 # everything CI checks; scripts/check.sh --flutter does the same
scripts/app-check.sh --fast                          # skips the tests and the coverage gate; iterate with this
scripts/app-check.sh --build                         # also builds the app for this system, as CI does
```

- `KINHIN_DEMO` takes `running`, `idle`, `paused`, `stopped`, `unreachable` or `setup`, in a debug build only. `launch` and
  the path of a `.json` file play a script, as in the SwiftUI app. A demo that does not exist shows why and never the real
  fleet. Without the variable the app looks for the daemon on this machine.
- `scripts/check.sh` also runs this gate when `flutter` is installed. CI runs it on Linux, macOS and Windows
  (`.github/workflows/app.yml`).
- **Coverage is 100% of the lines in `app/lib`.** Only generated code may be left out, with a reason, in
  `app/coverage-exclusions.json`. A small file that only macOS and Linux use may be left out on Windows alone, as
  `{"windows": "reason"}`; the other two systems still count it. The first line of a `const` constructor never counts,
  because the compiler runs it.
- After changing a string in `app/lib/i18n/`, run `dart run tool/import_translations.dart` and `dart run slang` in `app/`,
  and commit what they write. A test fails until every language has the string; translate what the import did not find
  (see [Text](docs/plans/rust-flutter/flutter-architecture.md#4-text-slang)).
- UI changes start in `design/kinhin-flutter.fig`; see [design/src/flutter/README.md](design/src/flutter/README.md).

### Packages of the Flutter app

`scripts/app-package.sh` builds the app and the Rust CLI and packs them, with the CLI beside the app: a tar archive, a deb and
an rpm on Linux, a disk image on macOS, an MSI on Windows (from Git Bash). They go to `dist/app-packages/`. None is released:
the Swift app is.

```bash
sudo apt install dpkg-dev patchelf rpm          # Linux, besides what building the app needs
scripts/app-package.sh                          # the version of Version.swift; --version X.Y.Z for another one
scripts/app-package.sh --pack                   # packs the last build again
scripts/app-package.sh --repack 99.0.0 --out dist/newer     # the same files as a newer version, to test an upgrade
scripts/app-package/linux-test.sh dist/app-packages dist/newer          # installs, upgrades and removes them in containers
scripts/app-package/macos-test.sh dist/app-packages/<file>.dmg X.Y.Z    # on a Mac; installs nothing
scripts/app-package-test.sh                     # tests the scripts, without building; scripts/check.sh runs it too
```

- `scripts/app-package/windows-test.ps1` installs the MSI on the machine it runs on, so it refuses to run outside CI without `-Force`.
- The workflow **App packages** (`.github/workflows/app-packages.yml`) does all this on the three systems and keeps the packages for
  three days. It starts when the packaging changes on `feat/rust-rewrite`, or by hand:
  `gh workflow run app-packages.yml --ref feat/rust-rewrite`.
- A package needs at least the C library of the system that built it, so one from a new Linux does not install on an older one.
- `app/tool/make_icons.sh` makes the icons. What signs the macOS app, and the switch to the id of the Swift app, are at the top
  of `scripts/app-package/macos.sh`; the decisions are in
  [the plan](docs/plans/rust-flutter/11-packaging-release.md#the-packages-as-they-are-built-now).

## Layout

- One primary type per file, named after the file. Small, tightly related types (an error enum, a DTO) may share it. Extensions that add a concern go in `Type+Concern.swift`.
- Files over ~400 lines are a smell: split by responsibility (model / parsing / IO / UI), not by line count.
- `KinhinKit` is grouped by domain (`Core`, `Config`, `Fleet`, `Forges`, `Runtimes`, `Sandbox`, `Images`, `Setup`, `Update`, `Cache`, `Benchmarks`). It has no AppKit dependency. UI code lives only in `kinhin-app`.
- Docs: `docs/` is the single source for the guides and for the website. The site (`website/`, a Next.js app served by a Cloudflare Worker through OpenNext) reads `docs/` in place at build time (`website/scripts/content/`; the route table is `routes.ts`) and rewrites GitHub-style relative links (`links.ts`). Edit a guide once, in `docs/`. `website/` holds only site-only pages (quick start, config, troubleshooting, CLI, home). A new `docs/` page is published by default (add it to the sidebar), or add it to `unpublished` in `website/scripts/content/routes.ts` to keep it GitHub-only. The sidebar lives in `website/site.config.ts`. Check with `scripts/website-check.sh`, which fails on dead links. The content step also writes a markdown copy of every page plus `llms.txt` and `llms-full.txt` (into `website/.generated/`, never committed). They are served as `<page>.md`, as `Accept: text/markdown` on the page URL, and at `/llms.txt`, and follow the sidebar, so a new page shows up once it is listed there. Per-forge API notes live in `docs/forges/`. Adding a forge? Follow [docs/adding-a-forge.md](docs/adding-a-forge.md).
- Kit tests mirror the source folders (`Tests/KinhinKitTests/Config/…`); one test class per file, named after its subject (no grab-bag `MiscTests`).
- Shared doubles live in the `KinhinTestSupport` target (`Tests/KinhinTestSupport`): `FakeShell` (queued responses, `failOn`/`failAll`, records `calls`), `FakeTart`, `FakeGitHub`, `FakeGitea`, `FakeGitLab`, `FakeSSH`, `DockerFakingShell` (stateful `docker ps/run/start/rm`, queued `ps`/`exec` answers), `StubProtocol`, `makeTestStore()`/`makeTestConfig()`. Import it with `@testable import KinhinTestSupport`. Only keep a private double in a test file when it models behavior specific to that test (e.g. `KeygenShell`, the recording shell `GuestSSHKeyTests` needs).
- Every shared double gets a contract test in `Tests/KinhinKitTests/TestSupport/` named `<Double>ContractTests`, pinning the fake to the real implementation it stands in for: forge fakes run against the real client over `StubProtocol` (same requests, same error cases, same read shapes), `FakeShell` against the real `Shell` over `/bin` tools. The point is drift detection — when the real implementation changes behavior, the contract test fails instead of the fake silently staying stale. Adding a new double to `KinhinTestSupport`? Add its `<Double>ContractTests` in the same change. The rule extends to doubles outside `KinhinTestSupport`: any private double that impersonates a real implementation (a faking shell, an app-service fake) gets a `<Double>ContractTests` in its own test target — see `FakeDockerContractTests` and `FakeFleetServingContractTests` (`Tests/KinhinAppTests/`) and `KeygenShellContractTests` (kit). Spies and fault injectors that only observe or break one test stay private and are asserted by the suite they serve.
- `KinhinTestSupport` is testable-only: release builds must name their products (`swift build -c release --product kinhin-app`).

## Skills

`skills/<name>/SKILL.md` files are shipped product surface — the agent skills for _using_ kinhin — published through
`.claude-plugin/plugin.json`, with `.claude-plugin/marketplace.json` making the repo a one-command Claude Code
marketplace (`claude plugin marketplace add RabinApps/kinhin`). They are not contributor docs (those live in `docs/`);
edit them only when the CLI or a workflow an agent needs changes.

- The frontmatter `name:` must equal the directory name, and `description:` must be non-empty: that line is what an
  agent's skill matcher reads to decide when to load the skill, so it must name the situations, not the commands.
- Every backticked `kinhin <command>` must be a command the CLI actually routes and the help screen documents.
  `bash scripts/skills-lint.sh` fails on drift (it runs in `scripts/check.sh` and the CI docs job). A renamed command
  updates `CommandCatalog.swift` and the skill in the same change.
- Keep the existing style: defer to `kinhin help` when the page and the CLI disagree, and keep the confirm-before-
  destructive-op rules (`cleanup --yes`, `reset`) that keep agents from wiping a user's machine.

## CLI commands

Every command, alias and flag the `kinhin` binary accepts is declared once, in
`Sources/kinhin/Commands/Spec/CommandCatalog.swift` (`CommandSpec` / `FlagSpec`). The resolver parses and validates
against that table (an undeclared command, subcommand or flag is a usage error with a "did you mean"), and the same table
generates `kinhin help`, each `kinhin <command> --help` page and the skills-lint vocabulary.

- **Adding a flag or command:** declare it in the catalog first, then read it in the command body. A test
  (`CommandCatalogTests`) fails when a body reads a flag the catalog does not declare. Keep an old spelling working as a
  hidden alias (`aliases:` / `hidden: true`) instead of removing it; scripts and skills depend on them.
- **Help text:** summaries are one line (about 60 characters) and every help line fits 100 columns. Put long explanations in
  the `docs/` page the command's `docs:` field names, not in the help. After changing the catalog run
  `KINHIN_UPDATE_GOLDEN=1 swift test --filter HelpRendererTests` to refresh `scripts/golden/cli-help.txt` (the copy
  `docs-sync.sh` and `skills-lint.sh` read, since they run without a Swift toolchain), then `scripts/docs-sync.sh`.
- **Exit codes, one rule** (`ExitRule`, `CLIExit`): 0 healthy or done, 1 needs attention (no daemon, a failing check, a token
  not ready), 2 usage error, then 3 config, 4 runtime, 5 auth. A command that reports a state (`status`, `stop`, `pause`,
  `resume`, `setup status`, `auth status`, `doctor`) derives "healthy" from its document and ends through
  `ExitRule.finish(healthy:)`. Do not invent a per-command rule.
- **Machine output:** print documents with `emitJSON(_:)` (one encoder: pretty, sorted keys; opt into `.iso8601` dates only
  for documents that always had them). Under `--json` a failure is `{"error": …, "code": …}` on stdout (`ErrorReporter`),
  so a script parsing stdout always gets JSON. `--quiet` (state commands) prints nothing and leaves the exit code as the
  answer.
- **Secrets:** never take a token as an argument in new code. `auth set|add` read it from the hidden prompt or
  `--token-stdin`; `--token X` stays only as a hidden, warned legacy form.
- **Bare `kinhin`** prints the setup status and the single next step (`BareStatus`, read-only); `kinhin help` prints the
  full screen.

## Style

- Use `// MARK: - Title` (with the dash) to separate sections in any file with more than one concern.
- Types are `UpperCamelCase`, everything else `lowerCamelCase`. YAML/JSON keys that are snake_case are mapped with explicit `CodingKeys`; do not leak snake_case into Swift property names.
- Access control defaults to `internal`. Mark `public` only what `kinhin` or `kinhin-app` actually imports. Tests use `@testable import`.
- Classes are `final` unless subclassing is required. Prefer composition over subclassing view controllers.
- Concurrency: `async/await`. UI classes are `@MainActor` at the class level (no per-method repeats, no `MainActor.run` inside them). Sleep with `Task.sleep(for:)`. Do not add new `DispatchQueue`, semaphores, or raw `NSLock`; use `Mutex` or an actor.
- Never make a closure the value of a `Mutex` or `Locked` (`Mutex<(@Sendable () -> Void)?>`); put it in a small `struct` and guard that. Every `withLock` on a bare closure, even a plain read, stores it back with one more wrapper around it, so calls go ever deeper until the stack overflows.
- **Build with CI's compiler in mind.** CI uses Xcode 26.5 (Swift 6.3.x); a newer Xcode here accepts code that CI's compiler rejects or crashes on. Two patterns have bitten: a local `let x = Mutex(...)` that a `Task` or `addTask` closure captures while the enclosing task also uses it (`SendingClosureRisksDataRace`: use `Locked` from `KinhinKit` instead, it has the same `withLock`), and handing a main-actor method to a SwiftUI `Binding(set:)` or similar as a function value, which crashes IR generation (write `{ method($0) }`). Swift 6.3's default (native) build system only copies a String Catalog instead of compiling it, so plural forms are missing and the localization tests fail; every build and test command here passes `--build-system swiftbuild` (Swift 6.4 already defaults to it). Run the CI `test` job on your branch (Actions → CI → Run workflow) before assuming a green local build is green. The causes and fixes of each CI failure we have hit are in [Troubleshooting](website/guide/troubleshooting.md#building-kinhin-and-ci-failures-for-contributors).
- Logging goes through `Log` (`Log.info/warn/error`) with a subsystem tag. No `print` in `KinhinKit` or the app; the CLI uses `print` only for command output on stdout.
- Dependencies (shell, HTTP session, keychain, paths) are injected through protocols with a production default, so they can be faked in tests.

## Error handling

- Functions that can fail `throw`. Do not return `nil`/`false`/`[]` to mean "it failed".
- Each domain has one error enum conforming to `LocalizedError` with a user-readable `errorDescription`. Add cases to
  it instead of creating a new enum per file. The sanctioned error types, by domain:
  - Config: `ConfigError` (load/parse), `ConfigEditError` (every config editor).
  - Images and runtimes: `ImageError` (all image preparers), `TartError`, `ContainerManagerError`, `RuntimeWatchError`,
    `RuntimeInstallerError`.
  - Forges: `ForgeAPIError` (HTTP failures from the shared `ForgeTransport`), `GitHubError` (the GitHub REST and
    scale-set clients and the scale-set listener), and `GiteaError`/`GitLabError`/`BuildkiteError`/`AzureDevOpsError`/
    `BitbucketError` for each forge's non-HTTP problems (bad instance URL or scope, missing token scopes, unknown pool).
  - Fleet: `EngineError` (also the app's fleet-access errors), `RPCError`, `Daemon.DaemonError` (nested in `Daemon`,
    declared in `Daemon+Error.swift`), `BenchmarkError`.
  - Sandbox: `SandboxError`.
  - Core: `ShellError`, `KeychainTokenStore.TokenError` (`Core/TokenStore.swift`), `StorageProblem` (a configured
    storage path whose volume is not ready, `Core/StoragePreflight.swift`), `SelfUpdate.UpdateError` (`kinhin update`,
    declared in `Core/SelfUpdate.swift`).
  - Workflows: `WorkflowError`, `WorkflowRouteEditor.EditError`.
  - Video and mobile: `VideoError`, `MusicError`, `MobileScaffoldError`.
  - CLI (`Sources/kinhin`): `CLIError` (a failure with its exit code); the usage and route errors
    `MobileCommand.UsageError`, `RuntimesCommand.RouteError`, `WorkflowRoutePreFlight` and
    `WorkflowRouteAvailabilityProblem`; `RunCommands.ControlFailure`, `PipelineCommandError` and `MCPToolError`.
  - App (`Sources/kinhin-app`), whose messages are localized through the String Catalog and so stay out of
    `KinhinKit`: `LaunchAtLoginError`, and `ConfigNotAppliedError`/`ConfigPushFailure` (a saved config edit the
    running fleet could not take).

  A type private to one view or parser that never escapes it (`BaseImagePicker.ProblemText`, `DemoTimeline.Invalid`)
  is not a domain error and needs no entry.
- Best-effort work (cleanup, cache dirs, idempotent teardown) goes through `bestEffort`/`bestEffortAsync` (`Core/BestEffort.swift`), which logs the failure instead of hiding it. Retry transient network failures with `withTransientRetry`.
- `try?` is allowed only for genuinely best-effort work (cache cleanup, cosmetic reads) and carries a short comment saying why ignoring the failure is safe. If a failure changes what the user sees, handle it: log it and surface it.
- No `try!`, `as!`, or force unwraps (`!`) outside tests. Use `guard let` / `if let` or a single documented `preconditionFailure` for true invariants.
- Never swallow `CancellationError`; let it propagate.
- UI: show failures with `AlertKit.present(error:)` (modal) or the form's status label. Never leave a failed user action silent. Load config through `ConfigStore` so a parse error is shown instead of rendering an empty config.
- CLI: failures end through `fail(_:exit:)` or `fail(error)`; `CLIExit` gives the exit code (1 generic, 2 usage, 3 config, 4 runtime/engine, 5 auth), classified from the error via `ErrorCategory` (KinhinKit). Errors and warnings go to stderr; stdout carries only command output (so `--json` stays parseable).

## Dev environment

`https://dev.kinhin.dev` is the site built from `develop` and deployed by the Docs workflow (`.github/workflows/docs.yml`) as the Worker
`kinhin-site-dev` (the `dev` environment in `website/wrangler.jsonc`). It is for reviewing changes before they reach `main`, and it is
closed to the public in two layers: **Cloudflare Access** in front of the hostname, and a second check in the Worker
(`website/worker.ts`, `website/src/lib/access.ts`) that refuses any page request without a valid Access token (403; 503 if Access is
required but not configured, so it never runs open). Every page it serves is `noindex, nofollow`. Static files such as `/_next/static` are
served by Cloudflare's assets layer without running the Worker, so they rely on Access alone.

One-time setup (needs a Cloudflare account with Zero Trust enabled and a team domain chosen):

1. Create an API token with **Account: Access: Apps and Policies Edit**, **Access: Service Tokens Edit**, **Access: Organizations, Identity
   Providers and Groups Read**, plus the Workers and zone permissions the deploy needs (**Workers Scripts: Edit**, **Workers Routes: Edit**,
   **Zone: Read**, **Zone: DNS Edit** for the `kinhin.dev` zone). Put it and the account id in the repository secrets
   `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`.
   Check them before the first deploy: `CLOUDFLARE_API_TOKEN=… CLOUDFLARE_ACCOUNT_ID=… node website/scripts/check-cloudflare.mjs` (read-only: token valid,
   account reachable, zone on that account, Workers and DNS permissions, and any DNS record that would block attaching a custom domain), or run
   the manual **Cloudflare check** workflow, which does the same with the repository secrets.
2. Create the Access application, the policy for your team and a service token for CI:
   ```sh
   cd website
   CLOUDFLARE_API_TOKEN=… CLOUDFLARE_ACCOUNT_ID=… \
     node scripts/cloudflare-access.mjs --email-domain your-company.example --service-token kinhin-ci-dev
   # --emails a@x.io,b@y.io allows individual people instead; --dry-run prints the requests without sending them
   ```
   It is safe to re-run. It prints the values to store: repository **variables** `DEV_ACCESS_TEAM_DOMAIN` and `DEV_ACCESS_AUD`, and
   (once) the repository **secrets** `CF_ACCESS_CLIENT_ID` and `CF_ACCESS_CLIENT_SECRET`.
3. Push to `develop`, or run the Docs workflow by hand (it deploys to dev by default). The deploy then checks that an anonymous request is
   turned away and that the service token gets the site.

Test it yourself: `E2E_BASE_URL=https://dev.kinhin.dev E2E_EXPECT_ACCESS=1 CF_ACCESS_CLIENT_ID=… CF_ACCESS_CLIENT_SECRET=… npm run e2e`
runs the whole browser suite through Access (the access spec checks that anonymous requests are refused). To exercise the Worker's own check
locally: `npx wrangler dev --env dev --var ACCESS_TEAM_DOMAIN:team.example.com --var ACCESS_AUD:test` should answer 403 to every page.

## The contact form

`/contact` is the site's own form (`website/src/components/ContactForm.tsx`). Its server action
(`website/src/app/contact/actions.ts`) runs in the Worker. It checks the fields, a honeypot, a per-IP rate limit and
Cloudflare Turnstile, then sends the message to SupDesk's API (`website/src/lib/contact.ts`). SupDesk's API does no spam
checking of its own and takes only server-side calls. The reader's browser talks to the site and to Turnstile, never to
SupDesk. Release snapshots can't hold a server action, so their builds swap in `actions.snapshot.ts` (`website/next.config.ts`).

One-time setup:

1. **Turnstile:** in the Cloudflare dashboard, under Turnstile, add a widget in Managed mode for the hostnames `kinhin.dev`,
   `dev.kinhin.dev` and `<subdomain>.workers.dev` (the pull-request previews). Store its site key, which is public, as the
   repository **variable** `TURNSTILE_SITE_KEY`; the Docs workflow builds with it. Builds without it use Cloudflare's
   always-pass test key, which no real secret accepts.
2. **SupDesk:** in kinhin's SupDesk workspace, go to Settings → API keys and create an **integration** key with the `write`
   scope. Keys expire (30, 90 or 365 days), so note when to rotate it. Use a separate test project's key for dev and
   previews, so that they never open real threads.
3. **Worker secrets**, for each Worker (`kinhin-site`, then `--env dev`, then `--env preview`):
   ```sh
   cd website
   npx wrangler secret put SUPDESK_API_KEY [--env dev|preview]
   npx wrangler secret put TURNSTILE_SECRET_KEY [--env dev|preview]
   ```
   Without them the form says it couldn't send, and the Worker logs `contact: SUPDESK_API_KEY or TURNSTILE_SECRET_KEY is
   not set`. The rate limit is the `CONTACT_LIMIT` binding in `website/wrangler.jsonc`: 5 sends a minute per IP.

Try it locally: copy `website/.dev.vars.example` to `website/.dev.vars`, fill in a test project's SupDesk key, then run
`npm run cf:preview`. With `TURNSTILE_SECRET_KEY=2x0000000000000000000000000000000AA`, every check fails.

## Blog posts

A post is `website/blog/<slug>.md` with a `title`, a `description` and one of these in its frontmatter:

- `release: v0.0.1-beta-10`: the post is left out of the site until GitHub publishes that release, and is dated the day
  it was published.
- `date: "2026-12-21"`: the post is left out until that day. `.github/workflows/blog-schedule.yml` deploys the site on
  the morning it comes due.

`draft: true` leaves a post out whatever its date. Days are counted in America/Denver. Write `<!-- byline -->` on the
line under the title instead of typing the date.

An unpublished post can be merged to `main` ahead of time. Nothing may link to it from a published page, or the build
fails on the dead link. A pull request's preview site shows unpublished posts, marked "Not published yet"; kinhin.dev and
dev.kinhin.dev do not. To read one locally:

```sh
cd website && BLOG_DRAFTS=1 npm run content && npx next dev
```

## Website tests

`website/e2e/` is a Playwright suite that drives the built site as a user, a search engine and an agent meet it. It serves
the real Cloudflare Worker (`wrangler dev`), so the middleware, the static-assets cache and the generated files are the
ones that ship. It covers every published page (renders, title, canonical, no console errors), the markdown copies and
`Accept: text/markdown` negotiation, `llms.txt` / the sitemap / `robots.txt` (including sitemap continuity with the old VitePress
site and the redirects from its `.html` URLs), SEO metadata and structured data, the Cmd+K search, the sidebar, table of contents and pager,
the audience tabs, diagrams, copy buttons, the theme toggle, the phone layout, accessibility (axe) in both themes, a crawl of every
internal link, and release snapshots when the build has them.

```sh
cd website && npm ci
npx playwright install chromium     # once; in the cloud sandbox set CHROMIUM_PATH to the preinstalled Chromium instead
scripts/build-site.sh               # builds website/.open-next (every page is prerendered)
                                    # (outside CI the suite reuses a server already on PORT, default 8788; it starts `wrangler dev` otherwise)
npm run e2e                         # desktop and phone projects; E2E_BASE_URL=https://… tests a deployed site instead
npm run e2e -- search               # one spec; add --project=desktop for one project
../scripts/website-check.sh --e2e     # build, then run only what changed since the previous commit (see below)
../scripts/website-check.sh --e2e-all # build and run it all
```

**Only changed specs run.** The specs test the built site, so a spec can break without being edited. `scripts/e2e-select.sh`
therefore narrows the run only when every change under `docs/` or `website/` is a spec file (`website/e2e/*.spec.ts` or its
visual baselines): then only those specs run, except that the opt-in visual spec alone selects nothing. Any other `docs/` or `website/` change (source, content, config,
`e2e/support/`, the lockfile) runs the whole suite, and a change outside both skips the browser tests. `--e2e` compares with
the previous commit plus uncommitted work; a pull request compares with its base. `scripts/e2e-select-test.sh` is the table
test. Pushes to `develop` always run everything, as a backstop.

Expectations are read from the same sources as the build (`.generated/manifest.json`, `site.config.ts`,
`src/data/release.ts`, `versions.json`), never copied into a test, so adding a page or a release does not mean editing tests.
Screenshot comparisons are opt-in (`E2E_VISUAL=1 npm run e2e -- visual`; `npm run e2e:update` rewrites the baselines on the
CI image, they are not committed from a laptop). CI runs the suite (narrowed as above) on every `docs/` or `website/` pull request and all of it on every `develop`
push, and uploads the HTML report on failure. `scripts/smoke.sh` stays as the fast post-build check the deploy job runs.

## Diagrams

A diagram is a ```` ```mermaid ```` flowchart in the page, so GitHub draws it and the `.md` copies carry it. The site draws its own
version from the same fence at build time (`website/scripts/content/diagrams/`), as SVG that needs no JavaScript, and shows it with
one component, `website/src/components/Diagram.tsx`. The homepage uses the same component with
`website/diagrams/isolation.mmd` and `fleet.mmd`.

- To show a diagram from `website/diagrams/` on a page in `website/`, put `<!-- diagram: fleet -->` alone on its line; the build swaps in
  the file as a fence. Not in `docs/`: GitHub would show nothing there.
- Give every fence a title. Mermaid ignores these comments, the site reads them: `%% kinhin: title="What it shows"`, and per node or
  subgraph `%% kinhin: <id> role=macos shape=room`. Roles, shapes and the other settings are in `diagrams/types.ts`.
- `view=iso` (isometric) is for "what is inside what". Leave it out for steps and decisions, which read better flat.
- `jobs=<id>` on the diagram (isometric only) sends small blocks along the links into that part and shares them out evenly over the
  links out of it. The reader can pause them, and they are gone with reduced motion.
- Keep labels short and break them with `<br>`. `open=true` draws a part as an outline: use it for what is **not** separated.
- A diagram states facts. Check a security diagram against the source, and never draw a wall the code does not build.
- The parser accepts only the flowchart syntax in `diagrams/parse.ts`; the build fails, with the file and line, on anything else.

## Platform labels

"Runs on: macOS" on a docs page or section says which machine kinhin itself has to run on, not the jobs. The facts are in
`website/platforms.ts`, keyed by route or `route#heading-id`; the page, the heading and the `.md` copy all read them from there.

- Add an entry only for what the source proves. "It compiles on Linux" is not enough. If you can't prove it, leave it out.
- A section needs an entry only where its answer, or its note, differs from what it sits under.
- The build fails on a key that names no page or heading, so renaming a heading means updating its key. Release snapshots show no labels.

## Design first (website)

The website follows the same rule. Its design is `design/kinhin-site.fig` (OpenPencil: home, docs, blog, CLI, calculator,
search, 404, version banner, phone, tablet and light variants, plus a tokens and components sheet), with PNG exports in
`design/exports/site/`. It is generated headlessly by `design/src/site/` (`node design/src/site/build.mjs [frame]`,
which needs the CLI: `npm i -g @open-pencil/cli`; it only bundles Inter, so register Geist and Geist Mono as the
script's header explains). Rules: one blue accent for the interface, one colour per role in diagrams (the DIAGRAM ROLES tokens; every part also has a
label), solid fills only (no gradients, no glows), Geist and Geist Mono.
The tokens sheet maps 1:1 to the CSS variables in `website/src/app/globals.css`. Change the design first, then
implement from the export and compare a screenshot of the built page against it.

Draw every page at phone (390), tablet (768) and desktop (1440) widths, and compare at each. The widths and breakpoints
the built site is checked at, for overflow and a one-line header, are in `website/e2e/theme-and-layout.spec.ts`.

## Design first (desktop app)

The desktop app's design is the source of truth for how it looks and what each screen holds. It lives in
`design/kinhin-app.fig` (an [OpenPencil](https://openpencil.dev) document: one page per area, plus Sheets and
Components), with PNG exports in `design/exports/` and the scripts that generate it in `design/src/`.

The design follows Apple's Human Interface Guidelines for macOS (Cupertino): system colors (`systemBlue`,
`systemGreen`, `systemOrange`, `systemRed`, the grouped background and separator grays) for fills, dots and selection,
slightly deeper Apple-hue variants for colored text and filled buttons so every label clears WCAG AA (4.5:1), SF Pro
Text and SF Pro Display, SF Symbols for icons (the sidebar uses `server.rack`, `cpu`, `person.2`,
`wrench.and.screwdriver`, `stethoscope`, `gearshape` and `star.fill`; `design/src/sf-symbols/` traces new ones into
the design, and the Swift views use the same names through `Image(systemName:)`), a sidebar-and-grouped-cards layout, and standard macOS controls (push buttons, segmented
controls, switches, checkboxes, sheets, alerts). Don't introduce a new color, font or control style outside those; add
it to the tokens first. In Swift, use the matching system colors and fonts (`Color.accentColor`, semantic
`NSColor`s, system text styles), never raw hex values.

### Window sizes

The main window resizes from 650pt wide, so no screen may assume one width.

| Window class | Window width | Sidebar | Content width |
| ------------ | ------------ | ------- | ------------- |
| Regular      | 860 and up   | Expanded, unless folded | About 610–704 |
| Compact      | 650–859      | Always the 52pt icon rail | About 550–704 |

- The numbers are `ShellLayout` in `SidebarView.swift`. The minimum height is 480; the default size, 1000×680, is
  clamped to the screen. The minimum is set with `.frame(minWidth:minHeight:)` on the SwiftUI root and
  `sizingOptions = [.minSize]`: the hosting view resets `NSWindow.minSize`.
- Sheets are at most 600pt wide, so they fit inside the smallest window.
- Text never wraps letter by letter. A name is one line with middle truncation, a control keeps its natural size, and a
  row that doesn't fit moves its trailing items to a second line.
- Use the helpers in `DesignSystem/Reflow.swift`: `AdaptiveRow` for one row, `Reflow` for a whole list so its rows stay
  alike, `FlowLayout` for groups of fields and steppers, and `isCompactWindow` only for columns of prose. Don't give a
  page view a fixed width that a compact window can't hold.
- Compact disables the sidebar toggle and never overwrites the saved choice.

**Every change to `Sources/kinhin-app` that adds, moves, removes or restyles a screen, control, state, message or
layout follows these steps, in this order:**

1. **Update the design first.** Change the matching page in `design/kinhin-app.fig` before writing Swift. Design every
   state the code can reach, not just the happy path: empty, loading, busy, disabled, error and validation, and the long
   (German) and right-to-left (Arabic, Hebrew) cases. Draw each screen at both 1000pt and 650pt (`design/src/compact.py`
   adds the 650pt frames). Use the shared tokens and components (colors, type scale, spacing
   2/4/8/12/16/20/24, radii 2/4/6/8/12) instead of one-off values, and keep each piece of information in one place.
2. **Check the design.** `openpencil lint design/kinhin-app.fig` must report no errors (text contrast, minimum text
   size) and no new warnings. Re-export the changed pages to `design/exports/`.
3. **Implement from the design.** Build the Swift views to match the design: same layout, grouping, copy, states and
   tokens. If the design is missing something the code needs, go back to step 1; do not invent it in code.
4. **Compare against the design.** Run `scripts/capture-ui.sh`: it renders every sidebar section, every Diagnostics
   pane and the setup wizard offscreen, in light, dark and right-to-left, at 1000pt and at 650pt (`compact-*`), against
   a throwaway config (no Keychain, daemon or forge), and writes PNGs to `shots/out/`. Check each against its export in
   `design/exports/`. For states it
   doesn't cover, run the app (`scripts/dev-run.sh`, or `KINHIN_DEMO` for scripted fleet states). If the
   implementation has to differ, update the design in the same change so the two never drift. When you add a screen or
   a Diagnostics pane, add it to `UICaptureTests` too.

A pull request that changes the app's UI includes the design change (`design/` files and exports) alongside the code,
and says which design frames it implements. Code-only UI changes are not accepted.

**Working on the design.** Install the CLI once: `npm install -g @open-pencil/cli`. Always drive OpenPencil through the
`openpencil` CLI (including from coding agents), never the `open-pencil` MCP server: `openpencil tool list` shows the
editor tools, and `openpencil tool call`, `eval`, `find`, `tree`, `lint` and `export` run them. With the app open and
frontmost they act on the loaded document (calls time out otherwise); without it they edit the file directly, see
below. Edit frames in the app, or change `design/src/` and rebuild the page (the scripts clear and redraw it). Save with
`openpencil documents save`, and export with `openpencil export design/kinhin-app.fig --page <Page> -f png -o <file>`.

**Without the app (headless).** The CLI also edits a `.fig` file directly. Run everything from the repository root:

1. A page script's `clear()` deletes the page's old frames. To delete one by hand, use
   `openpencil tool call delete_node design/kinhin-app.fig --write --args '{"id":"<id>"}'`. Ids renumber after every
   write and headless `get_page_tree` only reads the first page, so to delete several, remove them all in one
   `openpencil tool call eval` (as `_remove` in `design/src/lib.py` does).
2. Redraw the page: `(cd design/src && KFILE=../kinhin-app.fig python3 <page>.py)` (`KFILE` is resolved from the
   current directory, hence `../`).
3. Bind the tokens: `openpencil eval design/kinhin-app.fig --stdin --write < design/src/bind.js`. The script walks
   every page, and `openpencil.bindVariable` is what keeps a binding through a headless save.
4. Apply the lint fixes and adopt the result:
   `openpencil lint design/kinhin-app.fig --fix -o /tmp/kinhin-fixed.fig && cp /tmp/kinhin-fixed.fig design/kinhin-app.fig`.
5. Export. A headless export has no fonts: run `python3 design/src/headless-fonts.py` once. It cuts static SF Pro Text
   and Display instances out of the macOS system font and registers them in the CLI's `BUNDLED_FONTS`, so text exports
   without copying the CLI package. Redrawing a page drops its vector sidebar icons; to change one card and keep
   everything else, patch it in place as `design/src/fleet_queue.py` does for the Fleet page's Queued work card.

`finish_pages.py` is app-only: it refuses to run with `KFILE` set, and after any headless edit you must reopen
`design/kinhin-app.fig` in OpenPencil first, so the open document matches the file (the script saves the whole open
document, which would otherwise overwrite the headless edits on every page it does not rebuild).

## Localization (menu bar app)

The app ships in English (the source language), Spanish, Japanese, German, Hebrew, Arabic, Italian and French; the
Hebrew and Arabic layouts mirror right-to-left through SwiftUI. The non-English copy is a first draft that needs review
by native speakers. Adding a language is translation work, not code work. All user-facing text lives in one String Catalog,
`Sources/kinhin-app/Resources/Localizable.xcstrings` (source language `en`). SwiftPM compiles it into the app's resource bundle, and `scripts/build-app.sh` hoists the resulting
`<lang>.lproj` folders into `kinhin.app/Contents/Resources` (and lists them in `CFBundleLocalizations`), so SwiftUI
and AppKit resolve them through `Bundle.main`. `scripts/dev-run.sh` copies them next to the debug binary for the same
reason.

**Where text goes**

| Text is…                                                                                                                                                        | Write                                                                                                   |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| a SwiftUI literal (`Text`, `Button`, `Label`, `Toggle`, `Picker`, `.help`, `.accessibilityLabel`, `HintText`, `FormCard(title:subtitle:)`, `StatusText(text:)`) | the plain literal; it is already a `LocalizedStringKey`                                                 |
| built in a model, an `NSMenuItem`, an `NSAlert`, an accessibility string, an App Intent reply                                                                   | `String(localized: "…", bundle: .l10n, comment: "…")`                                                   |
| already localized by a model and handed to a view                                                                                                               | `Text(verbatim:)`, `HintText(verbatim:)`, `StatusText(verbatim:)`, `FormCard(title: Text(verbatim: …))` |
| a log line, identifier, URL, file name or command                                                                                                               | an ordinary string, never localized                                                                     |

- Always pass `bundle: .l10n` (it finds the catalog under `swift run` and `swift test`, where `Bundle.main` is not the
  app) and a `comment:` that tells a translator where the string appears and what each placeholder is.
- One whole sentence per string. Interpolate (`"Delete \(id)?"` becomes the key `Delete %@?`); never join fragments
  (`"Delete " + id + "?"`) or splice a phrase into a template. Give each variant its own key (`"Started."` /
  `"Stopped."`) so a language can reorder and re-inflect freely.
- Never branch on displayed text (`text.hasPrefix("Failed")`); keep a state flag next to the string.
- Plurals are catalog variations, not `n == 1 ? "" : "s"`: write `"\(n) runners"`, give the entry English
  `one`/`other` forms in the catalog and put "plural by <what is counted>" in its comment (the lint checks for the
  variations). A string with a second number uses a substitution on the counted argument; see
  `%lld instances · %lld busy` in the catalog for the shape.
- Dates, durations, sizes and lists go through formatters, never hand-built English: `AppFormat.duration` / `.bytes` /
  `.relative` (`DateComponentsFormatter`, `ByteCountFormatter`, `RelativeDateTimeFormatter`), `Date.formatted`,
  `.formatted(.percent)`, and `.formatted(.list(type: .and))` for name lists.
- Product and tool names (`kinhin`, `tart`, `Docker`), commands, config keys and example URLs stay verbatim inside the
  translated sentence; say so in the comment.

**The lint.** `scripts/l10n-lint.sh` (a `scripts/check.sh` stage, and part of `swift test` as `L10nCatalogTests`)
fails when a localized literal has no catalog entry, an entry is stale, a plural entry lacks plural variations, a
translation changes its placeholders, or a sentence-like literal sits outside every localizing call (new hard-coded
English in view or AppKit code). After adding, changing or deleting a string, run `scripts/l10n-lint.sh --sync`: it adds
the missing keys (with a generated comment you should improve) and drops stale ones, and never touches existing
translations or comments. The scanner is a small lexer, not a compiler; it picks `%lld` for numeric interpolations from a
name list (`L10nSourceScanner.numericNames`), so extend that list when a new numeric value is interpolated.

**Trying a pseudo-locale.** Run the debug app with Apple's pseudo-localization flags to spot strings that bypass the
catalog and layouts that break when text grows:

```bash
scripts/dev-run.sh -NSDoubleLocalizedStrings YES                 # every localized string doubled: clipped or overflowing layouts
scripts/dev-run.sh -NSShowNonLocalizedStrings YES                # strings that miss a catalog lookup are logged and upper-cased
scripts/dev-run.sh -AppleLanguages "(en-XA)"                     # Xcode's accented pseudo-language, once a second language is bundled
```

Plain English still showing under `-NSDoubleLocalizedStrings` is hard-coded or comes from KinhinKit (below). The bundled
app takes the same flags: `open dist/kinhin.app --args -NSDoubleLocalizedStrings YES`.

**Adding a language** (once the strings are final): nothing changes in `Package.swift` (`defaultLocalization` is `en`).
Open the catalog in Xcode (or add `localizations.<lang>` entries by hand), translate every key including the plural
forms (every CLDR category of that language: Arabic has six), and run `scripts/build-app.sh`: the new `<lang>.lproj`
is bundled and registered automatically.
`testTranslationsKeepThePlaceholdersOfTheirKey` guards the placeholders.

**Not covered yet.** Text that originates in `KinhinKit` (the fleet status line, `LocalizedError.errorDescription`s,
doctor and setup check titles and details, pipeline timing, runtime health notes, support-link blurbs) reaches the app as
ready-made English `String`s and is shown as is, and the CLI is English only; both belong to later phases of
[docs/plans/multi-locale.md](docs/plans/multi-locale.md). `docs/`, `website/` and `skills/` are English-only by policy.

## Brand assets

The logo (a black ring on white) lives in `assets/brand/`. The iconset, `AppIcon.icns` and the website favicons and
touch icon are generated: edit the geometry in `scripts/make-icons.swift`, run `swift scripts/make-icons.swift`, and
commit the output. The social image (`website/public/og.png`, 1200 x 630) is the "Open Graph / dark" frame of
`design/kinhin-site.fig`, drawn by `design/src/site/og.js` in the site's theme: change it there and run
`node design/src/site/build.mjs "Open Graph"`, which redraws the frame, exports it to `design/exports/site/` and copies
it to `website/public/og.png`. Keep what matters inside the central 1080 x 560, as some platforms crop the edges. Don't
hand-edit generated files.

## Quality gates

Never commit or push a fix without verifying it first. Run the gate that covers the change (`scripts/check.sh` for code
and docs, `scripts/website-check.sh` for `docs/` or `website/`, `scripts/tsan.sh` for shared state), on the exact tree you
are about to commit, and see it pass. Verify the fix itself too, not only the suite: a regression test, a rebuilt page or a
reproduced failure now passing. If a gate was skipped or could not run, say so in the commit message or your report; do
not present it as verified. Only then commit, and push only when the user asks.

## Commits

Keep mechanical changes (moves, renames, formatting) in separate commits from behavior changes. `swift build` and `swift test` must pass on every commit.

Before opening a PR, run `scripts/check.sh`; it includes `bash scripts/docs-lint.sh` and `bash scripts/docs-sync.sh
--check`, which you must also run if you touched docs or any code they are generated from. When you edit `docs/` or
`website/`, verify the site with `scripts/website-check.sh` (fails on dead links).

## Pull requests

A pull request that changes what someone sees (the website, the desktop app, CLI or TUI output, a design frame) has
screenshots in its description before it is ready for review: each changed page or screen, at the widths it was designed
for (390, 768 and 1440 for the site), in dark and light where both exist, and the state the change is about (a menu
open, a section loaded). Take them from the built change, not the design export. `gh` cannot upload images, so host them
on the `pr-assets` branch with `scripts/pr-screenshots.sh <pr-number> <image>...`, which prints the Markdown to paste.
Say what a screenshot cannot show (data you faked, a state you could not reach). A PR with no visible change says so
instead.

## Cutting a release

The full procedure — Developer ID signing, notarization credentials, the local rehearsal run, and the
tag publish — is in [docs/releasing.md](docs/releasing.md). In short: run `scripts/changelog.sh promote <version>`,
bump `Sources/KinhinKit/Core/Version.swift`, and commit both together; then run `scripts/check.sh`, then
`scripts/release.sh <version>`. It builds and verifies everything a tag publish would, and prints the tag commands
when you are ready. The script never commits, tags or pushes.

User-visible changes go under `## Unreleased` in `CHANGELOG.md` in the same PR (see the pull request checklist).
`scripts/changelog.sh check` validates the heading structure.

## Generated doc blocks

Some docs are derived from code, so they are generated instead of hand-copied: the forge IDs (`docs/forges/README.md`), the daemon RPC methods (`docs/architecture.md`), and the CLI exit codes and `kinhin help` screen (`website/cli/commands.md`), and the current release named in the README banner, the roadmap and the home banner (`website/src/data/release.ts`), which all follow `Version.swift`. The test count in `docs/architecture.md` and `docs/e2e-testing.md` is counted from the `func test` and `@Test` methods under `Tests/`; a change that adds or removes tests fails the docs-sync check until the blocks are regenerated. Each sits between `<!-- docs-sync:begin NAME -->` and `<!-- docs-sync:end NAME -->` markers. Never edit between the markers; change the Swift source (`ForgeID`, `RPCMethod`, `CLIExit`, `CommandCatalog`, `Version.swift`; for the help screen also refresh `scripts/golden/cli-help.txt`, see "CLI commands"), then run:

```sh
scripts/docs-sync.sh           # rewrite stale blocks in place
scripts/docs-sync.sh --check   # change nothing, diff and exit 1 if stale (CI runs this)
scripts/docs-sync.sh --list    # show each block and the file that holds it
```

To add a block, write a `gen_<name>` function in `scripts/docs-sync.sh`, add a `<name>|<file>` row to its `blocks` list, and put the marker pair in that file. The generators read Swift with grep/sed/awk, so they need no toolchain. If one reports no output, the Swift source changed shape; update the generator. Facts the script can't derive (defaults quoted in prose, config keys) are still hand-maintained; `scripts/docs-lint.sh` catches known-stale strings only.

## Add your project to the list

Running kinhin in your project or company? See [docs/used-by.md](docs/used-by.md).

## Docs versions

The site at `/` is built from `main`. A release is snapshotted under `/<tag>/` (with a version picker in the nav):
after tagging a release, add its tag (for example `"v0.1.0"`) to the top of `website/versions.json` and push. Only list a tag
that exists: the docs workflow runs `git worktree add` on each listed tag and skips (with a warning) a missing one. The
workflow renders each listed tag's own `docs/` and `website/` with the *current* site (`website/scripts/build-snapshot.sh`: a static
export under `/<tag>/`, with `DOCS_VERSION=<tag>`), so a snapshot's content never changes when `main` does; its look follows the site. To retire old releases (for example the beta tags once 0.1.0 ships), delete their entries from `website/versions.json`: they are no longer built or listed in the picker, and their `/<tag>/…` URLs answer with a permanent redirect to the same page on the latest site (`website/worker.ts`). The BETA badge and the home banner follow the version in `website/src/data/release.ts` (a prerelease shows its stage; a stable version shows none), so shipping 0.1.0 needs no site code change. The Worker entry is `website/worker.ts` (OpenNext plus snapshot handling: `Accept: text/markdown` under `/<tag>/` returns that snapshot's `.md`); security headers come from `website/src/middleware.ts` for pages and `website/public/_headers` for static files, and `website/scripts/check-worker-size.sh` guards the Worker's size against Cloudflare's limit (about 1.2 MB gzipped; the diagram libraries are kept out of it), and `website/scripts/check-bundle.mjs` (part of `website-check.sh`) holds each page's first-load JavaScript under 182 KB gzipped and fails if mermaid, cytoscape, katex or dagre reach the server bundle. Diagrams are drawn at build time, their enlarged view loads on first use, and so does the search palette (`Search.tsx` is the small launcher).
