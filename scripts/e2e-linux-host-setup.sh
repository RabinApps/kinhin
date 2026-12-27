#!/bin/bash
# Make the Linux Tart VM that stands in for a Linux host in the e2e suite (BitbucketStrictDockerTests,
# docs/e2e-testing.md "Bitbucket strict on a Linux host"), and the Linux kinhin the lane installs in it.
#
#   scripts/e2e-linux-host-setup.sh check        read-only report (the default when no command is given)
#   scripts/e2e-linux-host-setup.sh build        build a debug Linux kinhin in Docker, into .build/linux-host-e2e/kinhin
#   scripts/e2e-linux-host-setup.sh provision    make or update the base VM: packages, settings, key, step image
#   scripts/e2e-linux-host-setup.sh verify       boot a throwaway clone of the base VM and probe what the lane needs
#   scripts/e2e-linux-host-setup.sh remove       delete the base VM and its SSH key
#
# Add --dry-run to anything that changes the Mac or the VM: every command is printed and nothing runs.
#
# Idempotent: `provision` starts from the existing base VM when there is one and only adds what is missing, so run it
# again after a kinhin change that needs a new step image (`build` first). The lane itself copies the newest
# `build` into each clone, so a code change alone needs only `build`.
#
# What `provision` installs in the VM (Ubuntu 24.04 arm64, `ghcr.io/cirruslabs/ubuntu:latest` by default):
#   - Docker Engine from Ubuntu's own packages (docker.io, docker-buildx), the VM's user in the `docker` group
#   - bubblewrap and socat, with the AppArmor profile docs/tasks.md gives for /usr/bin/bwrap when Ubuntu restricts
#     unprivileged user namespaces (kernel.apparmor_restrict_unprivileged_userns=1)
#   - fuse3 and fuse2fs, and `user_allow_other` in /etc/fuse.conf
#   - libcurl4, zlib1g, libstdc++6, openssl, ca-certificates, curl, jq and iproute2
#   - lingering for the VM's user (loginctl enable-linger), so its systemd user manager outlives an SSH session
#   - this Mac's lane key in ~/.ssh/authorized_keys; the clone's own password login is left as the image has it
#   - kinhin from `build` in ~/ke2e-bin, and the step image `kinhin-e2e-bitbucket`, baked with
#     `kinhin image prepare --docker` and a placeholder token
#
# What it deliberately does not do: turn the user-namespace restriction off, install the Bitbucket runner (each lane
# runs `kinhin setup repair host-agent`), hold a forge token (the lane passes it on stdin), or touch any VM but its
# own (`linux-host-e2e`, and `ke2e-lh-verify-*` while `verify` runs).
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

say() { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
    cat >&2 <<'EOF'
usage: scripts/e2e-linux-host-setup.sh <check|build|provision|verify|remove> [options]

  --dry-run         print every command, change nothing (check is always read-only)
  --name NAME       the base VM (default linux-host-e2e; the lane reads KINHIN_E2E_LINUX_HOST_VM)
  --base IMAGE      what a new base VM is cloned from (default ghcr.io/cirruslabs/ubuntu:latest)
  --user NAME       the VM's login user (default admin, with the image's password admin)
  --key PATH        the lane's SSH key (default ~/Library/Application Support/kinhin-e2e/linux-host/id_ed25519)
  --image TAG       the step image baked in the VM (default kinhin-e2e-bitbucket)
  --release         build kinhin in release mode (the lane needs debug: the trial switch is debug-only)
  -h, --help        this text
EOF
    exit "${1:-2}"
}

command=check
dry=0
name=linux-host-e2e
base=ghcr.io/cirruslabs/ubuntu:latest
user=admin
key="$HOME/Library/Application Support/kinhin-e2e/linux-host/id_ed25519"
image=kinhin-e2e-bitbucket
configuration=debug

