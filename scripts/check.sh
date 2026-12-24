#!/bin/bash
# One-shot verification gate: everything CI runs, in one command.
#
# Keep this step list in sync with .github/workflows/ci.yml:
#   test job     : swift format lint --strict -r Sources Tests
#                  scripts/warnings-check.sh
#                  swift build -c release --product kinhin-app --product kinhin
#                  swift test --build-system swiftbuild --parallel
#                  node --test Tests/Contract/*.test.mjs
#                  node --test scripts/golden/*.test.mjs
#                  bash scripts/install-test.sh               (also in the linux job)
#   npm job      : node --test npm/test/*.test.js             (Blacksmith Ubuntu runner)
#   docs job     : bash scripts/changelog.sh check    (Blacksmith Ubuntu runner)
#                  bash scripts/docs-lint.sh
#                  bash scripts/docs-sync.sh --check
#                  bash scripts/skills-lint.sh
#                  bash scripts/rules-lint.sh
#                  bash scripts/video-check.sh
#                  bash scripts/ci-changes-test.sh
#                  bash scripts/e2e-select-test.sh
#                  bash scripts/ci-delete-artifacts-test.sh
# and with .github/workflows/rust.yml: scripts/rust-check.sh, the Rust workspace,
# and with .github/workflows/app.yml: scripts/app-check.sh, the Flutter app.
# and of .github/workflows/app-packages.yml: scripts/app-package-test.sh.
# The String Catalog checks (scripts/l10n-lint.sh) are L10nCatalogTests, so CI's `swift test` already runs
# them; here they get their own stage so a --fast run covers them too.
# The release-only build (KinhinTestSupport is testable-only) stays CI-only:
# it is a compile check CI can afford that a local iteration loop cannot.
#
#   scripts/check.sh            run every gate below, failing fast; tests run with --parallel
#   scripts/check.sh --fast     skip the test run and reuse the warnings scratch build (iterate; finish with a full run)
#   scripts/check.sh --serial   run the tests serially (to rule out a parallel-only failure)
#   scripts/check.sh --changed  path-aware: use scripts/ci-changes.sh against the merge-base with origin/develop
#                               (plus uncommitted changes) so doc/website/skills/video/design-only changes skip the
#                               Swift gates and CLI/app-only changes narrow the test filter. Combine with --fast/--serial.
#   scripts/check.sh --rust     run scripts/rust-check.sh and nothing else (needs no Swift). Combine with --fast.
#   scripts/check.sh --flutter  run scripts/app-check.sh and nothing else (needs no Swift). Combine with --fast.
#   scripts/check.sh --stdin    read changed paths (one per line) from stdin and gate on those (for testing/CI).
#   scripts/check.sh --base R   base ref for --changed (default: merge-base with origin/develop, then origin/main).
#
# The Rust gate also runs at the end of a default run when cargo is installed, with the same --fast. A machine without
# cargo skips it with a note, so Swift work needs no Rust. With cargo but without the tools the gate uses, it fails and
# names the command that installs them, because a silent skip would look like a pass. --changed and --stdin run it only when
# scripts/ci-changes.sh says Rust changed.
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
#   scripts/tsan.sh                        shared state / actors / locks / nonisolated(unsafe)
#   scripts/website-check.sh --opennext    also build the Cloudflare Worker (slower; CI does it on every docs/website PR)
#   scripts/website-check.sh --e2e         build the Worker and run the Playwright suite (website/e2e; CI runs it on every docs/website PR)
set -euo pipefail

cd "$(dirname "$0")/.."

build_log="$(mktemp)"
test_log="$(mktemp)"
combined_log="$(mktemp)"
files_tmp=""
cleanup() { rm -f "$build_log" "$test_log" "$combined_log" "${files_tmp:-}"; }
trap cleanup EXIT

