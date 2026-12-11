#!/bin/bash
# Table test for scripts/ci-changes.sh: each case is a list of changed paths and the expected `swift`/`filter`/`website` output.
# Runs in CI's docs job and scripts/check.sh. No toolchain needed.
set -euo pipefail

cd "$(dirname "$0")/.."

failures=0

expect() { # expect <swift> <filter> <website> <path>...
    local want_swift=$1 want_filter=$2 want_website=$3
    shift 3
    local out
    out=$(printf '%s\n' "$@" | bash scripts/ci-changes.sh --stdin)
    local got_swift got_filter got_website
    got_swift=$(sed -n 's/^swift=//p' <<<"$out")
    got_filter=$(sed -n 's/^filter=//p' <<<"$out")
    got_website=$(sed -n 's/^website=//p' <<<"$out")
    if [[ $got_swift != "$want_swift" || $got_filter != "$want_filter" || $got_website != "$want_website" ]]; then
        echo "FAIL: $* -> swift=$got_swift filter='$got_filter' website=$got_website (want swift=$want_swift filter='$want_filter' website=$want_website)"
        failures=$((failures + 1))
    fi
}

expect false "" true docs/guide.md
expect false "" true website/package.json
# website + docs + skills + video + design, no website? website/package.json triggers website.
expect false "" true website/package.json
expect false "" true docs/a.md
expect false "" false skills/kinhin-x/SKILL.md
expect false "" false video/script/launch.json
expect false "" false design/kinhin-app.fig
expect false "" false npm/cli/bin/kinhin.js npm/test/launcher.test.js
expect false "" false packaging/homebrew/Casks/kinhin.rb packaging/verify-signature.sh
expect true "" false npm/build.sh scripts/install.sh
expect false "" false README.md
expect false "" false CHANGELOG.md
expect false "" false CONTRIBUTING.md
expect false "" false Tests/E2E/E2ETests/CLITests.swift
expect false "" false # no files at all
expect true "KinhinCLITests" false Sources/kinhin/Main.swift
expect true "KinhinCLITests" true Sources/kinhin/Main.swift Tests/KinhinCLITests/FooTests.swift docs/a.md
expect true "KinhinAppTests" false Sources/kinhin-app/AppView.swift
expect true "KinhinCLITests|KinhinAppTests" false Sources/kinhin/Main.swift Sources/kinhin-app/AppView.swift
expect true "" false Sources/KinhinKit/Core/Thing.swift
expect true "" false Sources/KinhinKit/Core/Thing.swift Sources/kinhin/Main.swift
expect true "" false Tests/KinhinKitTests/ThingTests.swift
expect true "" false Tests/KinhinTestSupport/Fake.swift Sources/kinhin/Main.swift
expect true "" false Package.swift
expect true "" false Package.resolved
expect true "" false scripts/check.sh
expect true "" false .github/workflows/ci.yml
expect true "" false templates/mobile/App.swift
expect true "" false Tests/Fixtures/x.json
expect true "" false some-new-top-level-file.txt
expect true "" true docs/a.md Package.swift
# Markdown below the root is not docs: a bundled resource or a fixture.
expect true "KinhinAppTests" false Sources/kinhin-app/Resources/ForgeIcons/README.md
expect true "" false Tests/Fixtures/notes.md
# Files Swift tests read from the repository.
expect true "" false video/themes/dark.json
expect true "" false video/music/catalog.json
expect true "" false video/adapters/kinhin/demos/example.json
expect true "" true docs/telemetry/metrics.md
expect true "" true docs/telemetry/metrics.md docs/guide.md
expect false "" false video/adapters/kinhin/launch.json
expect false "" true docs/forges/azuredevops.md
# website-check script itself.
expect false "" true scripts/website-check.sh

if [[ $failures -ne 0 ]]; then
    echo "ci-changes test: $failures case(s) failed" >&2
    exit 1
fi
echo "ci-changes test: all cases passed"
