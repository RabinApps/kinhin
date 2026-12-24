#!/bin/bash
# Attacks the real sandbox for tasks on a Mac (crates/kinhin-features/tests/sandbox_live/mac.rs), with decoys that it makes
# itself. It removes them again. Nobody has run it yet: see "The sandbox tests on a Mac" in docs/plans/rust-flutter/
# 09-macos-helper.md.
#
#   scripts/rust/sandbox-mac-test.sh [test options]    such as `keychain` (only tests with that in their name)
#
#   KINHIN_SANDBOX_PROGRAM   the kinhin to test, with kinhin-macos-helper beside it; default the debug build
#   KINHIN_SANDBOX_TOOLS     a folder with rg, node or srt, for those that are not installed
#
# An administrator has to allow both kinds of runs first: `sudo KINHIN sandbox allow-own-user` and `sudo KINHIN sandbox
# install`. Take a Mac for tests, and undo both afterwards with `refuse-own-user` and `uninstall`.
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(uname -s)" != Darwin ]]; then
    echo "sandbox test: needs a Mac" >&2
    exit 1
fi
if [[ "$(id -u)" -eq 0 ]]; then
    echo "sandbox test: run it as an ordinary user; the sandbox refuses root" >&2
    exit 1
fi
if [[ -z "${KINHIN_SANDBOX_PROGRAM:-}" ]]; then
    cargo build --locked --package kinhin-cli
    KINHIN_SANDBOX_PROGRAM="$PWD/target/debug/kinhin-rs"
fi
helper="$(dirname "$KINHIN_SANDBOX_PROGRAM")/kinhin-macos-helper"
if [[ ! -x "$helper" ]]; then
    echo "sandbox test: $helper is missing, and without it kinhin refuses every run" >&2
    exit 1
fi
export KINHIN_SANDBOX_PROGRAM
exec cargo test --locked --package kinhin-features --test sandbox_live -- --ignored --nocapture "$@"
