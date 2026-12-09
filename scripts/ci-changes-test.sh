#!/bin/bash
# Table test for scripts/ci-changes.sh: each case is a list of changed paths and the expected `swift`/`filter`/`website`/`tsan` output.
# Runs in CI's docs job and scripts/check.sh. No toolchain needed.
set -euo pipefail

cd "$(dirname "$0")/.."

failures=0

expect() { # expect <swift> <filter> <website> <tsan> <path>...
    local want_swift=$1 want_filter=$2 want_website=$3 want_tsan=$4
    shift 4
    local out
    out=$(printf '%s\n' "$@" | bash scripts/ci-changes.sh --stdin)
    local got_swift got_filter got_website got_tsan
    got_swift=$(sed -n 's/^swift=//p' <<<"$out")
    got_filter=$(sed -n 's/^filter=//p' <<<"$out")
    got_website=$(sed -n 's/^website=//p' <<<"$out")
    got_tsan=$(sed -n 's/^tsan=//p' <<<"$out")
    if [[ $got_swift != "$want_swift" || $got_filter != "$want_filter" || $got_website != "$want_website" || $got_tsan != "$want_tsan" ]]; then
        echo "FAIL: $* -> swift=$got_swift filter='$got_filter' website=$got_website tsan=$got_tsan (want swift=$want_swift filter='$want_filter' website=$want_website tsan=$want_tsan)"
        failures=$((failures + 1))
    fi
}

expect false "" true false docs/guide.md
expect false "" true false website/package.json
# website + docs + skills + video + design, no website? website/package.json triggers website.
expect false "" true false website/package.json
expect false "" true false docs/a.md
expect false "" false false skills/kinhin-x/SKILL.md
expect false "" false false video/script/launch.json
expect false "" false false design/kinhin-app.fig
expect false "" false false README.md
expect false "" false false CHANGELOG.md
expect false "" false false CONTRIBUTING.md
expect false "" false false Tests/E2E/E2ETests/CLITests.swift
expect false "" false false # no files at all
expect true "KinhinCLITests" false false Sources/kinhin/Main.swift
expect true "KinhinCLITests" true false Sources/kinhin/Main.swift Tests/KinhinCLITests/FooTests.swift docs/a.md
expect true "KinhinAppTests" false false Sources/kinhin-app/AppView.swift
expect true "KinhinCLITests|KinhinAppTests" false false Sources/kinhin/Main.swift Sources/kinhin-app/AppView.swift
expect true "" false false Sources/KinhinKit/Core/Thing.swift
expect true "" false false Sources/KinhinKit/Core/Thing.swift Sources/kinhin/Main.swift
expect true "" false false Tests/KinhinKitTests/ThingTests.swift
expect true "" false false Tests/KinhinTestSupport/Fake.swift Sources/kinhin/Main.swift
expect true "" false false Package.swift
expect true "" false false Package.resolved
expect true "" false false scripts/check.sh
expect true "" false false .github/workflows/ci.yml
expect true "" false false templates/mobile/App.swift
expect true "" false false Tests/Fixtures/x.json
expect true "" false false some-new-top-level-file.txt
expect true "" true false docs/a.md Package.swift
# Markdown below the root is not docs: a bundled resource or a fixture.
expect true "KinhinAppTests" false false Sources/kinhin-app/Resources/ForgeIcons/README.md
expect true "" false false Tests/Fixtures/notes.md
# Files Swift tests read from the repository.
expect true "" false false video/themes/dark.json
expect true "" false false video/music/catalog.json
expect true "" false false video/adapters/kinhin/demos/example.json
expect true "" true false docs/telemetry/metrics.md
expect true "" true false docs/telemetry/metrics.md docs/guide.md
expect false "" false false video/adapters/kinhin/launch.json
expect false "" true false docs/forges/azuredevops.md
# website-check script itself.
expect false "" true false scripts/website-check.sh

if [[ $failures -ne 0 ]]; then
    echo "ci-changes test: $failures case(s) failed" >&2
    exit 1
fi
echo "ci-changes test: all cases passed"