while (( $# )); do
    case "$1" in
        check|build|provision|verify|remove) command=$1 ;;
        --dry-run) dry=1 ;;
        --release) configuration=release ;;
        --name|--base|--user|--key|--image)
            (( $# >= 2 )) || { echo "$1 needs a value" >&2; usage; }
            case "$1" in
                --name) name=$2 ;;
                --base) base=$2 ;;
                --user) user=$2 ;;
                --key) key=$2 ;;
                --image) image=$2 ;;
            esac
            shift ;;
        -h|--help) usage 0 ;;
        *) echo "unknown argument: $1" >&2; usage ;;
    esac
    shift
done

# The sweep deletes ke2e-* VMs and a fleet adopts kinhin-* ones: the base VM must be neither.
case "$name" in ke2e-*|ke2ed-*|kinhin-*) die "--name $name would be swept or adopted; pick another" ;; esac
[[ $user =~ ^[a-z_][a-z0-9_-]*$ ]] || die "--user $user is not a valid user name"
[[ $image =~ ^[a-z0-9][a-z0-9._/:-]*$ ]] || die "--image $image is not a valid image reference"

binary="$root/.build/linux-host-e2e/kinhin"
[[ $(uname -s) == Darwin ]] || die "this script drives Tart and runs on a Mac; on Linux, use the host itself"

run() {
    if (( dry )); then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi
    "$@"
}

scratch="$(mktemp -d)"
tart_pid=""
cleanup() {
    if [[ -n $tart_pid ]] && kill -0 "$tart_pid" 2>/dev/null; then
        tart stop "$vm" --timeout 60 >/dev/null 2>&1 || kill "$tart_pid" 2>/dev/null || true
    fi
    if [[ ${vm:-} == ke2e-lh-verify-* ]]; then tart delete "$vm" >/dev/null 2>&1 || true; fi
    rm -rf "$scratch"
}
trap cleanup EXIT

ssh_opts=(-F /dev/null -o IdentitiesOnly=yes -o IdentityAgent=none -o StrictHostKeyChecking=no
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10)

# in_vm LABEL [ARGS...]: run the script on stdin with bash as the VM's user (key only), with ARGS as $1...
# `in_vm --root LABEL [ARGS...]` runs it as root through the user's passwordless sudo.
in_vm() {
    local shell=(bash -s --)
    if [[ $1 == --root ]]; then
        shell=(sudo -n bash -s --)
        shift
    fi
    local label=$1
    shift
    if (( dry )); then
        say "[dry-run] in the VM ($([[ ${shell[0]} == sudo ]] && echo root || echo "$user")): $label $*"
        cat >/dev/null
        return 0
    fi
    ssh "${ssh_opts[@]}" -o BatchMode=yes -i "$key" "$user@$ip" -- "${shell[@]}" "$@"
}

local_vms() { tart list --source local --quiet 2>/dev/null; }
has_vm() { local_vms | grep -qxF "$1"; }

# --- check -----------------------------------------------------------------------------------------------

check() {
    local missing=0
    command -v tart >/dev/null && say "tart: $(tart --version)" || { warn "tart is not installed"; missing=1; }
    if command -v docker >/dev/null && docker info >/dev/null 2>&1; then
        say "docker: running (needed by build)"
    else
        warn "docker is not running: build needs it"
    fi
    if command -v tart >/dev/null && has_vm "$name"; then
        say "base VM: $name"
    else
        warn "no local VM $name: run provision"
        missing=1
    fi
    [[ -f $key ]] && say "SSH key: $key" || { warn "no SSH key at $key: run provision"; missing=1; }
    if [[ -x $binary ]]; then
        say "Linux kinhin: $binary ($(file -b "$binary" | cut -d, -f1-2))"
    else
        warn "no Linux kinhin at $binary: run build"
        missing=1
    fi
    if (( missing )); then
        echo "not ready for the lane"
        return 1
    fi
    echo "ready: KINHIN_E2E_LINUX_HOST_VM=$name"
}

# --- build -----------------------------------------------------------------------------------------------

