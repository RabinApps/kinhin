# iOS builds and the iOS Simulator on Linux: feasibility results

Status: experiment finished on 2026-12-17, nothing implemented. This records what was run, what worked, and what kinhin would need before any of it becomes a feature.

The question was whether a kinhin Linux container can build, run and test Xcode / iOS projects, so that iOS CI does not need a macOS VM for every job.

## Summary

| Route | Result | Evidence |
| --- | --- | --- |
| Hackintosh (x86 macOS under QEMU) in a Linux container | Boots, too slow to use | Sequoia recovery installer after about 25 minutes under emulation |
| KVM inside Apple `container` | Works with a custom kernel | `/dev/kvm` present, `qemu-system-aarch64 -accel kvm` starts |
| Build an unmodified `.xcodeproj` on arm64 Linux | Works | Three projects built with zero errors inside a strict kinhin container |
| Linux-built app on Apple's Simulator on macOS | Works | Installed, launched, 5 of 5 tests passed |
| iOS Simulator in Docker on Linux | Works | Home screen in 83 s, app runs, 5 of 5 tests passed, default Docker security settings |
| iOS Simulator in Apple `container` | Works with a custom kernel only | Home screen in 59 s |
| iOS Simulator in a strict kinhin container | Fails | Stock kernel lacks `CONFIG_CROSS_MEMORY_ATTACH`; tasks cannot pass a kernel |

An unmodified Xcode project was built on Linux, then installed, launched and tested in Apple's iOS 27.2 simulator runtime inside a plain `docker run` container, with no macOS in the run.

## Setup

- **Host:** Apple M5 Pro, 64 GB, macOS 27.2.1, Xcode 27.2 with the iOS 27.2 simulator runtime, Apple `container` 1.7.1, Docker Desktop 29, tart 2.42.
- **kinhin:** `0.0.1-beta-10`, built from `claude/kinhin-beta-10-launch-a49834` in a separate worktree, with a scratch config through `KINHIN_SUPPORT_DIR`.
- **Test project (KinhinDemo):** a SwiftUI app as a real `.xcodeproj` with an asset catalog, a storyboard launch screen, one SwiftPM dependency (swift-collections), four unit tests and one UI test.
- **Reference:** the same project built and tested with Xcode 27.2 in a tart macOS VM: `test build` 14 s, simulator boot 56 s, 5 of 5 tests passed.

## Hackintosh

OSX-KVM's OpenCore plus a Sequoia recovery image from Apple, under `qemu-system-x86_64` with TCG, in an arm64 Linux container.

- A Mac's Linux guests are arm64, so KVM cannot accelerate an x86 guest; QEMU falls back to full emulation.
- The OpenCore picker appeared at about 30 s; the recovery installer was reached after about 25 minutes. A real Mac takes about a minute.
- Stopped there: an install and an Xcode build at that speed are not practical.
- An arm64 macOS guest under Linux KVM is not available either: QEMU's `vmapple` machine works only with macOS's own hypervisor.

## KVM in Apple `container`

`container run --virtualization --kernel <Image>` with an arm64 kernel built with `CONFIG_KVM=y` exposes `/dev/kvm`, and `qemu-system-aarch64 -accel kvm` starts. The stock kernel (6.18.56) has no KVM. This was run with `container` directly, because kinhin tasks do not pass `container.flags` and strict isolation refuses `--kernel` and `--virtualization`.

## Building Xcode projects on Linux

Tool: the SweetPad CLI 0.1.36, which drives Apple's open-source Swift Build (6.4.0) and supplies stand-ins for `actool`, `ibtool`, `codesign` and `lipo`. It needs an SDK archive exported from an Xcode install on a Mac (`sweetpad sdk export`, about 1 GB for Xcode 27.2), then `sweetpad setup --sdk` on Linux.

All builds ran on arm64 Linux inside a strict kinhin container (`isolation: strict`, runtime `container`), started by `kinhin task run` and driven by exec. Afterwards the CountriesSwiftUI build was repeated as one self-contained strict task on a baked image; the recipe is in [Build iOS apps in a Linux container](../ios-on-linux-builds.md).

| Project | Destination | Result | Time |
| --- | --- | --- | --- |
| KinhinDemo | iOS Simulator | 0 errors | 80 s |
| KinhinDemo | iOS Simulator, `test build` | 0 errors, `.xctestrun` produced | 6 s |
| KinhinDemo | iOS device | 0 errors, unsigned arm64 | 73 s |
| CountriesSwiftUI (nalexn/clean-architecture-swiftui) | iOS Simulator | 0 errors, 6 warnings | 46 s |
| IceCubesApp, with four app extensions | iOS Simulator | 0 errors, 2 warnings | 220 s |

- **Setup time:** `sweetpad setup` took 75 s.
- **One fix was needed:** SweetPad sandboxes with `bwrap`, which fails in the strict container (user namespaces are off). Pointing `/bin/sh` at bash, as SweetPad's container notes say, avoids it.
- **Checked on macOS:** the Linux-built KinhinDemo was universal (x86_64 and arm64) and ad-hoc signed, and its `Assets.car` held the expected assets. On Apple's Simulator (iPhone 17, iOS 27.2) it installed, launched and drew the right screen, and `xcodebuild test-without-building` passed 4 unit tests and 1 UI test.

Build command:

```bash
sweetpad build --project KinhinDemo.xcodeproj --scheme KinhinDemo --configuration Debug --destination "generic/platform=iOS Simulator" --json --non-interactive -- -derivedDataPath dd CODE_SIGNING_ALLOWED=NO
```