run_test=1
parallel=1
rust_only=0
flutter_only=0
changed=0
use_stdin=0
base_ref=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --fast) run_test=0; shift ;;
        --serial) parallel=0; shift ;;
        --rust) rust_only=1; shift ;;
        --flutter) flutter_only=1; shift ;;
        --changed) changed=1; shift ;;
        --stdin) use_stdin=1; shift ;;
        --base)
            [[ $# -ge 2 ]] || { echo "usage: $0 [--rust] [--flutter] [--fast] [--serial] [--changed] [--stdin] [--base REF]" >&2; exit 2; }
            base_ref="$2"; shift 2 ;;
        *)
            echo "usage: $0 [--rust] [--flutter] [--fast] [--serial] [--changed] [--stdin] [--base REF]" >&2
            exit 2
            ;;
    esac
done

stage() {
    echo ""
    echo "==> $1"
}

run_rust_gate() {
    if [[ $run_test -eq 1 ]]; then bash scripts/rust-check.sh; else bash scripts/rust-check.sh --fast; fi
}

run_flutter_gate() {
    if [[ $run_test -eq 1 ]]; then bash scripts/app-check.sh; else bash scripts/app-check.sh --fast; fi
}

if [[ $rust_only -eq 1 || $flutter_only -eq 1 ]]; then
    if [[ $rust_only -eq 1 ]]; then run_rust_gate; fi
    if [[ $flutter_only -eq 1 ]]; then run_flutter_gate; fi
    exit 0
fi

# The same places scripts/install-test.sh looks.
has_openssl3() {
    local candidate
    for candidate in openssl /opt/homebrew/opt/openssl@{3,4}/bin/openssl /usr/local/opt/openssl@{3,4}/bin/openssl; do
        [[ "$("$candidate" version 2>/dev/null || true)" =~ ^OpenSSL\ [3-9]\. ]] && return 0
    done
    return 1
}

# Path-aware gating: ask ci-changes.sh which Swift work this change needs.
swift=1
filter=""
website=1
rust=1
flutter=1
if [[ $changed -eq 1 || $use_stdin -eq 1 ]]; then
    files_tmp="$(mktemp)"
    run_all=0
    if [[ $use_stdin -eq 1 ]]; then
        cat > "$files_tmp"
    else
        if [[ -z $base_ref ]]; then
            if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
                base_ref="$(git merge-base HEAD origin/develop 2>/dev/null || git merge-base HEAD origin/main 2>/dev/null || true)"
            fi
        fi
        # No supported merge-base: run every gate (do not substitute HEAD~1).
        run_all=0
        if [[ -z $base_ref ]]; then
            run_all=1
        fi
        committed_tmp="$(mktemp)"
        if [[ $run_all -eq 0 ]]; then
            if ! git diff --name-only --no-renames "$base_ref"...HEAD >"$committed_tmp" 2>/dev/null; then
                run_all=1
            fi
        fi
        if [[ $run_all -eq 1 ]]; then
            # Failed or unavailable committed diff: run everything, ignore partial output.
            : > "$files_tmp"
        else
            {
                cat "$committed_tmp"
                git diff --name-only --no-renames 2>/dev/null || true
                git diff --cached --name-only --no-renames 2>/dev/null || true
                git ls-files --others --exclude-standard 2>/dev/null || true
            } | sort -u > "$files_tmp"
        fi
        rm -f "$committed_tmp"
    fi
    # Empty change set (clean tree, no input): run everything instead of skipping.
    if [[ $run_all -eq 1 ]] || ! grep -q '[^[:space:]]' "$files_tmp" 2>/dev/null; then
        swift=1
        filter=""
        website=1
        rust=1
        flutter=1
    else
        ci_out="$(bash scripts/ci-changes.sh --stdin < "$files_tmp")"
        swift="$(printf '%s\n' "$ci_out" | sed -n 's/^swift=//p')"
        filter="$(printf '%s\n' "$ci_out" | sed -n 's/^filter=//p')"
        website="$(printf '%s\n' "$ci_out" | sed -n 's/^website=//p')"
        rust="$(printf '%s\n' "$ci_out" | sed -n 's/^rust=//p')"
        flutter="$(printf '%s\n' "$ci_out" | sed -n 's/^flutter=//p')"
        if [[ $swift == "true" ]]; then swift=1; else swift=0; fi
        if [[ $website == "true" ]]; then website=1; else website=0; fi
        if [[ $rust == "true" ]]; then rust=1; else rust=0; fi
        if [[ $flutter == "true" ]]; then flutter=1; else flutter=0; fi
    fi
    echo "path-aware: swift=$swift filter=${filter:-<all>}"
fi

if [[ $swift == 1 ]]; then
    if [[ $run_test -eq 1 ]]; then
        # A clean build is what makes the warnings scan complete; keep the warm
        # scratch (.build/warnings) so --fast keeps working afterwards. Only our
        # build products go; dependency checkouts/repositories stay.
        rm -rf .build/out .build/debug .build/.buildSystem_debug .build/*-apple-*
    fi

    stage "swift build"
    swift build --build-system swiftbuild 2>&1 | tee "$build_log"

    if [[ $run_test -eq 1 ]]; then
        test_args=(--build-system swiftbuild)
        if [[ $parallel -eq 1 ]]; then test_args+=(--parallel); fi
        if [[ -n $filter ]]; then test_args+=(--filter "$filter"); fi
        if [[ $parallel -eq 1 ]]; then
            stage "swift test --parallel"
        else
            stage "swift test (serial)"
        fi
        swift test "${test_args[@]}" 2>&1 | tee "$test_log"

        stage "daemon contract suite (Tests/Contract)"
        node --test --test-timeout=240000 Tests/Contract/*.test.mjs

        stage "CLI goldens (scripts/golden)"
        node --test --test-timeout=240000 scripts/golden/*.test.mjs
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

    stage "rules lint (try!, as!, force unwraps, locks, try?, file length)"
    bash scripts/rules-lint.sh

    # The signature cases need OpenSSL 3 or newer, which macOS does not ship.
    if has_openssl3; then
        stage "installer tests (fake signed release)"
        bash scripts/install-test.sh
    else
        stage "installer tests (SKIPPED: no OpenSSL 3 or newer; brew install openssl. CI runs them)"
    fi
else
    stage "Swift gates (skipped: no Swift changes per ci-changes.sh)"
fi

stage "changelog structure"
bash scripts/changelog.sh check

stage "docs lint (stale strings)"
bash scripts/docs-lint.sh

stage "docs sync (code-derived blocks)"
bash scripts/docs-sync.sh --check

if [[ $website -eq 1 ]]; then
    stage "website (content pipeline + dead links, typecheck, tests, next build)"
    bash scripts/website-check.sh
else
    stage "website (skipped: no docs/website changes)"
fi

stage "skills lint"
bash scripts/skills-lint.sh

stage "npm package tests"
node --test npm/test/*.test.js

stage "video suite (claims, ci.json, unit tests)"
bash scripts/video-check.sh

stage "CI change selection (scripts/ci-changes.sh table test)"
bash scripts/ci-changes-test.sh

stage "release notes and SupDesk changelog (scripts/release-notes-test.sh)"
bash scripts/release-notes-test.sh

stage "e2e spec selection (scripts/e2e-select.sh table test)"
bash scripts/e2e-select-test.sh

stage "CI artifact clean-up (scripts/ci-delete-artifacts.sh test)"
bash scripts/ci-delete-artifacts-test.sh

stage "packages of the Flutter app (scripts/app-package-test.sh)"
bash scripts/app-package-test.sh

if [[ $rust -eq 0 ]]; then
    stage "Rust gate (skipped: no Rust changes per ci-changes.sh)"
elif command -v cargo >/dev/null 2>&1; then
    stage "Rust gate (scripts/rust-check.sh)"
    run_rust_gate
else
    stage "Rust gate (SKIPPED: cargo is not installed. CI runs it)"
fi

if [[ $flutter -eq 0 ]]; then
    stage "Flutter gate (skipped: no app changes per ci-changes.sh)"
elif command -v flutter >/dev/null 2>&1; then
    stage "Flutter gate (scripts/app-check.sh)"
    run_flutter_gate
else
    stage "Flutter gate (SKIPPED: flutter is not installed. CI runs it)"
fi

echo ""
echo "check: all gates passed"