# A debug build with the Swift runtime linked in, for the VM's architecture, in the official image the VM matches
# (Ubuntu 24.04). The checkout is mounted read-only and copied, as scripts/build-linux.sh does; a named volume keeps
# the Linux build products apart from this Mac's .build between runs.
build() {
    command -v docker >/dev/null && docker info >/dev/null 2>&1 || die "build needs Docker running on this Mac"
    say "building kinhin ($configuration) for linux/arm64"
    run mkdir -p "$(dirname "$binary")"
    run docker run --rm --platform linux/arm64 \
        -v "$root:/checkout:ro" -v kinhin-e2e-linux-host-build:/build -v "$(dirname "$binary"):/out" \
        swift:6.3-noble bash -ceu '
            mkdir -p /src
            cd /checkout
            cp -R Package.swift Package.resolved Sources Tests Plugins firewall scripts /src/
            cd /src
            scripts/ci-install-swift.sh  # libsqlite3-dev
            swift build --scratch-path /build -c "$1" --product kinhin --static-swift-stdlib
            install -m 755 "$(swift build --scratch-path /build -c "$1" --show-bin-path)/kinhin" /out/kinhin
            rm -rf /src
        ' bash "$configuration"
    (( dry )) || say "built $binary"
}

# --- provision -------------------------------------------------------------------------------------------

boot() { # boot VM: start it headless and wait for its address
    vm=$1
    if (( dry )); then
        say "[dry-run] tart run --no-graphics $vm, then wait for tart ip"
        ip=192.0.2.10
        return 0
    fi
    tart run --no-graphics "$vm" >"$scratch/tart.log" 2>&1 &
    tart_pid=$!
    ip=""
    for _ in $(seq 1 100); do
        ip="$(tart ip "$vm" 2>/dev/null || true)"
        [[ -n $ip ]] && break
        sleep 3
    done
    [[ -n $ip ]] || die "$vm got no address: $(tail -5 "$scratch/tart.log")"
    for _ in $(seq 1 60); do
        nc -z -G 3 "$ip" 22 >/dev/null 2>&1 && return 0
        sleep 3
    done
    die "$vm does not answer on port 22"
}

shutdown_vm() {
    (( dry )) && { say "[dry-run] tart stop $vm"; return 0; }
    tart stop "$vm" --timeout 120 >/dev/null 2>&1 || true
    wait "$tart_pid" 2>/dev/null || true
    tart_pid=""
}

# The image's own password login, once, to install the key. OpenSSH's password helper stands in for sshpass.
install_key() {
    if (( dry )); then
        say "[dry-run] install $key.pub for $user on the VM"
        return 0
    fi
    if ssh "${ssh_opts[@]}" -o BatchMode=yes -i "$key" "$user@$ip" true 2>/dev/null; then
        say "the lane key already logs in"
        return 0
    fi
    say "installing the lane key with the image's password login"
    printf '#!/bin/sh\necho %s\n' "$user" >"$scratch/askpass"
    chmod 700 "$scratch/askpass"
    SSH_ASKPASS="$scratch/askpass" SSH_ASKPASS_REQUIRE=force \
        ssh "${ssh_opts[@]}" -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 "$user@$ip" \
        'umask 077 && mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys' <"$key.pub" \
        || die "could not log in as $user with the image's password; install $key.pub yourself"
    ssh "${ssh_opts[@]}" -o BatchMode=yes -i "$key" "$user@$ip" true || die "the lane key does not log in"
}

