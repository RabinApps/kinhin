#!/bin/bash
# Run the Swift tests on Linux.
#
#   KINHIN_HOST_PLATFORM=macos scripts/linux-test.sh     every test; most describe a Mac fleet
#   scripts/linux-test.sh --linux-host                   the tests below, judged as the Linux host this is
#
# One serial run of the whole bundle, as `swift test` does, with a time limit so a stuck run fails instead of holding
# the job. Tests/CLinuxTestWake deals with the way XCTest on Linux used to get stuck.
set -euo pipefail

cd "$(dirname "$0")/.."

# Suites that pass without KINHIN_HOST_PLATFORM: what kinhin decides by itself on Linux, and the sandbox and task
# suites, which name the platform they test.
linux_host=(
    LinuxHostDefaultsTests
    SandboxLinuxTests
    SandboxPolicyTests
    SandboxReadRulesTests
    SandboxRequirementsTests
    SandboxTaskExecutorTests
    SrtLauncherTests
)

swift build --build-tests
bundle="$(swift build --show-bin-path)/kinhinPackageTests.xctest"

if [ "${1:-}" != --linux-host ]; then
    exec timeout 1500 "$bundle"
fi

unset KINHIN_HOST_PLATFORM
for suite in "${linux_host[@]}"; do
    output="$(timeout 300 "$bundle" "KinhinKitTests.$suite" 2>&1)" || { echo "$output"; exit 1; }
    # XCTest also succeeds when it finds no such suite, or skips all of it.
    if ! grep -q "Test Suite '$suite' passed" <<< "$output" || grep -q "' skipped (" <<< "$output"; then
        echo "$output"
        echo "linux-test: $suite did not run in full" >&2
        exit 1
    fi
    echo "$suite: $(grep -m1 "Executed" <<< "$output" | sed 's/^[[:space:]]*//')"
done
