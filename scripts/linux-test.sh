#!/bin/bash
# Run the Swift tests on Linux.
#
#   scripts/linux-test.sh
#
# One serial run of the whole bundle, as `swift test` does, with a time limit so a stuck run fails instead of holding
# the job. Tests/CLinuxTestWake deals with the way XCTest on Linux used to get stuck.
set -euo pipefail

cd "$(dirname "$0")/.."

swift build --build-tests
timeout 1500 "$(swift build --show-bin-path)/kinhinPackageTests.xctest"
