#!/bin/bash
# Runs steps with a runner that stays outside its containers, as `isolation: strict` has it for Bitbucket on a Linux host:
# the real `kinhin-rs`, bubblewrap, Landlock, fuse2fs and Docker, with stand-ins for Bitbucket's server and runner
# (crates/kinhin-cli/tests/outside).
#
#   scripts/rust/outside-test.sh [test options]    such as `crash` (only tests with that in their name)
#
#   KINHIN_OUTSIDE_TOOLS     folders, with `:` between them, where the packages were unpacked that this machine lacks, such as
#                            the `usr` of `dpkg-deb --extract`. They lie over /usr for this run only; nobody else sees them
#   KINHIN_OUTSIDE_PORT      a free port of this machine for the server, default 3002
#
# It needs Linux, root, Docker, iptables, bubblewrap, socat, e2fsprogs, fuse2fs and fuse3. The firewall image of kinhin is
# built when it is missing; scripts/rust/live-test.sh says what to do where a proxy opens TLS connections.
#
# This is a trial of normal operation: steps run, their output and exit codes arrive, the disk has its size, and a crash is
# cleaned up. It attacks nothing. It removes everything it made, also when it fails; only Docker's build cache and the
# firewall image stay.
set -euo pipefail

cd "$(dirname "$0")/../.."

if [[ "$(uname -s)" != Linux || "$(id -u)" -ne 0 ]]; then
    echo "outside test: needs Linux and root" >&2
    exit 1
fi

# Never kinhin-*: a kinhin that runs on this machine takes such a container for one of its own.
prefix=w1out
image="$prefix-image"
port="${KINHIN_OUTSIDE_PORT:-3002}"
# Looks public, which the way out of the runner's sandbox asks for. Only this machine sees it, on this port, during the run.
rule="OUTPUT --destination 9.9.9.9 --protocol tcp --dport 443 --jump REDIRECT --to-ports $port"

if [[ -n "$(docker ps --all --quiet --filter "name=^$prefix")" ]]; then
    echo "outside test: there are $prefix* containers already. Is another run going on? If not, remove them:" >&2
    docker ps --all --filter "name=^$prefix" >&2
    exit 1
fi

# Short, because the path of a socket has to be.
folder="$(mktemp -d /tmp/kh-out.XXXXXX)"
has_rule=0
tests=

cleanup() {
    local status=$? containers
    trap - EXIT
    set +e
    if [[ -n "$tests" ]]; then
        kill -KILL -- "-$tests" 2>/dev/null
        wait "$tests" 2>/dev/null
    fi
    # The helpers outlive a daemon, so also a test that failed.
    pkill -KILL -f "$folder/"
    containers="$(docker ps --all --quiet --filter "name=^$prefix")"
    # shellcheck disable=SC2086  # One word per container.
    [[ -z "$containers" ]] || docker rm --force --volumes $containers >/dev/null
    # The one of the folder itself comes first in the table, so last here.
    awk -v folder="$folder" 'index($5, folder) == 1 { print $5 }' /proc/self/mountinfo | tac | while read -r place; do
        umount -l "$place"
    done
    # shellcheck disable=SC2086  # The rule is words without spaces.
    [[ $has_rule -eq 0 ]] || iptables --wait --table nat -D $rule
    docker image rm --force "$image" >/dev/null 2>&1
    # The short links to the folders of the instances.
    find "${XDG_RUNTIME_DIR:-/run/user/0}" /run/user/0 /tmp/kinhin-0 -maxdepth 1 -lname "$folder/*" -delete 2>/dev/null
    rm -rf "$folder"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

docker build --quiet --tag "$image" scripts/rust/live-test >/dev/null
# shellcheck disable=SC2086
iptables --wait --table nat -A $rule
has_rule=1

# Docker's daemon has to see the disks that are mounted below the folder, also from a mount namespace of ours.
mount --bind "$folder" "$folder"
mount --make-shared "$folder"

export KINHIN_OUTSIDE_FOLDER="$folder" KINHIN_OUTSIDE_PREFIX="$prefix" KINHIN_OUTSIDE_IMAGE="$image" \
    KINHIN_OUTSIDE_PORT="$port"
# They share the port of the server.
export RUST_TEST_THREADS=1
command=(cargo test --locked --package kinhin-cli --test outside -- --ignored --nocapture "$@")
if [[ -n "${KINHIN_OUTSIDE_TOOLS:-}" ]]; then
    mkdir "$folder/etc"
    echo user_allow_other >"$folder/etc/fuse.conf"
    export KINHIN_OUTSIDE_TOOLS
    # shellcheck disable=SC2016  # The inner shell expands it.
    command=(unshare --mount --propagation unchanged bash -c '
        set -e
        mount --make-private /
        mount -t overlay overlay -o "lowerdir=$KINHIN_OUTSIDE_TOOLS:/usr" /usr
        mount -t overlay overlay -o "lowerdir=$KINHIN_OUTSIDE_FOLDER/etc:/etc" /etc
        exec "$@"' sh "${command[@]}")
fi
# In a process group of their own and waited for, so that a signal to this script ends them at once.
set -m
"${command[@]}" &
tests=$!
set +m
wait "$tests"
