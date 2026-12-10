#!/bin/bash
# Run the Swift tests on Linux, one test class per process.
#
#   scripts/linux-test.sh      after nothing else: builds the tests, then runs every class
#
# XCTest on Linux can stop for good partway through a run, whatever the test, so one `swift test` over the whole
# package is not reliable there. Each class gets its own process on one CPU, with a time limit. A class that runs out
# of time is tried again; a class that fails or crashes is not.
set -euo pipefail

cd "$(dirname "$0")/.."

limit=300 # seconds; the guest script classes take about 150 on Linux
tries=3

swift build --build-tests
bundle="$(swift build --show-bin-path)/kinhinPackageTests.xctest"
classes="$(swift test list --skip-build | sed 's#/.*##' | sort -u)"
[ -n "$classes" ] || { echo "linux-test: no test classes found" >&2; exit 1; }

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
total=0
failed=""
for class in $classes; do
    total=$((total + 1))
    for try in $(seq 1 "$tries"); do
        status=0
        timeout "$limit" taskset -c 0 "$bundle" "$class" >"$log" 2>&1 || status=$?
        [ "$status" -eq 124 ] || break
        echo "linux-test: $class ran out of time (try $try of $tries)"
    done
    if [ "$status" -ne 0 ]; then
        failed="$failed $class"
        echo "== $class failed (exit $status)"
        grep -E ': error: |Fatal error' "$log" | head -20 || tail -5 "$log"
    fi
done

if [ -n "$failed" ]; then
    echo "linux-test: failed:$failed" >&2
    exit 1
fi
echo "linux-test: $total classes passed"
