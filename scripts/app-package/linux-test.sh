#!/bin/bash
# Installs the deb and the rpm in clean containers: a broken file, a first install, an upgrade while the app and the daemon
# run, removal and purge. Needs Docker, and network for the packages of the distribution.
#
#   scripts/app-package/linux-test.sh <old folder> <new folder> [image …]
#
# The folders hold what scripts/app-package.sh made for two versions; --repack makes a second one quickly. The images are
# those below by default. An image that has a proxy of its own set up works too (KINHIN_TEST_DOCKER_ARGS="--network host").
set -euo pipefail

if [[ "${1:-}" != --inside ]]; then
    usage="usage: $0 <old folder> <new folder> [image …]"
    old="$(cd "${1:?$usage}" && pwd)"
    new="$(cd "${2:?$usage}" && pwd)"
    shift 2
    [[ $# -gt 0 ]] || set -- debian:12 debian:13 ubuntu:24.04 fedora:43
    failed=()
    read -ra more <<<"${KINHIN_TEST_DOCKER_ARGS:-}"
    for image in "$@"; do
        echo ""
        echo "==> $image"
        docker run --rm --init --user root --entrypoint bash ${more[@]+"${more[@]}"} -v "$old:/old:ro" -v "$new:/new:ro" \
            -v "$(cd "$(dirname "$0")" && pwd)/linux-test.sh:/test.sh:ro" "$image" /test.sh --inside || failed+=("$image")
    done
    if [[ ${#failed[@]} -gt 0 ]]; then
        echo "package test: FAILED on ${failed[*]}" >&2
        exit 1
    fi
    echo ""
    echo "package test: passed on $*"
    exit 0
fi

# --- In the container, as root ----------------------------------------------
LOG=/tmp/log
APP=/usr/lib/kinhin
HOME_OF_USER=/home/tester
fail() {
    echo "FAIL: $*" >&2
    [[ ! -s $LOG ]] || tail -40 $LOG | sed 's/^/    /' >&2
    exit 1
}
ok() { echo "  ok: $*"; }
quietly() { "$@" >$LOG 2>&1; }
as_user() { runuser -u tester -- env HOME=$HOME_OF_USER USER=tester LANG=C.UTF-8 XDG_RUNTIME_DIR=/run/tester "$@"; }

if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    kind=deb
    file() { ls "$1"/kinhin_*.deb; }
    prepare() { apt-get update -qq && apt-get install -y -qq --no-install-recommends xvfb x11-utils procps; }
    install() { apt-get install -y --no-install-recommends "$1"; }
    upgrade() { install "$1"; }
    remove() { apt-get remove -y kinhin; }
    purge() { apt-get purge -y kinhin; }
    installed() { dpkg-query -W -f '${Version} ${db:Status-Status}\n' kinhin 2>/dev/null | sed -n 's/ installed$//p'; }
    # Images for containers are set up to leave out documentation.
    verify() { ! dpkg --verify kinhin | grep -v ' /usr/share/\(doc\|man\|lintian\)/' >$LOG; }
else
    kind=rpm
    file() { ls "$1"/kinhin-*.rpm; }
    prepare() { dnf install -y -q xorg-x11-server-Xvfb xprop procps-ng util-linux diffutils findutils; }
    offline=()
    getent hosts mirrors.fedoraproject.org >/dev/null || offline=("--disablerepo=*")
    install() { dnf install -y ${offline[@]+"${offline[@]}"} --setopt=install_weak_deps=False --nogpgcheck "$1"; }
    upgrade() { install "$1"; }
    remove() { dnf remove -y ${offline[@]+"${offline[@]}"} kinhin; }
    purge() { :; }
    installed() { rpm -q --qf '%{VERSION}\n' kinhin 2>/dev/null | grep -v 'not installed'; }
    verify() { rpm -V kinhin; }
fi

# What belongs to nobody else, outside the user's folder.
traces() { find / -xdev \( -path /proc -o -path /sys -o -path /tmp -o -path /run -o -path /old -o -path /new -o -path $HOME_OF_USER -o -path /var/log -o -path /var/cache -o -path /var/lib/dnf -o -path /usr/lib/sysimage \) -prune -o -iname '*kinhin*' -print; }
data() { (cd $HOME_OF_USER && find . -type f -exec md5sum {} + | sort); }
answers() { quietly as_user kinhin status --json && grep -q '"daemonRunning": true' $LOG; }
alive() { kill -0 "$1" 2>/dev/null; }

has() { command -v "$1" >/dev/null; }
# An image of a whole desktop has them, and then the test needs no network.
if ! { has Xvfb || has Xvnc; } || ! has xprop || ! has pgrep; then
    quietly prepare || fail "the tools of the test"
fi
useradd -m -s /bin/bash tester 2>/dev/null || true
mkdir -p /run/tester && chown tester /run/tester && chmod 700 /run/tester
# The daemon makes the rest of the folder when it runs.
as_user mkdir -p $HOME_OF_USER/.local/share/Kinhin
as_user sh -c 'echo "# mine" > ~/.local/share/Kinhin/mine.txt'
before="$(data)"
[[ -z "$(traces)" ]] || fail "the image has kinhin already"

# A file that did not arrive whole.
head -c 3000000 "$(file /old)" >"/tmp/broken.$kind"
if quietly install "/tmp/broken.$kind"; then fail "a broken file was installed"; fi
[[ -z "$(installed)" && -z "$(traces)" ]] || fail "a broken file left something: $(traces)"
ok "a broken file is refused and leaves nothing"

quietly install "$(file /old)" || fail "the install"
old_version="$(installed)"
[[ -n "$old_version" ]] || fail "it is not installed"
verify || fail "files differ from the package"
ok "installed $old_version"
[[ "$(data)" == "$before" ]] || fail "the install changed the user's files"
! { pgrep -x kinhin || pgrep -x kinhin_app; } >/dev/null || fail "the install started something"
! find /etc/systemd /usr/lib/systemd /etc/xdg -iname '*kinhin*' 2>/dev/null | grep -q . || fail "the install added a service"
ok "nothing was started, and the user's files are as they were"

[[ "$(readlink -f /usr/bin/kinhin)" == $APP/kinhin ]] || fail "/usr/bin/kinhin leads to $(readlink -f /usr/bin/kinhin)"
grep -qxE "deb|rpm" $APP/install-method || fail "the package does not say who installed it"
as_user kinhin --version >$LOG || fail "kinhin --version"
ok "$(cat $LOG)"
for program in "$APP"/kinhin "$APP"/kinhin_app "$APP"/lib/*.so; do
    case "$program" in
        # The engine provides what the plugins call, and each program loads it first.
        *_plugin.so) ldd "$program" ;;
        *) ldd -r "$program" ;;
    esac >$LOG 2>&1 || true
    if grep -E 'not found|undefined symbol' $LOG; then fail "$program lacks a library"; fi
done
ok "every library is there"

# Containers run no systemd, so a stand-in says yes to everything.
rm -f /usr/bin/systemctl
printf '#!/bin/sh\nexit 0\n' >/usr/bin/systemctl
chmod 755 /usr/bin/systemctl
quietly as_user kinhin daemon install || fail "kinhin daemon install"
unit=$HOME_OF_USER/.config/systemd/user/kinhin.service
grep -qxF "ExecStart=\"$APP/kinhin\" daemon" $unit || fail "the unit runs $(grep ExecStart $unit)"
ok "the daemon's service runs $APP/kinhin"

as_user kinhin daemon >/tmp/daemon.log 2>&1 &
for _ in $(seq 30); do
    if answers; then break; fi
    sleep 1
done
daemon="$(pgrep -u tester -x kinhin | tail -1 || true)"
if ! answers || [[ -z "$daemon" ]]; then
    cp /tmp/daemon.log $LOG
    fail "the daemon did not start"
fi
ok "the daemon runs"

if has Xvfb; then
    Xvfb :77 -screen 0 1280x800x24 -nolisten tcp >/dev/null 2>&1 &
else
    Xvnc :77 -geometry 1280x800 -depth 24 -SecurityTypes None -publicIP 127.0.0.1 >/dev/null 2>&1 &
fi
sleep 2
export DISPLAY=:77
start_app() {
    as_user env LIBGL_ALWAYS_SOFTWARE=1 $APP/kinhin_app >/tmp/app.log 2>&1 &
    for _ in $(seq 40); do
        xprop -name kinhin WM_CLASS >/dev/null 2>&1 && break
        sleep 1
    done
    sleep 5
    app="$(pgrep -u tester -x kinhin_app | tail -1 || true)"
    if [[ -z "$app" ]] || ! xprop -name kinhin WM_NAME WM_CLASS >$LOG 2>&1; then
        cp /tmp/app.log $LOG
        fail "the app did not open its window"
    fi
}
start_app
ok "the app opened its window: $(grep WM_CLASS $LOG)"
grep -q com.RabinApps.kinhin_app $LOG || fail "the window does not have the name of the desktop file"

# An upgrade that fails leaves the old version.
head -c 3000000 "$(file /new)" >"/tmp/broken.$kind"
if quietly upgrade "/tmp/broken.$kind"; then fail "a broken upgrade was installed"; fi
{ [[ "$(installed)" == "$old_version" ]] && verify; } || fail "a broken upgrade changed the installed version"
as_user kinhin --version >/dev/null || fail "the CLI after a broken upgrade"
ok "a broken upgrade leaves $old_version"

owned="$(data)"
quietly upgrade "$(file /new)" || fail "the upgrade"
new_version="$(installed)"
[[ "$new_version" != "$old_version" ]] || fail "the upgrade left $old_version"
verify || fail "files differ from the package after the upgrade"
! grep -q 'kinhin is removed' $LOG || fail "the upgrade says that kinhin was removed"
[[ "$(readlink -f /usr/bin/kinhin)" == $APP/kinhin && -x $APP/kinhin ]] || fail "the upgrade moved the CLI"
as_user test -x "$(sed -n 's/^ExecStart="\(.*\)" daemon$/\1/p' $unit)" || fail "the service lost its program"
ok "upgraded to $new_version, at the same path"
sleep 3
alive "$daemon" || fail "the upgrade ended the daemon"
alive "$app" || { cp /tmp/app.log $LOG; fail "the upgrade ended the app"; }
answers || fail "the old daemon does not answer the new CLI"
ok "the app and the daemon of the old version still run"
diff <(grep -v '/logs/\|\.log\|state\|\.lock\|\.sock' <<<"$owned") <(data | grep -v '/logs/\|\.log\|state\|\.lock\|\.sock') >$LOG ||
    fail "the upgrade changed the user's files"

kill "$app"; sleep 1; pkill -9 -x kinhin_app || true
start_app
ok "the app of the new version starts"

remove >$LOG 2>&1 || fail "the removal"
[[ -z "$(installed)" ]] || fail "it is still installed"
grep -q 'systemctl --user disable --now kinhin.service' $LOG || fail "the removal does not say how to remove the daemon"
[[ -f $HOME_OF_USER/.local/share/Kinhin/mine.txt && -f $unit ]] || fail "the removal took the user's files"
ok "removed; the user's files stay, and it says how to remove the daemon"
quietly purge || fail "the purge"
[[ -z "$(traces)" ]] || fail "left behind: $(traces)"
[[ -f $HOME_OF_USER/.local/share/Kinhin/mine.txt ]] || fail "the purge took the user's files"
ok "nothing is left"
