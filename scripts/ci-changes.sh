#!/bin/bash
# Decide which of CI's Swift work a pull request needs, from the files it changes.
#
#   scripts/ci-changes.sh <base-ref>       changed files = `git diff --name-only --no-renames <base-ref>...HEAD`
#   scripts/ci-changes.sh --stdin          changed files = one path per line on stdin (used by the test)
#
# Prints key=value lines (append them to $GITHUB_OUTPUT):
#   swift=true|false     false when every changed file is outside Swift's reach (docs, website, skills, video, design,
#                        npm, packaging, the Rust workspace, the Flutter app, workflows other than ci.yml)
#   filter=<regex>       empty = run the whole suite; otherwise a `swift test --filter` regex naming test targets
#   linux=true|false     false when swift=false, or when the only Swift changes are the app's (it is not built on Linux)
#   website=true|false   true when docs/, website/ or scripts/website-check.sh changed (drives website-check.sh)
#   video=true|false     true when the video suite's inputs may have changed (video/, docs/, or anything Swift or unrecognized)
#   npm=true|false       true when npm/ or packaging/ changed, or anything unrecognized
#   rust=true|false      true when the Rust workspace, its config or its scripts changed, or anything unrecognized. Read by
#                        scripts/check.sh --changed; in CI, .github/workflows/rust.yml has its own path filter
#   flutter=true|false   the same for the Flutter app: app/, its schema package or its scripts changed. In CI,
#                        .github/workflows/app.yml has its own path filter
#   scripts=true|false   true when scripts/ci-changes*.sh or a workflow may have changed (anything unrecognized), which
#                        drives the script tests
#
# The test targets are independent (Package.swift): KinhinCLITests depends on `kinhin`, KinhinAppTests on `kinhin-app`,\n# KinhinKitTests on KinhinKit, and all three on KinhinTestSupport. So the suite narrows only when every Swift change is\n# confined to the CLI or the app. Anything shared, unrecognized or build-affecting (Package.swift, scripts, workflows,\n# KinhinKit, KinhinTestSupport, templates, fixtures) runs everything: an unknown path must never skip tests.
#
# Some tests read files outside Sources/ and Tests/ through #filePath (video/themes, video/music, the demo example,\n# docs/telemetry, docs/schema; scripts/ and templates/ already run everything). Those paths are listed explicitly below and run the\n# whole suite. When a test starts reading another directory, add it here and to scripts/ci-changes-test.sh.
#
# This is the PR-only fast path. Pushes to main/develop, the nightly run and manual dispatches always run everything\n# (see ci.yml). Bash 3.2 compatible.
set -euo pipefail

cd "$(dirname "$0")/.."

case "${1:-}" in
    --stdin) files=$(cat) ;;
    "")
        echo "usage: $0 <base-ref> | --stdin" >&2
        exit 2
        ;;
    *) files=$(git diff --name-only --no-renames "$1"...HEAD) ;;
esac

swift=false
cli=false
app=false
full=false
website=false
video=false
npm=false
rust=false
flutter=false
scripts=false

while IFS= read -r path; do
    [[ -z $path ]] && continue
    # Markdown at the repository root (README, CHANGELOG, ...) is docs; Markdown deeper down (a bundled resource
    # under Sources/, a fixture under Tests/) is not.
    if [[ $path != */* && $path == *.md ]]; then
        continue
    fi
    case "$path" in
        # Files tests read straight from the repository (see the header): the whole suite.
        video/themes/* | video/music/* | video/adapters/kinhin/demos/*)
            swift=true
            full=true
            video=true
            ;;
        docs/telemetry/* | docs/schema/*)
            swift=true
            full=true
            website=true
            video=true
            # The Rust types are generated from docs/schema.
            if [[ $path == docs/schema/* ]]; then rust=true; fi
            ;;
        # Docs content: outside Swift's reach, but drives website-check.sh, and the video suite reads some of it.
        docs/*)
            website=true
            video=true
            ;;
        # Website content: only website-check.sh (and the docs lint job's own scripts) need to run.
        website/*)
            website=true
            ;;
        video/*)
            video=true
            ;;
        # The packages of the Flutter app. .github/workflows/app-packages.yml builds and tests them.
        packaging/app/* | scripts/app-package*) ;;
        npm/* | packaging/*)
            npm=true
            ;;
        # npm/build.sh copies LICENSE into every package, so a change to it needs the npm job.
        LICENSE*)
            npm=true
            ;;
        # The Rust workspace, which no Swift target reads. .github/workflows/rust.yml tests it; keep its paths in step.
        crates/* | Cargo.toml | Cargo.lock | rust-toolchain.toml | rustfmt.toml | clippy.toml | deny.toml | \
            scripts/rust-check.sh | scripts/rust/* | .github/workflows/rust.yml)
            rust=true
            # The app is built on the Dart package that is generated here.
            if [[ $path == crates/kinhin-schema/dart/* ]]; then flutter=true; fi
            ;;
        # The Flutter app, which no Swift target reads. .github/workflows/app.yml tests it; keep its paths in step.
        app/* | scripts/app-check.sh | .github/workflows/app.yml)
            flutter=true
            ;;
        # Outside Swift's reach. Tests/E2E is a separate package that only the e2e workflow builds.
        # npm/ and packaging/ have their own tests, which CI's npm job runs on every pull request.
        skills/* | design/* | Tests/E2E/* | .github/CODEOWNERS | .github/ISSUE_TEMPLATE/* | .github/PULL_REQUEST_TEMPLATE*) ;;
        # ci.yml defines these very jobs, so a change to it runs everything. Every other workflow (codeql, docs, video,
        # e2e, release, ...) runs from its own triggers and is invisible to the Swift suite.
        .github/workflows/ci.yml)
            swift=true
            full=true
            video=true
            npm=true
            scripts=true
            ;;
        .github/workflows/*) ;;
        # The website-check script itself.
        scripts/website-check.sh)
            website=true
            ;;
        Sources/kinhin/* | Tests/KinhinCLITests/*)
            swift=true
            cli=true
            ;;
        Sources/kinhin-app/* | Tests/KinhinAppTests/*)
            swift=true
            app=true
            ;;
        # The rest of the Swift sources: everything but the Rust workspace, which reads none of them.
        Sources/* | Package.swift | Package.resolved)
            swift=true
            full=true
            video=true
            npm=true
            scripts=true
            ;;
        *)
            swift=true
            full=true
            video=true
            npm=true
            rust=true
            flutter=true
            scripts=true
            ;;
    esac
done <<<"$files"

filter=""
if [[ $swift == true && $full == false ]]; then
    if [[ $cli == true && $app == true ]]; then
        filter="KinhinCLITests|KinhinAppTests"
    elif [[ $cli == true ]]; then
        filter="KinhinCLITests"
    else
        filter="KinhinAppTests"
    fi
fi

linux=false
if [[ $full == true || $cli == true ]]; then
    linux=true
fi

echo "swift=$swift"
echo "filter=$filter"
echo "linux=$linux"
echo "website=$website"
echo "video=$video"
echo "npm=$npm"
echo "rust=$rust"
echo "flutter=$flutter"
echo "scripts=$scripts"
