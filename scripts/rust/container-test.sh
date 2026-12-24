#!/bin/bash
# Runs the Apple container runtime over the real `container` of this Mac (crates/kinhin-runtimes/tests/docker/apple/live.rs):
# its life cycle, a strict container with its firewall and its own network, and what strict refuses.
#
#   scripts/rust/container-test.sh [test]    the start of a test's name, such as `a_strict`; default all
#
#   KINHIN_CONTAINER_IMAGE   the image of the containers, default debian:stable-slim. It needs /bin/bash
#
# It needs a Mac with Apple silicon, macOS 26 or later, and a `container system start` that was done with a kernel. It does
# not start or stop that system: other containers may run in it. It removes the containers and networks that it made, and
# the image if it was not there. The init image with the firewall stays: kinhin uses the same one.
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
    echo "container test: needs a Mac with Apple silicon" >&2
    exit 1
fi
if ! command -v container >/dev/null 2>&1; then
    echo "container test: container is not installed: brew install container" >&2
    exit 1
fi
if ! container system status >/dev/null 2>&1; then
    echo "container test: start it first: container system start --enable-kernel-install" >&2
    exit 1
fi

export KINHIN_CONTAINER_IMAGE="${KINHIN_CONTAINER_IMAGE:-debian:stable-slim}"
# The prefix in tests/docker/live.rs. Never kinhin-*: a kinhin that runs on this Mac takes such a container for its own.
prefix=krtlive-

containers() { container list --all --quiet | grep "^$prefix" || true; }
networks() { container network list --quiet | grep "^kinhin-net-$prefix" || true; }

if [[ -n "$(containers)$(networks)" ]]; then
    echo "container test: there are containers or networks of another run. Is one going on? If not, remove them:" >&2
    { containers; networks; } >&2
    exit 1
fi

had_image=1
container image inspect "$KINHIN_CONTAINER_IMAGE" >/dev/null 2>&1 || had_image=0

cleanup() {
    local status=$? name
    trap - EXIT
    set +e
    containers | while read -r name; do container delete --force "$name" >/dev/null; done
    networks | while read -r name; do container network delete "$name" >/dev/null; done
    if [[ $had_image -eq 0 ]]; then container image delete "$KINHIN_CONTAINER_IMAGE" >/dev/null 2>&1; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ $had_image -eq 0 ]]; then container image pull --platform linux/arm64 "$KINHIN_CONTAINER_IMAGE"; fi
# One after the other: they share the init image, and each container is a VM.
cargo test --locked --package kinhin-runtimes --test docker -- --ignored --nocapture --test-threads=1 "apple::live::${1:-}"
