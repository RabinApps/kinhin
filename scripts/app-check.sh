#!/bin/bash
# The gate for the Flutter app: everything .github/workflows/app.yml runs, failing fast.
#
#   scripts/app-check.sh            every check below
#   scripts/app-check.sh --fast     skip the tests and the coverage gate (iterate; finish with a full run)
#   scripts/app-check.sh --build    also build the app for this system, which compiles its native window code
#   scripts/app-check.sh --only P   one part: checks, tests or build. CI on Windows runs them as steps of their own
#
# Checks: the Flutter version (app/pubspec.yaml), the lock file, dart format, that the generated translations are up to
# date, dart analyze with every finding as an error, the tests of the generated schema package, the app's tests, and 100%
# coverage of the lines in app/lib (app/tool/coverage.dart; exclusions in app/coverage-exclusions.json).
#
# scripts/check.sh runs this when flutter is installed, and `scripts/check.sh --flutter` runs nothing else.
# Runs under bash 3.2 (macOS) and Git Bash (Windows).
set -euo pipefail

cd "$(dirname "$0")/../app"

checks=1
tests=1
build=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --fast) tests=0; shift ;;
        --build) build=1; shift ;;
        --only)
            checks=0; tests=0; build=0
            case "${2:-}" in
                checks) checks=1 ;;
                tests) tests=1 ;;
                build) build=1 ;;
                *) echo "usage: $0 --only checks|tests|build" >&2; exit 2 ;;
            esac
            shift 2 ;;
        *) echo "usage: $0 [--fast] [--build] | --only checks|tests|build" >&2; exit 2 ;;
    esac
done

stage() {
    echo ""
    echo "==> app: $1"
}

if ! command -v flutter >/dev/null 2>&1; then
    echo "app check: flutter is not installed. See https://docs.flutter.dev/install" >&2
    exit 1
fi

stage "packages (app/pubspec.lock)"
# Also fails when this is another Flutter than the one pubspec.yaml names.
flutter pub get --enforce-lockfile

if [[ $checks -eq 1 ]]; then
    stage "format"
    # In groups, because a command line on Windows ends at 8191 characters.
    find lib test tool -name '*.dart' ! -name '*.g.dart' -print0 | xargs -0 -n 50 dart format --output=none --set-exit-if-changed

    stage "translations (lib/i18n)"
    before="$(cat lib/i18n/*.g.dart | cksum)"
    dart run slang
    if [[ "$(cat lib/i18n/*.g.dart | cksum)" != "$before" ]]; then
        echo "app check: the generated translations were out of date. They are written now: commit them" >&2
        exit 1
    fi

    stage "analyze"
    # Written for the coverage gate below, so one from an earlier run may name files that are gone.
    rm -f test/every_file_test.dart
    dart analyze --fatal-infos
fi

if [[ $tests -eq 1 ]]; then
    stage "schema package (crates/kinhin-schema/dart)"
    (cd ../crates/kinhin-schema/dart && dart pub get && dart analyze --fatal-infos && dart test)

    stage "tests and coverage"
    dart run tool/coverage.dart prepare
    # Without a limit a widget test that hangs takes 10 minutes to fail.
    flutter test --coverage --timeout 60s
    dart run tool/coverage.dart check
elif [[ $checks -eq 1 ]]; then
    stage "tests and coverage (skipped)"
fi

if [[ $build -eq 1 ]]; then
    case "$(uname -s)" in
        Darwin) system=macos ;;
        Linux) system=linux ;;
        *) system=windows ;;
    esac
    stage "build ($system)"
    flutter build "$system" --debug
    if [[ $system == macos ]]; then
        stage "the actions for Shortcuts and Siri are in the app"
        # Without this metadata, which Xcode extracts from macos/Runner/Intents, the system does not know them.
        resources=build/macos/Build/Products/Debug/kinhin_app.app/Contents/Resources
        for name in $(sed -n 's/^struct \([A-Za-z]*\): AppIntent {$/\1/p' macos/Runner/Intents/*.swift); do
            grep -q "\"$name\"" "$resources/Metadata.appintents/extract.actionsdata" ||
                { echo "app check: $name is missing from Metadata.appintents" >&2; exit 1; }
        done
        for language in ar de es fr he it ja; do
            [[ -f "$resources/$language.lproj/Localizable.strings" ]] ||
                { echo "app check: the actions have no words in $language" >&2; exit 1; }
        done
    fi
fi

echo ""
echo "app check: every gate that was asked for passed"
