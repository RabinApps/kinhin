# Toolchains & the shared cache

How to get Go, Node, Xcode, Flutter and friends onto kinhin runners, and how to cache their downloads.

[← Back to README](../README.md)

Every job runs on a fresh clone of an image, so anything a job installs is thrown away with the VM. There are three
ways to get tools onto a runner:

| Approach | Best for | How |
| --- | --- | --- |
| [Base image](#bake-tools-into-the-base-image) | Tools every job on an image needs | [`toolchains:` on the image](#toolchains-in-images), or a provision script, applied by `kinhin image prepare` |
| [Per project](#per-project-toolchains) | Different repos needing different versions | `.kinhin/config.yml` in the repo, or `projects:` in `config.yaml`. kinhin bakes an image per project. |
| [Per job](#per-job-toolchains) | Tools only some workflows need, and all Linux container runtimes | `kinhin-toolchain install` in a workflow step |

For store releases with fastlane (iOS, Android, Flutter, React Native, Expo), see [Mobile releases with fastlane](mobile-fastlane.md).

Per-job installs also work with the usual `actions/setup-go`, `actions/setup-java` and friends, at the cost of
downloading the toolchain in every job. The [shared cache](#the-shared-download-cache) removes most of that cost.

## Bake tools into the base image

`kinhin image prepare` can run **your provision script** inside the image once, after the runner agents (and any
managed toolchains) are installed. Every runner then starts with whatever the script installed. A failure aborts the
prepare and leaves the previous image intact.

- **Tart VM:** `tart.macos.provision_script` runs in every macOS image and `tart.linux.provision_script` in every
  Linux one, as the `admin` user; the bake picks one by the OS it finds in the VM. An `images:` entry's own
  `provision_script` replaces it for that image.
- **Docker and Apple container:** `docker.provision_script` and `container.provision_script` run as `root` in a
  Debian/Ubuntu image, so write them for `apt-get` (and `mise`), not `brew`. The container key applies to every pool's
  image unless a `container.pools:` entry sets its own `provision_script`. The `tart:` keys are never used for these.
- `--provision-script FILE` overrides the key for the runtime being prepared.
- The top-level `provision_script` of earlier versions is refused: `kinhin config migrate` moves it under `tart:`.

```bash
#!/bin/bash
# ~/kinhin/provision.sh
brew install wget cmake
mise install go@1.23.4 rust@1.82 java@temurin-21   # exact versions; mise ships in the base image
go version && rustc --version && java -version      # output is logged in `kinhin logs` as an audit trail
```

Wire it up with a flag (wins) or the config key:

```bash
kinhin image prepare --provision-script ~/kinhin/provision.sh
```

```yaml
# config.yaml
tart:
  macos:
    provision_script: "~/kinhin/provision.sh"
```

## Toolchains in images

`toolchains:` also works on an image itself, so every runner from it starts with those tools. It takes the same
`specs`, `brew` and `stacks` as [per project](#per-project-toolchains), from the same [catalog](#the-catalog), on:

- the top level, for the default `image:`
- an `images:` entry
- `docker:`
- `container:` (every pool's default), or a single `container.pools:` entry

A pool's block replaces the section's rather than adding to it, and pools that share an image must agree. The tools are
installed by `kinhin image prepare`, after the runner agents and before your `provision_script`, which can use them.

```yaml
toolchains:                       # the default `image:`
  specs: ["go@1.23.4"]
container:
  pools:
    e2e:
      image: kinhin-ci-linux-e2e
      labels: [linux]
      toolchains:
        specs: ["trimtest@v0.1.8", "node@22"]
        releases:
          trimtest:
            checksum: "sha256:…"  # the SHA-256 of the asset this image downloads
```

### Tools installed from their releases

Some catalog tools, such as [trimtest](https://trimtest.dev), are downloaded as an archive from their GitHub releases,
and the binary installed in `/usr/local/bin`. In `config.yaml`, a pinned version (`trimtest@v0.1.8`) needs a `checksum` under
`releases:`; `latest`, or no version, follows new releases, is downloaded unverified and refuses a checksum. The
asset is `<tool>-<aarch64|x86_64>-<apple-darwin|unknown-linux-gnu>.tar.gz`, so a checksum matches one platform (a
release's `.sha256` file holds it).

`releases:` also takes `repository` (`owner/name` on GitHub) and `base_url`, an https mirror laid out as
`<base>/download/<tag>/<asset>` or `<base>/latest/download/<asset>`. A repo's `.kinhin/config.yml` cannot set
`releases:`: it can name a version, which is downloaded from the catalog's repository without a checksum.

### Labels for what an image bakes

Every catalog tool or stack written with `@version` gives a Tart image or container pool two runner labels: its name,
and its name with the version (`go` and `go-1-23-4`, `trimtest` and `trimtest-v0-1-8`). Bare names, `brew` and
pass-through specs give none, and neither do Docker or per-project images. Of two versions of one tool, only the first
listed gets the version label, since it is the one the bare command runs. An image refuses a version its installer
would ignore on that platform (`dotnet@8.0.100`, or `awscli@2.15.0` on macOS): write the bare name. Don't write a derived label by hand: the
config is rejected.

A job never has to ask for these labels. Adding a tool to a pool leaves `runs-on: [self-hosted, linux]` jobs reaching
it as before. A job that does ask for one is only sent to a target that bakes it, so pools can keep different versions
side by side:

```yaml
jobs:
  e2e:
    runs-on: [self-hosted, linux, trimtest-v0-1-8]
```

GitHub scale sets keep only the set name, so there a job chooses a version by choosing the pool.

`kinhin image list` and `kinhin doctor` show what each image's last bake was asked to install. For an unpinned entry
that is the request (`trimtest@latest`), not the version it resolved to.

## Running fewer tests with trimtest

We recommend [trimtest](https://trimtest.dev) ([source](https://github.com/RabinApps/trimtest)) for your own projects.
It reads a pull request's diff and runs only the tests that change can reach, so a one-file edit doesn't pay for the
whole suite on your runners. It supports Rust, SwiftPM, Go, Python, JavaScript, Kotlin, Dart and more, and a change it can't
trace (a lockfile, CI config, a file no test names) runs everything rather than guessing.

Bake it into the image your jobs run on, so every job has it without downloading it:

```yaml
images:
  - name: ci-tools
    toolchains:
      specs: ["trimtest@v0.1.8"]
      releases:
        trimtest:
          checksum: "sha256:…"  # from the release's .sha256 file for your platform
```

Then run your tests through it in the workflow. Compare with the commit the pull request started from
(`base.sha`), not `origin/<base>`, so a pull request that was merged before its job ran still selects correctly:

```yaml
- name: Run tests
  env:
    BASE_SHA: ${{ github.event.pull_request.base.sha }}
  run: trimtest run --base "$BASE_SHA"
```

Check out with `fetch-depth: 0` so the base commit is available, and run the whole suite on pushes and nightly. Put
repo-specific settings (the test command, files that aren't test input, such as agent skills) in a `trimtest.toml` at
the repo root; kinhin's own is a working example. See the
[trimtest docs](https://trimtest.dev) for every option and each ecosystem's notes.

## Per-project toolchains

Declare what a project needs and kinhin installs, pins and verifies it. Each distinct set is baked into its own
**derived image** (Tart only), so repos with different versions never interfere. To put tools in every runner of an
image instead, see [Toolchains in images](#toolchains-in-images).

You can declare them in two places:

```yaml
# config.yaml: you choose
projects:
  - pattern: "acme/api"                  # owner/name, or owner/* for every repo of an owner
    toolchains:
      specs: ["go@1.23.4", "node@22", "uv"]
      brew: ["wget", "cmake"]
      stacks: ["flutter@3.24.0"]
```

```yaml
# .kinhin/config.yml in the repo: the repo chooses (needs repo_file: true on its projects: entry)
toolchains:
  specs: ["go@1.23.4", "node@22", "pnpm"]
```

Jobs from a repo with neither run on the plain base image.

### The `.kinhin/config.yml` file

Put it at `.kinhin/config.yml`. The older `.kinhin.yml` at the repo root is still read when `.kinhin/config.yml` is absent; if both exist, `.kinhin/config.yml` wins. The same `.kinhin/` folder can hold other kinhin files for the repo, such as the [video configs](video-config.md) in `.kinhin/videos/`, which this loader never reads.

kinhin reads the file **at the ref the job runs at**, so a `release/1.x` branch can pin `go@1.22.5` while `main` pins
`go@1.23.4`. The file is opt-in: it is ignored unless the matching `projects:` entry sets `repo_file: true`. It is
deliberately limited, because it is untrusted input that decides what gets installed on your Mac:

- Only a `toolchains:` section with `specs` and `stacks` is accepted. No `brew`, `provision_script`, `base_image` or
  cache settings.
- Every spec must be in the [curated catalog](#the-catalog). Unknown mise backends (`ubi:`, `npm:`, `cargo:`) are
  rejected. (Specs in `config.yaml` may fall through to mise.)
- The file is capped at 16 KB. A missing, invalid or oversize file is logged, shown in Diagnostics, and treated as
  absent. It never blocks the fleet.
- Fork pull requests never use the repo file. See [Security](security.md#per-project-toolchains).

GitHub, Gitea/Forgejo and GitLab supply the ref and the file.

### Generating toolchains

`kinhin toolchains detect` scans a local checkout and writes the `toolchains:` block for you, with the evidence behind
every pick.

```bash
kinhin toolchains detect                  # scan the current directory
kinhin toolchains detect ~/code/acme-web  # or another checkout
kinhin toolchains detect --write          # write <path>/.kinhin/config.yml (refuses to overwrite)
kinhin toolchains detect --write --force  # overwrite an existing file
kinhin toolchains detect --json           # machine-readable result only
```

### Inspecting your repos

`kinhin toolchains inspect` goes the other way: it reads every repo your `projects:` entries select, through the forge, and compares what each repo's files need with the toolchains it already declares. It lists the repos each account can see, keeps the ones a pattern selects (exact `owner/name` and `owner/*`), and reads each one's file tree and the few files the detector needs. Nothing is cloned or changed.

```bash
kinhin toolchains inspect                          # the summary and one line per repo
kinhin toolchains inspect --project acme/api       # one repo: its dependencies, recommendations and missing tools
kinhin toolchains inspect --ref main --json        # read each repo at a branch or tag, as JSON
```

A repo that cannot be read (no token for its account, a forge without a tree API, a tree too large to list in full) is shown as **not inspected** with the reason, never dropped. The Toolchains page shows the same results.

**stdout carries the `.kinhin/config.yml` block**, so it pipes cleanly. The evidence table and anything kinhin couldn't map go
to **stderr**. For a Node repo with a pnpm lockfile and TypeScript:

```text
$ kinhin toolchains detect ~/code/acme-web > .kinhin/config.yml
  node@20       .nvmrc: .nvmrc pins node v22.1.0
  node@20       package.json: engines.node >=20
  playwright    .github/workflows/ci.yml: runs `playwright`
  pnpm@9.1.0    package.json: packageManager pnpm@9.1.0
  typescript    package.json: depends on typescript
not in the catalog (skipped): husky

$ cat .kinhin/config.yml
toolchains:
  specs: ["node@20", "pnpm@9.1.0", "playwright", "typescript"]
```

Paste the same block under a `projects:` entry in `config.yaml` if you'd rather not commit a repo file.

`--json` prints only `{ specs, stacks, evidence, unmatched, recommendations }`. `--write` saves the block as `<path>/.kinhin/config.yml` (creating the folder) and
refuses to replace an existing file unless you add `--force`.

**What it reads:**

- **Version files:** `.tool-versions`, `mise.toml`, `.nvmrc`, `.node-version`, `.python-version`, `.ruby-version`,
  `.go-version`, `.java-version`, `.swift-version`.
- **Manifests and lockfiles:** `package.json` (`engines`, `packageManager`, `devDependencies`), npm/pnpm/yarn/bun
  lockfiles, `go.mod`, `Cargo.toml`, `rust-toolchain`, `pyproject.toml`, `requirements.txt`, `uv.lock`, `Gemfile`,
  fastlane, `pubspec.yaml`, `Package.swift`, Gradle and Maven files, `composer.json`, `.csproj` (also one folder down when it sets `UseMaui`), `global.json`,
  `mix.exs`, `deno.json`, `Dockerfile`, `CMakeLists.txt`, `Justfile`, `Taskfile`, `*.tf`, `Chart.yaml`, Expo and React
  Native projects, `vercel.json`, `wrangler.toml`.
- **GitHub Actions:** `.github/workflows/*` `setup-*` actions and known CLIs called in `run:` lines.

**Precedence.** For a version, a version file beats a manifest, a manifest beats a workflow, and a workflow beats the
catalog's default spec. Ranges are reduced to their floor: the major version for node, java, bun and deno (`^20.1` and `>=20` both become `20`), major.minor for the rest (`>=3.11,<4` becomes `3.11`).

**Your project's own versions.** Every tool the catalog can pin gets the version the project already uses, never a newer
default. Besides the version files and workflows above, that means the `go.mod` `toolchain`/`go` lines, `rust-version`,
`Pipfile`/`runtime.txt`, `mix.exs`, Terraform `required_version`, the Gradle and Maven wrappers, JDK levels from Gradle
and `pom.xml`, the Kotlin plugin, `.fvmrc` and `pubspec.yaml` for Flutter and Dart, `package.json` `volta` and the
version ranges of npm tools such as TypeScript or ESLint. A tool whose project states no version falls back to the
catalog default. `php`, `composer`, `dotnet`, `yamllint` and the Homebrew-only cloud CLIs take no `@version` in the
catalog, so they are emitted bare.

**Always valid.** Runtimes are added automatically where the catalog requires them (pnpm or `vercel` pull in `node`;
`kotlin` or `gradle` pull in `java`), so the output satisfies the [no-implicit-installs rule](#rules-that-apply-to-every-declaration).
Only [catalog](#the-catalog) tools and stacks are emitted; anything else is listed as unmatched, because a repo file
cannot use `npm:` or `ubi:` specs. The block is checked by the same loader the engine uses and stays within the 16 KB
cap, so kinhin never emits YAML it would reject.

**Xcode and Swift.** Full Xcode is too large to install from a script, so it is never a toolchain. When the scan sees an
`.xcodeproj` or `.xcworkspace` (also under `ios/` and `macos/`), a `.xcode-version`, a `Package.swift` that targets iOS,
tvOS, watchOS or visionOS, or a workflow that calls `xcodebuild`, it prints a **recommendation** (stderr, and the
`recommendations` field in `--json`) to set `base_image:` (or `image prepare --source`) to an image that includes Xcode,
such as `ghcr.io/cirruslabs/macos-tahoe-xcode:latest`, and leaves `swift` out of the block because Xcode ships its own.
A plain Swift package (macOS-only or no Apple-platform targets, built with `swift build`) gets the `swift` toolchain
instead and no recommendation. Its version comes from `.swift-version`, else the `// swift-tools-version:` line in
`Package.swift`, else a workflow's `swift-version`, else `latest`.

An Xcode project can also be compiled in a Linux container, without Xcode, by a pool you bake yourself: see
[Build iOS apps in a Linux container](ios-on-linux-builds.md) (experimental).

**Limits.** It scans a local directory only (no remote repos), reads GitHub Actions workflows only (no GitLab or Gitea
CI files), and doesn't edit `projects:` entries in `config.yaml`. The result is a starting point: review it, and remember
the file is only honored when the `projects:` entry sets `repo_file: true`.

### Resolution order

For each job, the first level that yields toolchains wins:

1. The repo's `.kinhin/config.yml` (or older `.kinhin.yml`) at the job's ref (only if `repo_file: true`). A fork's PR, or a job whose forge does not say whether it is a fork's (GitHub scale-set, Gitea and Forgejo), reads it from the default branch instead.
2. The matching `projects:` entry's own `toolchains:`.
3. Nothing: the plain base image.

### The `projects:` keys

| Key           | Meaning |
| ------------- | ------- |
| `pattern`     | Required. `owner/name` or `owner/*`, case-insensitive, unique. |
| `repo_file`   | Honor the repo's `.kinhin/config.yml` (default `false`). |
| `toolchains`  | `specs`, `brew` and `stacks` for matching repos with no usable repo file. |
| `share_cache` | Mount the [shared download cache](#the-shared-download-cache) for this project (default `false`; needs `isolation: shared` or `none` for runners; always off for fork PRs and jobs of unknown origin, which includes every GitHub scale-set, Gitea and Forgejo job). |

Changes to `projects:` apply to a running fleet without a restart.

### Rules that apply to every declaration

- **Nothing is installed implicitly.** A stack that needs a runtime (`vercel` needs node) is a validation error that
  names the fix, until you list the runtime too.
- **Verification is the audit trail.** Each tool carries a verify command (`go version`, `flutter --version`, …). A
  bake aborts with the previous image intact if a check fails.
- **Deploy credentials stay per job.** Pass `VERCEL_TOKEN` and cloud credentials with workflow `env:`; they are never
  baked into an image.
- Versions may only contain `A-Z a-z 0-9 . _ + -`.

### The catalog

Run `kinhin toolchains` for the full list. Everything installs on macOS and Linux images unless noted.

- **Languages & runtimes:** node, go, rust, python, ruby, java, bun, deno, uv, zig, erlang, elixir, kotlin, scala,
  clojure, dart, swift, lua, julia, php, dotnet. (kotlin, scala and clojure need `java` selected too.)
- **JavaScript tools** (need node): pnpm, yarn, playwright, cypress, netlify-cli, firebase-tools, typescript, eslint,
  prettier, turbo, nx.
- **Build & quality:** cmake, ninja, maven, gradle, sbt, just, task, jq, yq, direnv, shellcheck, hadolint, yamllint,
  composer, fastlane, trimtest.
- **Cloud & DevOps:** terraform, opentofu, kubectl, helm, kustomize, k9s, pulumi, packer, vault, gh, awscli, gcloud,
  flyctl, supabase.

**Stacks** bundle several pieces:

- `flutter[@version]`: Flutter SDK (default `stable`), plus fvm and CocoaPods on macOS. On Linux it builds web and
  Linux desktop out of the box; Android needs `java` and an Android SDK you provide (see [Android SDK on Linux](#android-sdk-on-linux)), and iOS needs
  macOS.
- `expo[@version]`: `eas-cli` (needs node).
- `react-native`: watchman, CocoaPods and JDK 17 (macOS). Add node yourself if you build JS.
- `vercel[@version]` and `cloudflare[@version]`: the `vercel` and `wrangler` CLIs (need node).

### Android SDK on Linux

Linux container images carry no Android SDK, and the catalog has no Android entry, so bake one with a provision script.
[`examples/linux-android/provision-android.sh`](../examples/linux-android/provision-android.sh) installs JDK 17, the
Android command-line tools, platform-tools, one platform, build-tools and an NDK, then writes
`JAVA_HOME`, `ANDROID_HOME`, `ANDROID_SDK_ROOT`, `ANDROID_NDK_HOME` and `PATH` to `/etc/profile.d/kinhin-android.sh` for
runner login shells. The pinned NDK (r26) ships only x86_64 Linux host tools, so the Android pool runs `linux/amd64`,
under Rosetta on Apple silicon; the script stops early on an arm64 image rather than bake an NDK that cannot run. More
images to copy are in [Runner image recipes](runner-images.md).

```yaml
container:
  pools:
    linux-large-android: # runs-on: kinhin-container-linux-large-android
      platform: linux/amd64 # the NDK has no Linux arm64 host tools before r31
      cpus: 4
      memory_gb: 12
      image: kinhin-ci-linux-android # its own image, so the script bakes here and nowhere else
      provision_script: "~/kinhin/provision-android.sh" # a copy of the example, with your versions
```

```bash
kinhin image prepare --container --pool linux-large-android
```

- **Versions are set in the script.** Edit the variables at its top and re-run prepare. kinhin runs the file verbatim, so
  an environment variable set in your shell is not seen inside the image.
- **A pool's `provision_script` bakes into its own image only.** A pool that leaves it out takes the section's
  `container.provision_script`, if any. Pools that share an image must agree on the script (the config is rejected
  otherwise), so give the Android pool an `image:` of its own.
- **Builds, not emulators.** This covers `./gradlew assembleDebug`, lint and unit tests. A microVM has no nested
  virtualization, so the Android emulator would run in software and is not worth it; run instrumented tests on a
  macOS runner.

### Derived images

- **Naming.** Derived images are named `<base image>-p<16 hex>`. Two repos that resolve to the same set share one image, unless they share the download cache: then each repository on each server has its own. Images named with 8 hex digits are from beta 9 or older; kinhin no longer uses them and deletes them in its daily sweep, once no VM runs from them.
  Rebuilding the base image changes the digest, so derived images are rebaked.
- **Baking.** `kinhin image prepare --project owner/name [--ref X]` bakes one ahead of time. Otherwise the first job
  that needs a set starts the bake, and that job (and any queued behind it) runs on the base image until it's ready.
- **Pruning.** The number of derived images is capped by `max_project_images` (default 8) with least-recently-used
  eviction. `kinhin toolchains prune` and `kinhin cleanup` remove them too. The base image and running VMs are never
  touched.
- **Disk.** A derived image is a copy-on-write clone, so it costs roughly the toolchain itself: a few GB, and 5 GB or
  more for Flutter. `tart list` and `du` over-report because they count shared blocks once per image.
- **Linux runtimes.** apple/container and Docker get no derived images; use [per-job installs](#per-job-toolchains).

Useful commands:

```bash
kinhin toolchains --project owner/name [--ref main]     # what a repo resolves to
kinhin image prepare --project owner/name [--ref main]  # bake its image now
kinhin toolchains list-images                           # derived images: size, last used
kinhin toolchains prune [--dry-run]
kinhin image list                                  # derived images alongside every other installed image
kinhin image delete <name> [--yes]                  # delete one by name (reports unless --yes)
kinhin image prune [--yes]                          # one pass: stale records + unused local images
```

The app's **Advanced → Toolchains** tab shows the same information read-only: your `projects:` rules with their
images (size, last used, delete, rebuild), the catalog, and copyable `.kinhin/config.yml` examples.

## Which install path fits your runner

Where a tool can be installed depends on who the job runs as. On Linux container runtimes that is the runner's user,
and it decides whether a job can install anything itself:

| Runner's user | Bake with `image prepare` (root) | Per-job `kinhin-toolchain` |
| --- | --- | --- |
| **root** (the default container image) | Yes | Yes: apt, mise and the prerequisites all install |
| **Non-root with passwordless `sudo`** (Tart Linux `admin`) | Yes | Yes: apt and `/usr/local/bin` go through `sudo` |
| **Non-root, no `sudo` rights** (`kinhin-rN` by default) | Yes: the only path that works | **No.** Exits at once (see below) |
| **macOS, job runs as the guest's own user or the host's** (Tart `admin`, one runner per VM) | Yes (`brew`, `mise`) | Yes: `brew` and `mise` need no root |
| **macOS, `kinhin-rN`** (`runners_per_vm` above 1) | Yes | Only `mise` and npm tools. A Homebrew tool that is not already installed [cannot be](#add-a-tool-to-running-runners) |

On macOS, Homebrew belongs to the guest's own user. Runner users can run what it installed but cannot write it, which is
deliberate: one runner must not be able to change what its siblings run. `kinhin-toolchain install` of a Homebrew tool
that is missing therefore fails at once and names the command below.

**The rule for a runner without root or sudo: bake everything it needs into the image.** A bake runs as root in the
Debian or Ubuntu image, so `apt-get` works there and nothing is downloaded at job time. Per-job installs can't
work for that runner.

With `runners_per_vm` above 1 (Tart VMs and Linux containers), jobs run as `kinhin-rN` and have no sudo by default. To let
them use `sudo`, set `runner_user_sudo: true` (each runner can then read its siblings' credentials) or
`runners_per_vm: 1` ([runner users](security.md#runner-users-in-shared-guests)). Baked Linux container images include
`sudo`, `unzip`, `zsh`, `rsync` and `libatomic1`; Tart Linux VM images include `sudo`, `unzip` and `libatomic1`.
Rebuild an older image with `kinhin image prepare`
(add `--image NAME` or `--all` for a named Tart image;
`--container`, `--container --pool NAME` or `--docker` for a container image).

### What a no-sudo Linux runner must have baked

A job on a non-root Linux container cannot run `apt-get`, `mise` writes to `/usr/local/bin`, and kinhin writes
`/etc/profile.d/kinhin-mise.sh` whenever a mise tool is installed. Put these in the image's `provision_script` (or
`container.provision_script`), run as root:

```bash
#!/bin/bash
# ~/kinhin/provision-linux.sh — runs as root during `kinhin image prepare --container`
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
# kinhin's container bake already installs git, jq, sudo, unzip, zsh, rsync, libatomic1 and CA certificates.
apt-get install -y --no-install-recommends curl xz-utils
# mise, in the system path, so non-root jobs can use it without writing anything
curl --proto-redir '=https' --tlsv1.2 -fsSL https://mise.run | MISE_INSTALL_PATH=/usr/local/bin/mise sh
```

For web projects, [`examples/linux-web-ci/provision-web-ci.sh`](../examples/linux-web-ci/provision-web-ci.sh) bakes
what such jobs usually reach for next: the PostgreSQL server and client (`initdb` under `/usr/lib/postgresql/*/bin`,
`psql`) and Playwright's system libraries for Chromium, Firefox and WebKit. Without them a job on a no-sudo runner fails
at its own `apt-get` or `playwright install-deps` with `Permission denied`, or WebKit fails to launch.

Put the toolchains themselves in `toolchains:` on the container section (or its pool), not in the script. That is the
supported way to bake them, and it runs as root in the same bake. Then `kinhin image prepare --container`. Jobs on that
image use the baked tools directly and do not need `kinhin-toolchain install`.

```yaml
container:
  toolchains:
    specs: ["node@22", "pnpm@9"]
```

Whether `mise` tools baked this way are visible to a non-root runner user was not verified on this host (the bake
itself was not run here). Check it with a `kinhin image prepare` and a job that runs `node --version` as the runner
user before relying on it.

The per-job helper does not fall back when it lacks root or `sudo`. It checks first, and a no-sudo Linux runner gets
its toolchains from the bake. A job that runs `kinhin-toolchain install` there exits at once with a message that says
the runner has neither root nor passwordless sudo and names the bake as the fix. A `sudo` that asks for a password
counts as no sudo.

## Per-job toolchains

Every prepared image carries `kinhin-toolchain`, a helper that installs catalog tools from a workflow step. It is the
only way to get toolchains on the apple/container and Docker runtimes.

```yaml
jobs:
  web:
    runs-on: [self-hosted, kinhin]
    steps:
      - run: kinhin-toolchain install node@22 pnpm playwright
      - uses: actions/checkout@v4
      - run: pnpm install && pnpm test
```

- It runs the same install and verify steps as a bake, so a failed install fails the step. Unknown ids fall through to
  `mise use --global`.
- Later steps see the tools: new `PATH` entries go to `$GITHUB_PATH` and `$GITHUB_ENV` (GitHub and Gitea runners).
- Runtimes install first. A tool whose runtime you didn't list fails with the command to fix it.
- Pair it with `share_cache: true` so repeat installs are mostly cache hits.
- `kinhin-toolchain list` shows the available ids. `kinhin toolchains helper [--linux]` prints the helper for audit.

Bundlers like Vite, Next.js and Turbopack are project dependencies: they come from `node_modules` via `npm ci`, not
from the image. The image provides node, `corepack enable` (so `packageManager` picks pnpm or yarn), and warm package
caches.

## Add a tool to running runners

```bash
kinhin toolchains add yamllint                      # the default image:
kinhin toolchains add elixir erlang --pool xcode    # an images: entry
kinhin toolchains add go@1.23.4 --pool big          # a container.pools: entry
```

`kinhin toolchains add <id[@version]>... [--pool NAME]` installs catalog tools without a rebake:

- It writes them into that image's `toolchains:` in `config.yaml`, so later bakes keep them. Unknown ids are rejected,
  and the same checks apply as when you edit the file (a tool's runtime must be listed too, such as `erlang` for
  `elixir`).
- It installs them on the instances that are running, as the guest's own user, so Homebrew works. mise tools, npm globals
  and, on macOS, gems are also installed for each `kinhin-rN` runner user. A new version replaces the old one: an npm
  global is reinstalled at the pinned version, and a Linux Flutter SDK is copied again into each runner user's home.
- It then adds the tools **on top of the prepared image**, so instances started afterwards have them. This is not a
  rebake: a Tart image is cloned, booted, given the new tools and swapped in; a container or Docker image gets one build
  layer. The base is not pulled, and the agents, other toolchains and `provision_script` are not run again.
- It lists every instance it could not update (still starting, a [per-project image](#per-project-toolchains), a failed
  install) and then exits with status 1. Run it again to retry.

`--pool` takes an `images:` entry's name, a `container.pools:` entry's name, `container` (without `pools:`) or `docker`.
Without it, the tools go into the default `image:`. Pools that share an image get the same block.

If the image cannot be updated, the command says why and exits with status 1; run it again. macOS runs at most two
VMs, so updating a Tart image needs one of them free. [Per-project images](#per-project-toolchains) are not changed.
Tart VMs are reached through the guest agent (`tart exec`), so an instance without it is reported as not updated. A VM
that several runners share is reached over SSH instead, and only if kinhin verified its host key at boot; otherwise it
is reported as not updated and gets the tools when it is replaced from the updated image.

In the Rust version, `kinhin toolchains add` also:

- edits a `toolchains:` section that is written on one line,
- counts only macOS VMs towards the limit of two, and needs no free one for a Linux image,
- leaves a Docker image alone if it was rebuilt while the tools were being added, and asks you to run the command again,
- leaves no half-made image or VM behind when you press Ctrl-C (exit code 130), and
- changes nothing, not even `config.yaml`, when it cannot read which instances are running.

## The shared download cache

A host-side cache at `~/Library/Application Support/Kinhin/toolchain-cache/` lets repeated bakes and installs skip
re-downloading mise tools, Homebrew bottles, npm packages, Flutter SDKs, Go modules, Gradle, NuGet and browsers.
Turn it on per project:

```yaml
projects:
  - pattern: "acme/api"
    share_cache: true
```

The cache is mounted into that project's bakes and runners, in a subdirectory of its own for each repository (with a
pattern like `acme/*`, each matching one), and each repository gets its own image too. Those images count towards `max_project_images`. Runners get it only
under [`isolation: shared`](isolation.md#the-isolation-setting-for-ci-jobs) (a private copy per instance, whose writes
are discarded) or `none` (the cache itself): under `strict`, the default when `isolation:` is unset, they do not. It is off by
default and always off for fork PRs and jobs of unknown origin (GitHub scale-set, Gitea and Forgejo jobs). On Linux container runtimes it is bind-mounted at `/var/kinhin-cache` in runners. The Apple container bake is a `container build`, which cannot mount host folders, so it does not use the cache.

> **Don't enable it for untrusted code.** Under `isolation: none` the cache is writable by jobs and holds things later jobs _execute_ (Cargo's `bin/`,
> Flutter SDKs, Playwright browsers, Gradle init scripts). A hostile job could plant a binary there that a later job runs.
> Jobs under `none` write a directory that bakes and `shared` runners never read, and per-repository subdirectories keep
> repos from poisoning each other. But a forge may hand a runner started for one repository to a job of another in the
> same account, and that job then uses the first one's cache. Leave `share_cache` off on a fleet that runs outside contributors' PRs.

### Expiry and pruning

The cache expires entries unused for 30 days and evicts least-recently-used entries beyond 50 GB. A one-hour grace
window means a prune never races a live download. Pruning only touches this regenerable cache, never images or running
VMs.

```yaml
# config.yaml
toolchain_cache:
  auto_prune: true   # after each bake, and daily while the fleet runs (default true)
  max_age_days: 30   # 0 = never expire (default 30)
  max_gb: 50         # 0 = unlimited (default 50)
max_project_images: 8
```

Sweep by hand with `kinhin toolchains prune [--dry-run]`. `kinhin doctor` reports the cache size and each project's
share state.

### Tart's pull cache

Tart keeps every pulled OCI layer in its own cache (`$TART_HOME/cache/OCIs`, default `~/.tart/cache/OCIs`), which
`toolchain_cache:` does not cover. It grows without bound unless you bound it. `tart_cache:` runs `tart prune` with
your limits, in the same daily sweep and in its own `prune_tart_cache` healing fix on disk pressure:

```yaml
# config.yaml
tart_cache:
  max_gb: 100        # least-recently-used entries beyond this size are removed (unset or 0 = no size limit)
  max_age_days: 30   # entries unused for this many days are removed (unset or 0 = no age limit)
```

With neither bound set, kinhin leaves Tart's cache alone. The prune removes cache entries only: local VMs and running
clones are never touched, and an image whose layers were pruned is downloaded again on its next pull.
