# Build iOS apps in a Linux container (experimental)

Build an Xcode project for iOS in a kinhin Linux container, with no macOS VM, using the [SweetPad CLI](https://sweetpad.hyzyla.dev/) and Apple's open-source Swift Build.

[← Back to README](../README.md) · [Runner image recipes](runner-images.md) · [Toolchains](toolchains.md) · [Tasks](tasks.md)

> **Experimental.** kinhin does not install or manage any of this: you bake it with a provision script. SweetPad's Linux support is about a month old, and only what is listed under [What was tested](#what-was-tested) has been run.
>
> **Licence.** The Apple SDK has to come from your own Xcode. The Xcode and Apple SDKs Agreement limits the SDK to Apple-branded computers. A Linux container on a Mac is a grey area and a non-Apple Linux host is outside those terms. Whether your setup qualifies is yours to decide.

## Why

Apple allows two macOS VMs per Mac, so iOS jobs queue behind each other. A Linux container has no such limit. A job that only needs to compile (a pull-request build check, or producing the test bundles) can run in a container and leave the macOS VMs for the jobs that need a simulator or a signed archive.

## What was tested

On an Apple M5 Pro, in an arm64 `ubuntu:24.04` container with [strict isolation](isolation.md), SweetPad CLI 0.1.36, SDK exported from Xcode 27.2:

| Project | What it has | Result | Time |
| --- | --- | --- | --- |
| A small SwiftUI app | Asset catalog, storyboard launch screen, one SwiftPM dependency, unit and UI tests | Simulator build, device build and `test build`: 0 errors | 80 s, 73 s, 6 s |
| [CountriesSwiftUI](https://github.com/nalexn/clean-architecture-swiftui) | SwiftUI, SwiftPM dependencies | Simulator build: 0 errors | 46 s |
| [IceCubesApp](https://github.com/Dimillian/IceCubesApp) | Four app extensions, local packages | Simulator build: 0 errors | 3.7 min |

- **No project changes.** Each `.xcodeproj` was built as cloned.
- **The output is real.** The small app, built on Linux, was copied to a Mac: it was universal and ad-hoc signed, it installed and launched on Apple's Simulator (iOS 27.2), and `xcodebuild test-without-building` passed its 4 unit tests and 1 UI test.
- **It runs under strict isolation.** No extra privileges and no user namespaces. Network reach under strict was not checked separately for this page.
- **It runs as one kinhin task.** `kinhin task run` on the baked image cloned CountriesSwiftUI and built it (44 s) with `isolation: strict`. The time is from the original run; the repository keeps no record of it.
- **The provision script was run both ways:** as the script step of an Apple `container build` (145 s, about 5 minutes with the image export; the time is from the original run) and in a Docker container with the toolchain cache mounted. `kinhin image prepare` itself was not run for this page.

On x86-64 Linux (a plain Ubuntu 24.04 container, not kinhin's strict runtime), with SweetPad CLI 0.1.36 and Swift 6.4.2:

| Step | Result | Time |
| --- | --- | --- |
| `sweetpad setup --sdk` on a 1.0 GB SDK exported from a Mac | Imported; setup's sample iPhone build: 0 errors, 0 warnings | about 60 s |
| `sweetpad doctor --target ios` after the import | 0 problems, 4 warnings | - |
| `sweetpad test build` for `SweetpadCIApp` (SweetPad's fixture: an iOS app with a unit-test bundle), `generic/platform=iOS Simulator` | 0 errors, 9 warnings; `.xctestrun` written | 60 s |
| `sweetpad test run --xctestrun` on the same products, on Linux | Refused: exit 5, `running Apple test products needs a Mac with Xcode` | - |

- **Test build on Linux works; running the tests does not.** The build step passed. SweetPad's [Linux reference](https://sweetpad.hyzyla.dev/docs/cli/linux/reference) lists "Build unit and UI test products" as supported and "Run Apple tests, use the iOS Simulator" as needing a Mac with Xcode. The refusal above matches that.
- **The `.xctestrun` only appears for an iOS test target.** A macOS fixture built on Linux gave `xctestrunPath: null`, so check the report's `xctestrunNote` when the path is null.

## What was not tested

- **Signing and IPA export.** Device builds were unsigned, so there is no TestFlight or App Store path from Linux here. Keep [mobile releases](mobile-fastlane.md) on a macOS VM.
- **x86-64 Linux, for the table above.** The arm64 table is the only one with the CountriesSwiftUI and IceCubesApp builds. The x86-64 checks cover only the SDK import and the fixture test build.
- **Other project shapes.** CocoaPods, Core Data models, Metal shaders, bridging headers and very large projects.
- **Running the tests.** Tests are built on Linux and run on macOS ([below](#build-on-linux-test-on-macos)). On Linux, SweetPad refuses to run them.

## 0. Install the SweetPad CLI

On the Mac, where the SDK is exported:

```bash
brew install sweetpad-dev/tap/sweetpad
```

On Ubuntu or Debian, through APT (SweetPad's recommended route; from its [install guide](https://sweetpad.hyzyla.dev/docs/cli/linux/install)):

```bash
sudo apt-get install ca-certificates curl gnupg
curl -fsSLo /tmp/sweetpad-archive-keyring.asc \
  https://sweetpad-dev.github.io/sweetpad/apt/sweetpad-archive-keyring.asc
gpg --show-keys --with-fingerprint /tmp/sweetpad-archive-keyring.asc
# the fingerprint must be: BD4A 4E59 600E EECC 7D9A  9DA7 BA44 850D FB32 ACC9
sudo install -Dm644 /tmp/sweetpad-archive-keyring.asc \
  /etc/apt/keyrings/sweetpad-archive-keyring.asc
sudo tee /etc/apt/sources.list.d/sweetpad.sources >/dev/null <<'EOF'
Types: deb
URIs: https://sweetpad-dev.github.io/sweetpad/apt
Suites: stable
Components: main
Signed-By: /etc/apt/keyrings/sweetpad-archive-keyring.asc
EOF
sudo apt-get update
sudo apt-get install sweetpad
```

Without root, or on another distribution, use the release tarball. This is the x86-64 package; on arm64, use `linux-arm64` and its checksum `baae1c7ed6e4dac908d85993bc6f3688ef4bb60b5e6f7387b40e1183b9f5bc80`:

```bash
curl -fsSL -o sweetpad.tgz \
  https://github.com/sweetpad-dev/sweetpad/releases/download/cli-v0.1.36/sweetpad-cli-0.1.36-linux-x64.tar.gz
echo "92e2caf0bd25923124f13232809c9193d3310bd2727ef6febfec3dc8d6ae63eb  sweetpad.tgz" | sha256sum -c -
mkdir pkg && tar -xzf sweetpad.tgz -C pkg
sudo install -D -m 0755 pkg/sweetpad /usr/local/bin/sweetpad
sudo rm -rf /usr/local/libexec/sweetpad && sudo mkdir -p /usr/local/libexec
sudo cp -R pkg/libexec/sweetpad /usr/local/libexec/sweetpad
sweetpad --version
```

The CLI looks for its helpers in `libexec/sweetpad` beside its binary, so keep that copy.

## 1. Export the SDK from your Xcode

On the Mac, with the CLI from step 0:

```bash
sweetpad sdk export --xcode /Applications/Xcode.app --output-file "$HOME/apple-sdk.tar.gz"
```

The archive is about 1 GB for Xcode 27.2 (1,006,024,740 bytes in the export tested here), and a `.sha256` file is written beside it. Move both files together. The import checks the archive against a file named `<archive name>.sha256`, and the hash line can name any file. If the transfer is too big for one upload, split the archive and join the parts in order on the Linux host before the import. Export again after you upgrade Xcode, then rebuild the image.

## 2. Bake the image

Copy [`examples/linux-ios-build/provision-ios-build.sh`](../examples/linux-ios-build/provision-ios-build.sh) and give it to a pool of its own, so the SDK bakes into that image only. The script installs a pinned, checksum-verified SweetPad CLI, has it install its Swift toolchain and import your SDK, points `/bin/sh` at bash, and ends with `sweetpad doctor --target ios`, so a bake that cannot build fails.

The bake has to read the SDK archive, and the two Linux runtimes differ.

**Docker.** A Docker bake mounts the [toolchain cache](toolchains.md#the-shared-download-cache). Put the archive there and leave the script's `SDK_URL` empty:

```bash
mkdir -p "$HOME/Library/Application Support/Kinhin/toolchain-cache/apple-sdk"
mv "$HOME/apple-sdk.tar.gz" "$HOME/apple-sdk.tar.gz.sha256" "$HOME/Library/Application Support/Kinhin/toolchain-cache/apple-sdk/"
```

```yaml
docker:
  image: kinhin-ci-linux-ios
  provision_script: "~/kinhin/provision-ios-build.sh"
```

```bash
kinhin image prepare --docker
```

**Apple container.** This bake has no such mount, so serve the archive to the build for as long as it runs. One way is a file server bound to the address containers reach the Mac on, so nothing else on your network can read it:

```bash
cd "$HOME" && python3 -m http.server 8765 --bind 192.168.64.1
```

Set `SDK_URL` (here `http://192.168.64.1:8765/apple-sdk.tar.gz`) and `SDK_SHA256` (from the `.sha256` file) at the top of your copy of the script, then bake, and stop the server when the bake ends:

```yaml
container:
  pools:
    ios-build: # runs-on: [self-hosted, arm64, linux, kinhin-container-ios-build]
      image: kinhin-ci-linux-ios
      cpus: 6
      memory_gb: 16
      provision_script: "~/kinhin/provision-ios-build.sh"
```

```bash
kinhin image prepare --container --pool ios-build
```

Keep `runners_per_vm` at 1 for this pool: the SDK and the Swift toolchain are installed in root's home, and jobs in a shared container do not run as root.

### Import the SDK on a plain Linux host

The script does this inside the image. To do it on a host of your own, with the same CLI from step 0:

```bash
sweetpad setup --no-sdk --install-system-packages --non-interactive   # host packages and Swift only
# only if you split the archive for transfer: join the parts in order
cat part-aa part-ab part-ac part-ad > apple-sdk.tar.gz
# the checksum file must be named <archive>.sha256
sweetpad setup --sdk ./apple-sdk.tar.gz --install-system-packages --non-interactive --json
sweetpad doctor --target ios
```

Setup builds a sample iPhone app to check the import. `setup --no-sdk` expects Swift 6.4.2, on `PATH` or at `~/swift/swift-6.4.2-RELEASE`, and fetches it from `download.swift.org`. Where that host can't be reached, install that release yourself first, then run setup again. This is what happened in the container tested here: setup's downloader could not resolve the host, so the release was installed by hand, and setup then configured the toolchain.

## 3. Build

As a [task](tasks.md):

```yaml
tasks:
  - name: ios-build
    run: |
      set -e
      git clone -q --depth 1 https://github.com/nalexn/clean-architecture-swiftui.git app && cd app
      sweetpad build --project CountriesSwiftUI.xcodeproj --scheme CountriesSwiftUI \
        --configuration Debug --destination "generic/platform=iOS Simulator" --non-interactive \
        -- -derivedDataPath dd CODE_SIGNING_ALLOWED=NO
    isolation: strict
    runtime: container
    image: kinhin-ci-linux-ios
    timeout: 30m
```

```bash
kinhin task run ios-build
```

As a CI job, with the pool's label:

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux, kinhin-container-ios-build]
    steps:
      - uses: actions/checkout@v4
      - run: |
          sweetpad build --project MyApp.xcodeproj --scheme MyApp --configuration Debug \
            --destination "generic/platform=iOS Simulator" --non-interactive \
            -- -derivedDataPath dd CODE_SIGNING_ALLOWED=NO
```

Everything after `--` is passed on as `xcodebuild` build settings and options. Use `--destination "generic/platform=iOS"` for a device build.

## Build on Linux, test on macOS

`sweetpad test build` produces the test bundles and an `.xctestrun` file without running anything. A macOS job can then run them with no compile step:

```yaml
jobs:
  build:
    runs-on: [self-hosted, linux, kinhin-container-ios-build]
    steps:
      - uses: actions/checkout@v4
      - run: |
          sweetpad test build --project MyApp.xcodeproj --scheme MyApp \
            --destination "generic/platform=iOS Simulator" --non-interactive \
            -- -derivedDataPath dd CODE_SIGNING_ALLOWED=NO
      - uses: actions/upload-artifact@v4
        with:
          name: test-products
          path: dd/Build/Products
  test:
    needs: build
    runs-on: [self-hosted, macOS, kinhin-xcode]
    steps:
      - uses: actions/download-artifact@v4
        with:
          name: test-products
          path: Products
      - run: |
          xcodebuild test-without-building -xctestrun Products/*.xctestrun \
            -destination "platform=iOS Simulator,name=iPhone 17"
```

The second half was run by hand, by copying the products to a Mac and running `xcodebuild test-without-building`; the two-job workflow above was not run as CI, and its artifact paths and `Products/*.xctestrun` glob were not checked in a run.

SweetPad documents a different way to run the products on a Mac: tar the whole `Products` folder, copy it over, then run `sweetpad test run --xctestrun` with the manifest named by `data.xctestrunPath` in the build report. That path rewrites the test's environment paths for the Mac. This was not run on a Mac here; see [SweetPad's Linux testing guide](https://sweetpad.hyzyla.dev/docs/cli/linux/signing-and-testing).

On Linux the run itself is refused. `sweetpad test run --xctestrun` on the products from `sweetpad test build` exits with code 5 and says `running Apple test products needs a Mac with Xcode`. The build runs on Linux; the tests run on a Mac.

## Troubleshooting

| You see | Cause | Fix |
| --- | --- | --- |
| `bwrap: Creating new namespace failed` | `/bin/sh` is not bash, so SweetPad tries its sandbox helper, which a container cannot start | `ln -sf bash /bin/sh` in the image (the script does this) |
| `no SDK archive at /var/kinhin-cache/…` during the bake | The archive is not in the toolchain cache and `SDK_URL` is empty | See [step 2](#2-bake-the-image) |
| `Could not determine path to developer directory` | sweetpad could not find the pinned Swift toolchain | Run `sweetpad setup`, then `sweetpad doctor --target ios` (SweetPad's [troubleshooting](https://sweetpad.hyzyla.dev/docs/cli/troubleshooting)) |
| `running Apple test products needs a Mac with Xcode` (exit 5) | `sweetpad test run` on Linux. Linux builds the test products but does not run them | Copy the products and the `.xctestrun` to a Mac and run them there ([above](#build-on-linux-test-on-macos)) |
| `xctestrunPath` is `null` in the build report | The scheme's tests are a macOS target, so no iOS manifest is written (seen with a macOS fixture) | Build a scheme with an iOS unit-test bundle; `xctestrunNote` in the report says what was missing |
| `can't reach download.swift.org` from `sweetpad setup` | Setup's downloader could not resolve the host from this network | Install Swift 6.4.2 yourself at `~/swift/swift-6.4.2-RELEASE` (or on `PATH`), then run setup again |
| `no free instance slot` from `kinhin task run` | Every instance slot is taken; on Apple `container`, containers kinhin did not start count too, including the image builder a bake leaves running | `container builder stop`, stop another container, or raise [`max_runners`](scaling.md) |

The research behind this page, including the Hackintosh and simulator-on-Linux routes that are not part of it, is in [docs/plans/ios-on-linux.md](https://github.com/RabinApps/kinhin/blob/main/docs/plans/ios-on-linux.md).
