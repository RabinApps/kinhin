#!/bin/bash
# Runs the Tart runtime over the real `tart` of this Mac (crates/kinhin-runtimes/tests/docker/tart/live.rs): its life cycle,
# a strict VM that a second runtime takes over and that cannot reach the Mac, and `runners_that_share_a_strict_vm`, for which
# the image has to be one of macOS: its three runners are parted, and one of them is removed.
#
#   KINHIN_TART_IMAGE=NAME scripts/rust/tart-test.sh [test]    the start of a test's name, such as `a_strict`; default all
#
#   KINHIN_TART_IMAGE   a local VM or image that `kinhin image prepare` made: it needs Tart's guest agent, and has to let the
#                       user admin in with the key in ~/.tart/ssh. It is only cloned
#   KINHIN_TART_BAKE=1  first makes an image from KINHIN_TART_IMAGE with `kinhin image prepare`, twice, so that the second one
#                       replaces the first, and runs the tests with it. That downloads the runner agent of Gitea
#   TART_HOME           where Tart keeps its VMs, if not in ~/.tart
#
# It needs a Mac with Apple silicon, Tart, and Softnet that may run as root. macOS runs two macOS VMs at most, so stop
# others first. It removes the VMs that it made.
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

# Not through a pipe: grep stops at its match, and tart would then fail to write the rest.
if [[ -z "${KINHIN_TART_IMAGE:-}" ]] || ! grep -Fxq -- "$KINHIN_TART_IMAGE" <<<"$(tart list --quiet)"; then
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

# The image has the prefix, so it goes at the end like the VMs.
bake() {
    local image="${prefix}image" scratch=kinhin-prepare-tmp- folder="$KINHIN_TART_STATE/bake" turn
    # A bake removes the scratch VMs that a killed one left. It cannot know one that goes on with another support folder.
    if grep -q "^$scratch" <<<"$(vms)"; then
        echo "tart test: a kinhin makes an image now, or one was killed: see \`tart list\` for $scratch*" >&2
        exit 1
    fi
    mkdir -p "$folder"
    cat >"$folder/config.yaml" <<YAML
accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]
image: $image
base_image: '$KINHIN_TART_IMAGE'
YAML
    for turn in first second; do
        echo "tart test: making the image, $turn time"
        # The token only says which agent goes into the image. Nobody is asked about it.
        KINHIN_SUPPORT_DIR="$folder" KINHIN_TOKEN_STORE=env KINHIN_TOKEN_GITEA=unused \
            cargo run --locked --quiet --package kinhin-cli --bin kinhin -- image prepare
    done
    if ! grep -Fxq "$image" <<<"$(vms)" || grep -Eq "^$scratch|^$image-" <<<"$(vms)"; then
        echo "tart test: the bake left something else than its image:" >&2
        vms >&2
        exit 1
    fi
    KINHIN_TART_IMAGE="$image"
}
if [[ "${KINHIN_TART_BAKE:-}" == 1 ]]; then bake; fi

# One after the other: macOS runs two macOS VMs at most.
cargo test --locked --package kinhin-runtimes --test docker -- --ignored --nocapture --test-threads=1 "tart::live::${1:-}"
