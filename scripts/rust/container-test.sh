#!/bin/bash
# Runs the Apple container runtime over the real `container` of this Mac (crates/kinhin-runtimes/tests/docker/apple/live.rs):
# its life cycle, a strict container with its firewall and its own network, and what strict refuses.
#
#   scripts/rust/container-test.sh [test]    the start of a test's name, such as `a_strict`; default all
#
#   KINHIN_CONTAINER_IMAGE   the image of the containers, default debian:stable-slim. It needs /bin/bash
#   KINHIN_CONTAINER_BAKE=1  first makes an image from that one with `kinhin image prepare --container`, twice, and runs
#                            the tests with it. This downloads packages and the agent of Gitea, and takes some minutes
#
# It needs a Mac with Apple silicon, macOS 26 or later, and a `container system start` that was done with a kernel. It does
# not start or stop that system: other containers may run in it. It removes the containers and networks that it made, and
# the images if they were not there. The init image with the firewall stays, and the builder of `container`, which has the
# layers of a bake: kinhin uses the same ones.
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
baked="${prefix}image"
bake_folder=""

containers() { container list --all --quiet | grep "^$prefix" || true; }
images() { container image list --quiet | grep -E "^$baked(:|\$)" || true; }
networks() { container network list --quiet | grep "^kinhin-net-$prefix" || true; }

if [[ -n "$(containers)$(networks)$(images)" ]]; then
    echo "container test: there are containers, networks or images of another run. Is one going on? If not, remove them:" >&2
    { containers; networks; images; } >&2
    exit 1
fi

base="$KINHIN_CONTAINER_IMAGE"
had_image=1
container image inspect "$KINHIN_CONTAINER_IMAGE" >/dev/null 2>&1 || had_image=0

cleanup() {
    local status=$? name
    trap - EXIT
    set +e
    containers | while read -r name; do container delete --force "$name" >/dev/null; done
    networks | while read -r name; do container network delete "$name" >/dev/null; done
    images | while read -r name; do container image delete "$name" >/dev/null; done
    if [[ $had_image -eq 0 ]]; then container image delete "$base" >/dev/null 2>&1; fi
    if [[ -n "$bake_folder" ]]; then rm -rf "$bake_folder"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ $had_image -eq 0 ]]; then container image pull --platform linux/arm64 "$KINHIN_CONTAINER_IMAGE"; fi
# THE BAKE STEP: `kinhin image prepare --container`, as a user runs it.
bake() {
    local turn
    bake_folder="$(mktemp -d)"
    cat >"$bake_folder/setup.sh" <<'SCRIPT'
echo "kinhin was here" > /kinhin-bake-test
SCRIPT
    cat >"$bake_folder/config.yaml" <<YAML
accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]
runtimes: {default: appleContainer, tart: {enabled: false}}
container: {image: $baked, base_image: '$base', provision_script: '$bake_folder/setup.sh'}
YAML
    for turn in first second; do
        echo "container test: BAKE, $turn time"
        # The token only says which agent goes into the image. Nobody is asked about it.
        KINHIN_SUPPORT_DIR="$bake_folder" KINHIN_TOKEN_STORE=env KINHIN_TOKEN_GITEA=unused \
            cargo run --locked --quiet --package kinhin-cli --bin kinhin -- image prepare --container --all
    done
    if [[ -z "$(images)" ]]; then
        echo "container test: BAKE FAILED: there is no image $baked" >&2
        exit 1
    fi
    if [[ -n "$(find "$bake_folder/state" -name 'container-bake-*')" ]]; then
        echo "container test: BAKE FAILED: it left its scripts in the state folder" >&2
        exit 1
    fi
    if [[ "$(container run --rm --name "${prefix}bake" "$baked" cat /kinhin-bake-test)" != "kinhin was here" ]]; then
        echo "container test: BAKE FAILED: the provision script did not run in the image" >&2
        exit 1
    fi
    echo "container test: BAKE PASSED"
    KINHIN_CONTAINER_IMAGE="$baked"
}
if [[ "${KINHIN_CONTAINER_BAKE:-}" == 1 ]]; then bake; fi

# One after the other: they share the init image, and each container is a VM.
cargo test --locked --package kinhin-runtimes --test docker -- --ignored --nocapture --test-threads=1 "apple::live::${1:-}"
