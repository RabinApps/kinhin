#!/bin/bash
# Runs one command, the tests of scripts/rust/outside-test.sh, which calls this and says what the variables mean. In a
# mount namespace of its own, so that nobody else sees what changes here: the tools over /usr, the settings of FUSE, and
# for an ordinary user a /dev/fuse that is open to all, as udev makes it.
set -euo pipefail

if [[ "${1:-}" != --inside ]]; then
    exec unshare --mount --propagation unchanged "$0" --inside "$@"
fi
shift

folder="$KINHIN_OUTSIDE_FOLDER"
user="${KINHIN_OUTSIDE_USER:-root}"
# Else the systemd of whoever runs this would start the helpers, on a machine that has one.
unset XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS

# What is mounted at a path from here on stays in this namespace. Only the folder of the tests is still shared.
own() {
    mount --make-private "$(findmnt --noheadings --output TARGET --target "$1" | tail -n 1)"
}

if [[ -n "${KINHIN_OUTSIDE_TOOLS:-}" ]]; then
    own /usr
    own /etc
    mkdir -p "$folder/etc" "$folder/usr/bin"
    echo user_allow_other >"$folder/etc/fuse.conf"
    # The package has it so, but not where it was only unpacked.
    install --mode 4755 "$(PATH="${KINHIN_OUTSIDE_TOOLS//://bin:}/bin:$PATH" command -v fusermount3)" "$folder/usr/bin/"
    mount -t overlay overlay -o "lowerdir=$folder/usr:$KINHIN_OUTSIDE_TOOLS:/usr" /usr
    mount -t overlay overlay -o "lowerdir=$folder/etc:/etc" /etc
fi

as_user=(env)
if [[ "$user" != root ]]; then
    mknod "$folder/fuse" c 10 229
    chmod 666 "$folder/fuse"
    own /dev
    mount --bind "$folder/fuse" /dev/fuse
    # Its own groups, and the one that Docker's socket is for.
    as_user=(setpriv --reuid "$(id -u "$user")" --regid "$(id -g "$user")"
        --groups "$(id -G "$user" | tr ' ' ,),$(stat --format %g /var/run/docker.sock)"
        env "HOME=$folder" "USER=$user" "LOGNAME=$user")
fi

if [[ -z "${KINHIN_OUTSIDE_SYSTEMD:-}" ]]; then
    exec "${as_user[@]}" "$@"
fi

# The systemd of a user, on any machine that has its program: it needs a control group of its own, and believes that it
# may run once this folder is there.
group="/sys/fs/cgroup/$KINHIN_OUTSIDE_PREFIX"
own /sys/fs/cgroup
mount -t cgroup2 cgroup2 /sys/fs/cgroup
own /run
mkdir -p "$folder/run" /run/systemd
mount -t tmpfs tmpfs /run/systemd
mkdir /run/systemd/system "$group"
chmod 700 "$folder/run"
chown -R "$user" "$folder/run" "$group"
as_user+=("XDG_RUNTIME_DIR=$folder/run")
(
    echo "$BASHPID" >"$group/cgroup.procs"
    exec "${as_user[@]}" /lib/systemd/systemd --user --unit=basic.target
) >"$folder/systemd.log" 2>&1 &
for _ in {1..50}; do
    "${as_user[@]}" systemctl --user show-environment >/dev/null 2>&1 && break
    sleep 0.1
done
status=0
"${as_user[@]}" "$@" || status=$?
echo 1 >"$group/cgroup.kill"
exit "$status"
