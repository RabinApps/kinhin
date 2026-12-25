#!/bin/bash
# Tries the disk image that scripts/app-package.sh made: its signature, its CLI, the refusal to install a daemon from an
# image, and that the app starts.
#
# It needs a Mac without a kinhin daemon, such as a VM or a CI runner, and refuses any other. An app that finds no daemon in
# its support folder installs one, under the one name that launchd has for it on a Mac: that would stop the daemon that runs.
# The one that the app installs here stays, so take a machine that is thrown away.
#
#   scripts/app-package/macos-test.sh <disk image> <version>
set -euo pipefail

usage="usage: $0 <disk image> <version>"
DMG="${1:?$usage}"
VERSION="${2:?$usage}"
AGENT="gui/$(id -u)/com.kinhin.daemon"
if launchctl print "$AGENT" >/dev/null 2>&1; then
    echo "FAIL: this Mac has a kinhin daemon ($AGENT), and the app would replace it. Use another Mac or a VM." >&2
    exit 1
fi
T="$(mktemp -d)"
MOUNT="$T/mount"
PID=""
cleanup() {
    [[ -z "$PID" ]] || kill -9 "$PID" 2>/dev/null || true
    [[ ! -d "$MOUNT" ]] || hdiutil detach "$MOUNT" -quiet -force || true
    rm -rf "$T"
}
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "  ok: $*"; }

mkdir "$MOUNT"
hdiutil attach "$DMG" -mountpoint "$MOUNT" -nobrowse -readonly -quiet
image="$(find "$MOUNT" -maxdepth 1 -name '*.app')"
[[ -d "$image" ]] || fail "no app in the image"
[[ "$(readlink "$MOUNT/Applications")" == /Applications ]] || fail "no link to Applications"
codesign --verify --deep --strict --verbose=2 "$image" || fail "the signature of the app"
codesign --verify --strict "$image/Contents/Resources/bin/kinhin" || fail "the signature of the CLI"
helper="$image/Contents/Resources/bin/kinhin-macos-helper"
codesign --verify --strict "$helper" || fail "the signature of the helper"
said="$(echo '{"protocol":1,"id":1,"method":"ping","params":{}}' | "$helper" rpc)"
[[ "$said" == *'"result":{"version":'* ]] || fail "the helper says '$said'"
# Not through a pipe: grep stops at its match, and codesign would then fail to write the rest.
said="$(codesign -dv "$image/Contents/Resources/bin/kinhin" 2>&1)"
grep -qx 'Identifier=kinhin' <<<"$said" || fail "the identifier of the CLI, which is signed as: $said"
ok "the signatures are good"

export KINHIN_SUPPORT_DIR="$T/support" KINHIN_LAUNCH_AGENTS_DIR="$T/agents"
if "$image/Contents/Resources/bin/kinhin" daemon install >"$T/log" 2>&1; then fail "a daemon was installed from an image"; fi
grep -q 'read-only volume' "$T/log" || { cat "$T/log" >&2; fail "it was refused for another reason"; }
ok "no daemon can be installed from the image"

app="$T/$(basename "$image")"
ditto "$image" "$app"
said="$("$app/Contents/Resources/bin/kinhin" --version)"
[[ "${said##* }" == "$VERSION" ]] || fail "the CLI says '$said', not $VERSION"
ok "$said"

shown="$(osascript -l JavaScript -e 'ObjC.import("Foundation"); function run(argv) {
    return ObjC.unwrap($.NSFileManager.defaultManager.displayNameAtPath(argv[0])) }' "$app")"
# With "show all filename extensions" in Finder it ends with .app.
[[ "${shown%.app}" == Kinhin ]] || fail "the system calls the app '$shown', not Kinhin"
ok "the system calls the app Kinhin"

"$app/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")" >"$T/log" 2>&1 &
PID=$!
for _ in $(seq 15); do
    sleep 1
    kill -0 "$PID" 2>/dev/null || { cat "$T/log" >&2; fail "the app ended by itself"; }
done
grep -q 'the app starts' "$T/support/logs/kinhin-app.log" || { cat "$T/log" >&2; fail "the app did not get to its start"; }
ok "the app starts and stays"
