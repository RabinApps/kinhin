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

## What was not tested

- **Signing and IPA export.** Device builds were unsigned, so there is no TestFlight or App Store path from Linux here. Keep [mobile releases](mobile-fastlane.md) on a macOS VM.
- **x86-64 Linux.** SweetPad ships an x64 build and the script picks it, but only arm64 was run.
- **Other project shapes.** CocoaPods, Core Data models, Metal shaders, bridging headers and very large projects.
- **Running the tests.** Tests are built on Linux and run on macOS ([below](#build-on-linux-test-on-macos)).

## 1. Export the SDK from your Xcode

On the Mac, install the SweetPad CLI (the `macos-universal` archive from its [releases](https://github.com/sweetpad-dev/sweetpad/releases)), then:

```bash
sweetpad sdk export --xcode /Applications/Xcode.app --output-file "$HOME/apple-sdk.tar.gz"
```

The archive is about 1 GB for Xcode 27.2, and a `.sha256` file is written beside it. Export again after you upgrade Xcode, then rebuild the image.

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

SweetPad documents a different way to run the products on a Mac: copy the whole `Products` folder as a tar archive, then run `sweetpad test run --xctestrun` with the manifest named by `data.xctestrunPath` in the build report. Use that path to rewrite the test's environment paths for the Mac. This was not run here; see [SweetPad's Linux testing guide](https://sweetpad.hyzyla.dev/docs/cli/linux/signing-and-testing).

## Troubleshooting

| You see | Cause | Fix |
| --- | --- | --- |
| `bwrap: Creating new namespace failed` | `/bin/sh` is not bash, so SweetPad tries its sandbox helper, which a container cannot start | `ln -sf bash /bin/sh` in the image (the script does this) |
| `no SDK archive at /var/kinhin-cache/…` during the bake | The archive is not in the toolchain cache and `SDK_URL` is empty | See [step 2](#2-bake-the-image) |
| `Could not determine path to developer directory` | sweetpad could not find the pinned Swift toolchain | Run `sweetpad setup`, then `sweetpad doctor --target ios` (SweetPad's [troubleshooting](https://sweetpad.hyzyla.dev/docs/cli/troubleshooting)) |
| `no free instance slot` from `kinhin task run` | Every instance slot is taken; on Apple `container`, containers kinhin did not start count too, including the image builder a bake leaves running | `container builder stop`, stop another container, or raise [`max_runners`](scaling.md) |

The research behind this page, including the Hackintosh and simulator-on-Linux routes that are not part of it, is in [docs/plans/ios-on-linux.md](https://github.com/RabinApps/kinhin/blob/main/docs/plans/ios-on-linux.md).
