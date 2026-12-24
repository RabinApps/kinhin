#!/bin/bash
# Runs the Tart runtime over the real `tart` of this Mac (crates/kinhin-runtimes/tests/docker/tart/live.rs): its life cycle,
# and a strict VM that a second runtime takes over and that cannot reach the Mac.
#
#   KINHIN_TART_IMAGE=NAME scripts/rust/tart-test.sh [test]    the start of a test's name, such as `a_strict`; default all
#
#   KINHIN_TART_IMAGE   a local VM or image that `kinhin image prepare` made: it needs Tart's guest agent, and has to let the
#                       user admin in with the key in ~/.tart/ssh. It is only cloned
#   TART_HOME           where Tart keeps its VMs, if not in ~/.tart
#
# It needs a Mac with Apple silicon, Tart, and Softnet that may run as root. macOS runs two macOS VMs at most, so stop
# others first. It removes the VMs that it made. Nobody has run it yet: it was written on Linux.
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
    echo "tart test: needs a Mac with Apple silicon" >&2
    exit 1
fi
for tool in tart softnet; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "tart test: $tool is not installed: brew install openai/tools/$tool" >&2
        exit 1
    fi
done

# The prefix in tests/docker/live.rs. Never kinhin-*: a kinhin that runs on this Mac takes such a VM for its own.
prefix=krtlive-

vms() { tart list --source local --quiet; }
ours() { vms | grep "^$prefix" || true; }

if [[ -z "${KINHIN_TART_IMAGE:-}" ]] || ! tart list --quiet | grep -Fxq -- "$KINHIN_TART_IMAGE"; then
    echo "tart test: set KINHIN_TART_IMAGE to one of these:" >&2
    tart list --quiet >&2
    exit 1
fi
export KINHIN_TART_IMAGE
if [[ -n "$(ours)" ]]; then
    echo "tart test: there are VMs of another run. Is one going on? If not, remove them:" >&2
    ours >&2
    exit 1
fi

KINHIN_TART_STATE="$(mktemp -d)"
export KINHIN_TART_STATE

cleanup() {
    local status=$? name
    trap - EXIT
    set +e
    ours | while read -r name; do
        tart stop "$name" </dev/null >/dev/null 2>&1
        tart delete "$name" </dev/null >/dev/null
    done
    rm -rf "$KINHIN_TART_STATE"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# One after the other: macOS runs two macOS VMs at most.
cargo test --locked --package kinhin-runtimes --test docker -- --ignored --nocapture --test-threads=1 "tart::live::${1:-}"
