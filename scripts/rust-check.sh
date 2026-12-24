#!/bin/bash
# The gate for the Rust workspace: everything .github/workflows/rust.yml runs, failing fast.
#
#   scripts/rust-check.sh                  every check below, on the whole workspace
#   scripts/rust-check.sh --fast           skip the tests and the coverage gate (iterate; finish with a full run)
#   scripts/rust-check.sh --package NAME   lint and test only this crate (repeatable; finish with a full run)
#   scripts/rust-check.sh --install-tools  install the cargo tools it needs, at the versions CI uses, and stop
#
# Checks: rustfmt, the tests of the scripts in scripts/rust/, crate dependencies (crates/allowed-dependencies.json), no
# unsafe code, clippy with warnings as errors, cargo deny (deny.toml), the tests, and 100% coverage of lines, functions
# and regions (scripts/rust/coverage.mjs; exclusions in crates/coverage-exclusions.json). The tests run once, under the
# coverage tool. Doc tests do not count towards coverage and run by themselves; --package skips them.
#
# scripts/check.sh runs this when cargo is installed, and `scripts/check.sh --rust` runs nothing else.
# Runs under bash 3.2 (macOS) and Git Bash (Windows). Needs Node 22 or newer, like the repo's other checks.
set -euo pipefail

cd "$(dirname "$0")/.."

tools="cargo-llvm-cov@0.9.4 cargo-nextest@0.9.154 cargo-deny@0.22.3"

usage() {
    echo "usage: $0 [--fast] [--package NAME]... | --install-tools" >&2
    exit 2
}

fast=0
install=0
packages=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --fast) fast=1; shift ;;
        --install-tools) install=1; shift ;;
        --package | -p)
            [[ $# -ge 2 ]] || usage
            packages+=("$2"); shift 2 ;;
        *) usage ;;
    esac
done

stage() {
    echo ""
    echo "==> rust: $1"
}

if ! command -v cargo >/dev/null 2>&1; then
    echo "rust check: cargo is not installed. Install rustup from https://rustup.rs" >&2
    exit 1
fi

if [[ $install -eq 1 ]]; then
    for tool in $tools; do
        name="${tool%@*}"
        # nextest prints "cargo-nextest 0.9.154 (...)", the others "<name> <version>".
        installed="$(cargo "${name#cargo-}" --version 2>/dev/null | head -n 1 || true)"
        if [[ " $installed " == *" ${tool#*@} "* ]]; then
            echo "$name ${tool#*@} is already installed"
        else
            # --force: also replace a copy that cargo did not install itself, such as one from CI's cache.
            cargo install --locked --force "$tool"
        fi
    done
    exit 0
fi

# Say what is missing before the slow stages, not after them.
needed="cargo-deny"
if [[ $fast -eq 0 ]]; then needed="cargo-deny cargo-llvm-cov cargo-nextest"; fi
for name in $needed; do
    if ! command -v "$name" >/dev/null 2>&1; then
        echo "rust check: $name is not installed. Run scripts/rust-check.sh --install-tools" >&2
        exit 1
    fi
done
if ! command -v node >/dev/null 2>&1; then
    echo "rust check: node is not installed. Install Node 22 or newer" >&2
    exit 1
fi

scope=(--workspace)
if [[ ${#packages[@]} -gt 0 ]]; then
    scope=()
    for name in "${packages[@]}"; do scope+=(--package "$name"); done
fi

stage "rustfmt"
cargo fmt --all --check

stage "script tests (scripts/rust)"
script_tests=(scripts/rust/dependencies.test.mjs scripts/rust/unsafe.test.mjs scripts/rust/coverage.test.mjs)
if [[ $fast -eq 0 ]]; then script_tests+=(scripts/rust/coverage-fixtures.test.mjs); fi
node --test "${script_tests[@]}"

stage "crate dependencies"
node scripts/rust/check.mjs dependencies

stage "no unsafe code"
node scripts/rust/check.mjs unsafe

stage "clippy"
cargo clippy "${scope[@]}" --all-targets --all-features --locked -- -D warnings

stage "cargo deny (licenses, advisories, duplicate versions, sources)"
cargo deny --all-features --locked check

if [[ $fast -eq 1 ]]; then
    stage "tests and coverage (skipped: --fast)"
else
    stage "tests and coverage"
    node scripts/rust/check.mjs coverage ${packages[@]+"${packages[@]}"}

    if [[ ${#packages[@]} -eq 0 ]]; then
        stage "doc tests"
        cargo test --workspace --doc --all-features --locked
    fi
fi

echo ""
echo "rust check: all gates passed"
