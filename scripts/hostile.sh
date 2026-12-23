#!/bin/bash
# Runs every live hostile suite against this Mac, and FAILS if any of them skips: a skipped attack verifies nothing.
# `scripts/check.sh` runs the same tests but lets them skip. Run this before a release (docs/releasing.md).
#
#   KINHIN_HOSTILE_GUEST_IMAGE=ubuntu:24.04 KINHIN_HOSTILE_DOCKER_IMAGE=<local image with bash and perl> \
#   KINHIN_HOSTILE_TART_IMAGE=<local macOS VM> KINHIN_HOSTILE_TART_LINUX_IMAGE=<local Linux VM> \
#     scripts/hostile.sh
#
# Needs, and names what is missing when it is not there:
#   - `srt` (the pinned version), Node and ripgrep (`KINHIN_SRT` names an `srt` that is not on PATH)
#   - the sandbox users (`sudo "$(command -v kinhin)" sandbox install`)
#   - Apple `container` with its services running, and the image above already local
#   - Tart and Softnet, both VM images already local, and no other VM running (stop the fleet first)
#     (RunnerUsersHostileLiveTests, several runners in one VM, uses the macOS image; RunnerUsersLinuxHostileLiveTests the Linux one,
#     which needs python3 or script in it for a terminal; OutsideRunnerHostileLiveTests, a Bitbucket runner outside its
#     VMs, uses the macOS image, which must trust kinhin's guest key in ~/.tart/ssh)
# Nothing is pulled or installed. The attacks target decoys, listeners and guests that the tests make and remove.
set -uo pipefail

cd "$(dirname "$0")/.."

# One line per XCTest class. A new live hostile suite goes here, and skips with a message naming what it needs.
suites=(
    SandboxHostileLiveTests
    SandboxHostileServiceLiveTests
    SandboxHostileBoundaryLiveTests
    SandboxLiveTests
    SandboxUserLiveTests
    SandboxUserHostileLiveTests
    RunnerSandboxHostileLiveTests
    StrictContainerHostileLiveTests
    KernelSurfaceHostileLiveTests
    GuestFirewallLiveTests
    DockerTaskHostileLiveTests
    DockerRegistryCacheHostileLiveTests
    TartHostileLiveTests
    TartCacheHostileLiveTests
    RunnerUsersHostileLiveTests
    RunnerUsersNetworkHostileLiveTests
    RunnerUsersLinuxHostileLiveTests
    OutsideRunnerHostileLiveTests
)

export KINHIN_LIVE_SANDBOX_USER=1

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

filter="$(IFS='|'; echo "${suites[*]}")"
# Serially: the guests and VM slots are shared.
swift test --build-system swiftbuild --filter "^KinhinKitTests\.(${filter})/" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

echo ""
failed=0

# A filter that matches nothing passes, so each suite must have run.
for suite in "${suites[@]}"; do
    if ! grep -qE "^Test Case '-\[KinhinKitTests\.${suite} [^]]+\]' (passed|failed|skipped)" "$log"; then
        echo "hostile: ${suite} did not run"
        failed=1
    fi
done

skipped="$(sed -nE 's/^.*-\[KinhinKitTests\.([^]]+)\] : Test skipped - (.*)$/  \1: \2/p' "$log")"
count="$(grep -cE "^Test Case '.*' skipped " "$log")"
if [[ $count -gt 0 ]]; then
    echo "hostile: ${count} attack(s) SKIPPED, so they verified nothing. Missing:"
    echo "$skipped"
    failed=1
fi

if [[ $status -ne 0 ]]; then
    echo "hostile: swift test failed (exit $status)"
    failed=1
fi

if [[ $failed -ne 0 ]]; then
    exit 1
fi
echo "hostile: every live hostile suite ran and passed"