# Runs as root in the VM. Idempotent: each step checks first.
root_setup='
set -euo pipefail
user="$1"
. /etc/os-release
[ "$ID $VERSION_ID" = "ubuntu 24.04" ] || { echo "expected Ubuntu 24.04, got $ID $VERSION_ID" >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive
packages="docker.io docker-buildx bubblewrap socat fuse3 fuse2fs e2fsprogs ca-certificates curl openssl libcurl4 zlib1g libstdc++6 jq iproute2"
missing=""
for p in $packages; do dpkg-query -W -f="\${Status}" "$p" 2>/dev/null | grep -q "ok installed" || missing="$missing $p"; done
if [ -n "$missing" ]; then
  echo "installing:$missing"
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends --no-remove $missing
fi
systemctl enable --now docker >/dev/null
id -nG "$user" | tr " " "\n" | grep -qx docker || usermod -aG docker "$user"
grep -qx user_allow_other /etc/fuse.conf || echo user_allow_other >> /etc/fuse.conf
loginctl enable-linger "$user"
modprobe fuse 2>/dev/null || true
if [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null || echo 0)" = 1 ] && [ ! -f /etc/apparmor.d/bwrap ]; then
  echo "allowing user namespaces for /usr/bin/bwrap only (docs/tasks.md)"
  cat > /etc/apparmor.d/bwrap <<PROFILE
abi <abi/4.0>,
include <tunables/global>
profile bwrap /usr/bin/bwrap flags=(unconfined) {
  userns,
}
PROFILE
  apparmor_parser -r /etc/apparmor.d/bwrap
fi
# The root partition grows to the disk tart set, where the image does not do it at boot.
if command -v growpart >/dev/null; then
  root_dev="$(findmnt -no SOURCE /)"
  disk="/dev/$(lsblk -no PKNAME "$root_dev")"
  part="${root_dev##*[!0-9]}"
  growpart "$disk" "$part" >/dev/null 2>&1 && resize2fs "$root_dev" >/dev/null 2>&1 || true
fi
df -h / | tail -1
'

# Runs as the VM's user, in a fresh login (so the docker group applies). Bakes the step image if it is missing.
user_setup='
set -euo pipefail
image="$1"
bin="$HOME/ke2e-bin/kinhin"
"$bin" version
if docker image inspect "$image" >/dev/null 2>&1; then
  echo "step image $image: present"
  exit 0
fi
work="$(mktemp -d)"
trap "rm -rf \"$work\"" EXIT
cat > "$work/config.yaml" <<YAML
version: 1
accounts:
  - name: bitbucket
    forge: bitbucket
    scope: "e2e/placeholder"
min_runners: 0
max_runners: 1
runtimes:
  default: docker
docker:
  image: "$image"
  base_image: "ubuntu:24.04"
YAML
chmod 600 "$work/config.yaml"
# A placeholder: image prepare downloads the agent only when a token is stored, and needs no real one.
KINHIN_SUPPORT_DIR="$work" KINHIN_TOKEN_STORE=env KINHIN_TOKEN_BITBUCKET=e2e-placeholder-token \
  "$bin" image prepare --docker --target "$image"
'

# What the lane needs, probed as the VM's user. Prints one line per check and fails if any fails.
probe='
set -uo pipefail
failed=0
ok() { echo "ok    $*"; }
bad() { echo "FAIL  $*"; failed=1; }
uname -srm
docker info --format "{{.ServerVersion}}" >/dev/null 2>&1 && ok "docker $(docker info --format "{{.ServerVersion}}")" || bad "docker: the user cannot reach the daemon"
bwrap --unshare-user --unshare-pid --unshare-net --die-with-parent --ro-bind / / --proc /proc --dev /dev true 2>/dev/null \
  && ok "bwrap makes user, pid and network namespaces" || bad "bwrap: user namespaces refused (AppArmor?)"
command -v socat >/dev/null && ok "socat" || bad "socat missing"
grep -q landlock /sys/kernel/security/lsm 2>/dev/null && ok "landlock in $(cat /sys/kernel/security/lsm)" || bad "landlock is not an active LSM"
[ -c /dev/fuse ] && ok "/dev/fuse" || bad "/dev/fuse missing"
grep -qx user_allow_other /etc/fuse.conf && ok "user_allow_other" || bad "user_allow_other is not in /etc/fuse.conf"
loginctl show-user "$USER" -p Linger 2>/dev/null | grep -q yes && ok "linger" || bad "linger is off"
[ -n "${XDG_RUNTIME_DIR:-}" ] && systemctl --user show-environment >/dev/null 2>&1 \
  && ok "user systemd at $XDG_RUNTIME_DIR" || bad "no systemd user manager in an SSH login"
work="$(mktemp -d)"
mnt="$work/mnt"; mkdir "$mnt"
if truncate -s 64M "$work/disk.img" && mkfs.ext4 -q -m 0 -F -E root_owner="$(id -u):$(id -g)" "$work/disk.img" \
  && fuse2fs -o fakeroot,allow_other "$work/disk.img" "$mnt" >/dev/null 2>&1; then
  if dd if=/dev/zero of="$mnt/fill" bs=1M count=128 2>&1 | grep -q "No space left"; then ok "fuse2fs stops a write at its size"; else bad "fuse2fs: no ENOSPC past its size"; fi
  rm -f "$mnt/fill"; echo probe > "$mnt/probe"
  if docker run --rm --network none --mount "type=bind,src=$mnt,dst=/m,bind-propagation=rprivate" ubuntu:24.04 cat /m/probe 2>/dev/null | grep -qx probe; then
    ok "a container reads a fuse2fs mount"
  else
    bad "a container cannot bind the fuse2fs mount (allow_other?)"
  fi
  fusermount3 -u "$mnt"
else
  bad "fuse2fs: cannot make or mount a disk"
fi
rm -rf "$work"
docker image inspect "$1" >/dev/null 2>&1 && ok "step image $1" || bad "no step image $1"
[ -x "$HOME/ke2e-bin/kinhin" ] && ok "$("$HOME/ke2e-bin/kinhin" version)" || bad "no kinhin in ~/ke2e-bin"
[ "$failed" = 0 ]
'

provision() {
    command -v tart >/dev/null || die "Tart is not installed (brew install cirruslabs/cli/tart)"
    [[ -x $binary ]] || (( dry )) || die "no Linux kinhin at $binary: run build first"
    if [[ ! -f $key ]]; then
        say "making the lane key $key"
        run mkdir -p "$(dirname "$key")"
        run chmod 700 "$(dirname "$key")"
        run ssh-keygen -q -t ed25519 -N '' -C kinhin-e2e-linux-host -f "$key"
    fi
    if has_vm "$name"; then
        say "updating the base VM $name"
    else
        say "cloning $base into $name"
        run tart clone "$base" "$name"
        run tart set "$name" --cpu 4 --memory 8192 --disk-size 50
    fi
    boot "$name"
    install_key
    say "packages and settings (as root)"
    in_vm --root root-setup "$user" <<<"$root_setup" || die "the root setup failed"
    say "kinhin and the step image (as $user, in a new login, so the docker group applies)"
    in_vm mkdir <<<'mkdir -p "$HOME/ke2e-bin" && chmod 700 "$HOME/ke2e-bin"'
    if (( dry )); then
        say "[dry-run] scp $binary to ~/ke2e-bin/kinhin"
    else
        scp "${ssh_opts[@]}" -q -i "$key" "$binary" "$user@$ip:ke2e-bin/kinhin"
    fi
    in_vm user-setup "$image" <<<"$user_setup"
    say "probing"
    in_vm probe "$image" <<<"$probe" || die "the VM is not ready for the lane; see the FAIL lines"
    # Clean state for the clones: no shell history, a fresh boot.
    in_vm history <<<'rm -f ~/.bash_history; history -c 2>/dev/null; true'
    shutdown_vm
    say "ready: KINHIN_E2E_LINUX_HOST_VM=$name"
}

verify() {
    command -v tart >/dev/null || die "Tart is not installed"
    has_vm "$name" || (( dry )) || die "no base VM $name: run provision"
    local clone
    clone="ke2e-lh-verify-$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')"
    run tart clone "$name" "$clone"
    boot "$clone"
    in_vm probe "$image" <<<"$probe" || die "a clone of $name is not ready for the lane"
    shutdown_vm
    run tart delete "$clone"
    vm=""
    say "a clone of $name is ready"
}

remove() {
    if command -v tart >/dev/null && has_vm "$name"; then
        say "deleting the VM $name"
        run tart delete "$name"
    fi
    if [[ -f $key ]]; then
        say "deleting the key $key"
        run rm -f "$key" "$key.pub"
    fi
}

case "$command" in
    check) check ;;
    build) build ;;
    provision) provision ;;
    verify) verify ;;
    remove) remove ;;
esac
