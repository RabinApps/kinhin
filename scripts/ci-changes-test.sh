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
expect false "" false .github/workflows/codeql.yml
expect false "" false .github/workflows/e2e.yml .github/workflows/video.yml
expect true "" false .github/workflows/codeql.yml .github/workflows/ci.yml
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
expect true "" true docs/schema/config.schema.json
expect true "" true docs/telemetry/metrics.md docs/guide.md
expect false "" false video/adapters/kinhin/launch.json
expect false "" true docs/forges/azuredevops.md
# The Rust workspace selects no Swift work, unless Swift changed too.
expect false "" false crates/kinhin-core/src/lib.rs crates/kinhin-cli/README.md crates/allowed-dependencies.json
expect false "" false Cargo.toml Cargo.lock rust-toolchain.toml rustfmt.toml clippy.toml deny.toml
expect false "" false scripts/rust-check.sh scripts/rust/coverage.mjs .github/workflows/rust.yml
# Neither does the Flutter app.
expect false "" false app/lib/main.dart app/macos/Runner/MainFlutterWindow.swift scripts/app-check.sh .github/workflows/app.yml
expect false "" false packaging/app/linux/control scripts/app-package.sh scripts/app-package/linux.sh scripts/app-package-test.sh
expect true "KinhinCLITests" false crates/kinhin-cli/src/main.rs Sources/kinhin/Main.swift
expect true "" false crates/kinhin-core/src/lib.rs Package.swift
# website-check script itself.
expect false "" true scripts/website-check.sh

expect_linux() { # expect_linux <true|false> <path>...
    local want=$1
    shift
    local got
    got=$(printf '%s\n' "$@" | bash scripts/ci-changes.sh --stdin | sed -n 's/^linux=//p')
    if [[ $got != "$want" ]]; then
        echo "FAIL: $* -> linux=$got (want $want)"
        failures=$((failures + 1))
    fi
}

# The Linux jobs: skipped for app-only changes, since the app is not built there.
expect_linux false Sources/kinhin-app/AppView.swift
expect_linux false Sources/kinhin-app/AppView.swift Tests/KinhinAppTests/FooTests.swift docs/a.md
expect_linux false docs/guide.md
expect_linux true Sources/kinhin/Main.swift
expect_linux true Sources/kinhin/Main.swift Sources/kinhin-app/AppView.swift
expect_linux true Sources/KinhinKit/Core/Thing.swift Sources/kinhin-app/AppView.swift
expect_linux true Package.swift

expect_jobs() { # expect_jobs <video> <npm> <scripts> <path>...
    local want="video=$1 npm=$2 scripts=$3"
    shift 3
    local out got
    out=$(printf '%s\n' "$@" | bash scripts/ci-changes.sh --stdin)
    got="video=$(sed -n 's/^video=//p' <<<"$out") npm=$(sed -n 's/^npm=//p' <<<"$out") scripts=$(sed -n 's/^scripts=//p' <<<"$out")"
    if [[ $got != "$want" ]]; then
        echo "FAIL: $* -> $got (want $want)"
        failures=$((failures + 1))
    fi
}

# Which of the non-Swift jobs a change needs: a website edit runs none of them.
expect_jobs false false false website/src/app/globals.css
expect_jobs false false false website/package.json skills/kinhin-x/SKILL.md README.md
expect_jobs true false false docs/guide.md
expect_jobs true false false video/script/launch.json
expect_jobs false true false npm/cli/bin/kinhin.js
expect_jobs false true false packaging/homebrew/Casks/kinhin.rb
expect_jobs false false false packaging/app/windows/kinhin.wxs scripts/app-package/windows.sh
expect_jobs false true false LICENSE
expect_jobs false false false Sources/kinhin/Main.swift
expect_jobs true true true Sources/KinhinKit/Core/Thing.swift
expect_jobs true true true .github/workflows/ci.yml
expect_jobs false false false .github/workflows/codeql.yml
expect_jobs true true true scripts/ci-changes.sh
expect_jobs true true true some-new-top-level-file.txt
expect_jobs true false false video/themes/dark.json
expect_jobs false false false crates/kinhin-core/src/lib.rs Cargo.toml

expect_rust() { # expect_rust <true|false> <path>...
    local want=$1
    shift
    local got
    got=$(printf '%s\n' "$@" | bash scripts/ci-changes.sh --stdin | sed -n 's/^rust=//p')
    if [[ $got != "$want" ]]; then
        echo "FAIL: $* -> rust=$got (want $want)"
        failures=$((failures + 1))
    fi
}

expect_rust true crates/kinhin-core/src/lib.rs
expect_rust true Cargo.lock
expect_rust true deny.toml docs/guide.md
expect_rust true scripts/rust/unsafe.mjs
expect_rust true docs/schema/rpc.schema.json
expect_rust true some-new-top-level-file.txt
expect_rust false docs/telemetry/metrics.md
expect_rust false Sources/KinhinKit/Core/Thing.swift
expect_rust false Package.swift website/package.json

# The Flutter app's gate.
expect_flutter() { # expect_flutter <true|false> <path>...
    local want=$1
    shift
    local got
    got=$(printf '%s\n' "$@" | bash scripts/ci-changes.sh --stdin | sed -n 's/^flutter=//p')
    if [[ $got != "$want" ]]; then
        echo "FAIL: $* -> flutter=$got (want $want)"
        failures=$((failures + 1))
    fi
}
expect_flutter true app/lib/main.dart
expect_flutter true crates/kinhin-schema/dart/lib/src/wire.dart
expect_flutter true docs/guide.md some-new-top-level-file.txt
expect_flutter false crates/kinhin-core/src/lib.rs
expect_flutter false Sources/kinhin-app/main.swift docs/guide.md

if [[ $failures -ne 0 ]]; then
    echo "ci-changes test: $failures case(s) failed" >&2
    exit 1
fi
echo "ci-changes test: all cases passed"
