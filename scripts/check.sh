#!/bin/bash
# One-shot verification gate: everything CI runs, in one command.
#
# Keep this step list in sync with .github/workflows/ci.yml:
#   test job     : swift format lint --strict -r Sources Tests
#                  scripts/warnings-check.sh
#                  swift build -c release --product kinhin-app --product kinhin
#                  swift test --build-system swiftbuild --parallel
#   docs job     : bash scripts/changelog.sh check    (Blacksmith Ubuntu runner)
#                  bash scripts/docs-lint.sh
#                  bash scripts/docs-sync.sh --check
#                  bash scripts/skills-lint.sh
#                  bash scripts/rules-lint.sh
#                  bash scripts/video-check.sh
#                  bash scripts/ci-changes-test.sh
#                  bash scripts/e2e-select-test.sh
# The String Catalog checks (scripts/l10n-lint.sh) are L10nCatalogTests, so CI's `swift test` already runs
# them; here they get their own stage so a --fast run covers them too.
# The release-only build (KinhinTestSupport is testable-only) stays CI-only:
# it is a compile check CI can afford that a local iteration loop cannot.
#
#   scripts/check.sh            run every gate below, failing fast; tests run with --parallel
#   scripts/check.sh --fast     skip the test run and reuse the warnings scratch build (iterate; finish with a full run)
#   scripts/check.sh --serial   run the tests serially (to rule out a parallel-only failure)
#
# --parallel runs each test in its own worker process: about 5.5 minutes instead of 8.5 here. Never combine it
# with ThreadSanitizer; scripts/tsan.sh stays serial on purpose.
#
# The full run does a clean build of the package and its tests, scans that build's log for warnings, and keeps the warm
# scratch (.build/warnings) intact for --fast. --fast keeps that scratch build (`warnings-check.sh --warm`, about 8 s
# instead of 137 s here), so it only re-reports warnings for the files it recompiles. That is the point of --fast;
# finish with a full run before pushing. A scratch build left by another branch can fail (it still holds objects or a
# file list from the old sources); --warm rebuilds it once from scratch instead of failing the run.
#
# Not included, because they only apply to some changes:
#   scripts/tsan.sh                        shared state / actors / nonisolated(unsafe)
#   scripts/website-check.sh --opennext    also build the Cloudflare Worker (slower; CI does it on every docs/website PR)
#   scripts/website-check.sh --e2e         build the Worker and run the Playwright suite (website/e2e; CI runs it on every docs/website PR)
set -euo pipefail

cd "$(dirname "$0")/.."

build_log="$(mktemp)"
test_log="$(mktemp)"
combined_log="$(mktemp)"
trap 'rm -f "$build_log" "$test_log" "$combined_log"' EXIT

run_test=1
parallel=1
for arg in "$@"; do
    case "$arg" in
        --fast) run_test=0 ;;
        --serial) parallel=0 ;;
        *)
            echo "usage: $0 [--fast] [--serial]" >&2
            exit 2
            ;;
    esac
done

stage() {
    echo ""
    echo "==> $1"
}

if [[ $run_test -eq 1 ]]; then
    # A clean build is what makes the warnings scan complete; keep the warm
    # scratch (.build/warnings) so --fast keeps working afterwards.
    if [[ -d .build ]]; then
        # Clean only our build products, keeping dependency checkouts/repositories
        # and the warm warnings scratch (.build/warnings) for --fast.
        rm -rf .build/out .build/debug .build/.buildSystem_debug
    fi
fi

stage "swift build"
swift build --build-system swiftbuild 2>&1 | tee "$build_log"

if [[ $run_test -eq 1 ]]; then
    if [[ $parallel -eq 1 ]]; then
        stage "swift test --parallel"
        swift test --build-system swiftbuild --parallel 2>&1 | tee "$test_log"
    else
        stage "swift test (serial)"
        swift test --build-system swiftbuild 2>&1 | tee "$test_log"
    fi
else
    stage "swift test (skipped: --fast)"
fi

if [[ $run_test -eq 1 ]]; then
    stage "compiler warnings (clean build of Sources and Tests)"
    cat "$build_log" "$test_log" > "$combined_log"
    bash scripts/warnings-check.sh --scan "$combined_log"
else
    stage "compiler warnings (incremental; only recompiled files re-report)"
    bash scripts/warnings-check.sh --warm
fi

stage "swift format lint --strict"
swift format lint --strict -r Sources Tests

stage "l10n lint (String Catalog)"
bash scripts/l10n-lint.sh

stage "changelog structure"
bash scripts/changelog.sh check

stage "docs lint (stale strings)"
bash scripts/docs-lint.sh

stage "docs sync (code-derived blocks)"
bash scripts/docs-sync.sh --check

stage "website (content pipeline + dead links, typecheck, tests, next build)"
bash scripts/website-check.sh

stage "skills lint"
bash scripts/skills-lint.sh

stage "rules lint (try!, as!, force unwraps, locks, try?, file length)"
bash scripts/rules-lint.sh

stage "video suite (claims, ci.json, unit tests)"
bash scripts/video-check.sh

stage "CI change selection (scripts/ci-changes.sh table test)"
bash scripts/ci-changes-test.sh

stage "e2e spec selection (scripts/e2e-select.sh table test)"
bash scripts/e2e-select-test.sh

echo ""
echo "check: all gates passed"