## iOS Simulator on Linux

Tool: arm64sim 0.17.0.2-pre1 (a fork of x86sim), which runs Apple's unmodified simulator runtime on arm64 Linux through Darling. It was built from source in a strict kinhin container (23 minutes) and packed as an AppImage. It downloads the iOS 27.2 runtime (24B8117) from Apple.

### Results by environment

| Environment | Kernel, page size | Result |
| --- | --- | --- |
| Ubuntu VM (tart), no container | 7.0, 4 KB | Home screen in 81 s; app installed (5 s) and launched (3 s) |
| Docker Engine in that VM, `ubuntu:24.04`, default flags | 7.0, 4 KB | Home screen in 83 s; app installed and launched; 5 of 5 tests passed in 28 s |
| Same, with `--cap-drop ALL --security-opt no-new-privileges` | 7.0, 4 KB | Boots; app installed and launched |
| Same, with `--read-only` | 7.0, 4 KB | Fails at start: the tool writes to its home, `/tmp` and `/dev/shm` |
| Docker Desktop on the Mac | 7.0 linuxkit, 4 KB | Home screen in 92 s |
| Apple `container` with a custom kernel | 6.18, 16 KB | Home screen in 59 s |
| Strict kinhin container, stock kernel | 6.18, 4 KB | Fails: `process_vm_readv` is not implemented |

In containers the tool runs in its "nonroot" Darling mode, which needs no namespaces and no capabilities.

### What the image needs

- `libx11-6`. Without it Darling's `iokitd` aborts on start, `backboardd` waits on it forever, and the boot goes idle at about 46 s with no screen and no crash. This caused every early stall.
- `libvulkan1`.
- `llvm-18`, with `lipo` linked to `llvm-lipo`, for the test runner.
- The XCTest frameworks from Xcode's `iPhoneSimulator.platform` (they are in the SweetPad SDK archive), pointed to with `X86SIM_XCTEST_PLATFORMS`.
- A kernel with `CONFIG_CROSS_MEMORY_ATTACH`. Ubuntu's and Docker Desktop's have it; Apple `container`'s stock kernel does not.
- Graphics left on the default (software rendering). `x86sim gpu NAME set cpu` turns on Metal over lavapipe and gave a black screen.

### Commands

```bash
x86sim device create --model "iPhone 17 Pro" e1
x86sim fidelity e1 fast
x86sim start e1 --wait 120
x86sim --phone e1 wait home 900
x86sim --phone e1 install KinhinDemo.app
x86sim --phone e1 launch dev.kinhin.demo
x86sim --phone e1 test --xctestrun KinhinDemo-Debug-iphonesimulator.xctestrun --junit junit.xml
```

### Density (VM with 6 CPUs and 16 GB)

| Simulators in one container | Container memory, with page cache | Processes |
| --- | --- | --- |
| 1 | 5.9 GB | 162 |
| 2 | 7.2 GB | 315 |
| 3 | 8.7 GB | 457 |

- The third start waited about 2 minutes on the tool's own load limit.
- Each device takes about 1.9 GB of disk.

## Not verified

- **Networking in the simulator:** `x86sim openurl https://example.com` returned success, but the screen stayed on the home screen.
- **Signing and IPA export** for device builds.
- **x86-64 Linux hosts:** everything here is arm64 Linux in guests on one Mac. An x86 server would use upstream x86sim, which was not run.
- **Hardened variants:** a read-only root with writable volumes on the paths the tool uses, a stricter seccomp profile, running as root in the container.
- **Maturity of the simulator project:** a few weeks old, a fork with no stars and no independent review. Treat it as a prototype dependency.

## What kinhin would need

- **An image recipe** with the SweetPad toolchain, the exported Apple SDK, the simulator tool, the packages listed above, and `/bin/sh` pointed at bash.
- **A kernel with `CONFIG_CROSS_MEMORY_ATTACH`** for Apple `container` pools, or the Docker runtime for simulator jobs.
- **`container.flags` on tasks.** `VMTaskExecutor` passes the pool's image, CPUs and memory but no flags, so a task cannot use a custom kernel.
- **Slot counting for Apple `container` tasks.** They count every running container, including ones kinhin did not start, against instance slots; the Docker path filters those out. Two unrelated always-on containers were enough to refuse a task at the default `max_runners`.
- **A decision on strict isolation.** Strict refuses `--kernel`, so the simulator cannot run in a strict Apple `container` pool until the stock kernel has the option.
- **Routing.** The lower-risk split is to build on Linux and test on a macOS VM; that path was verified end to end with Apple's own Simulator.

## Licensing

- Apple's macOS licence allows macOS only on Apple hardware, with at most two macOS VMs per Mac.
- The Xcode and Apple SDKs Agreement limits the SDK and the simulator to Apple-branded computers. A Linux guest on a Mac is a grey area; a non-Apple Linux host is outside those terms, whether or not it works.

## Sources

- [Docker-OSX FAQ](https://github.com/sickcodes/Docker-OSX/blob/master/FAQ.md)
- [QEMU `vmapple`](https://www.qemu.org/docs/master/system/arm/vmapple.html)
- [Build Xcode projects on Linux (SweetPad)](https://sweetpad.hyzyla.dev/blog/2026/11/21/build-xcode-projects-on-linux/)
- [The next chapter in Swift build technologies](https://www.swift.org/blog/the-next-chapter-in-swift-build-technologies/)
- [x86sim](https://github.com/x86sim/x86sim)
- [arm64sim](https://github.com/arm64sim/arm64sim)
- [xtool](https://github.com/xtool-org/xtool)
