#!/bin/bash
# Exercises scripts/install.sh against a fake, signed release served over file://, with every destination in a temp
# folder: command line install, upgrade, rollback, retention, the refusals, uninstall, and on macOS the app path.
# Also checks scripts/stamp-version.sh. Needs OpenSSL 3 or newer (the signature cases) and, on macOS, `cc`.
#
#   scripts/install-test.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

T="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-install-test.XXXXXX")"
T="$(cd "$T" && pwd -P)"
APP_PID=""
trap '[[ -z "$APP_PID" ]] || kill "$APP_PID" 2>/dev/null; rm -rf "$T"' EXIT
OS="$(uname -s)"
fails=0
count=0

ok() { count=$((count + 1)); }
fail() { echo "FAIL: $1" >&2; [[ ! -f "$T/log" ]] || sed 's/^/    /' "$T/log" >&2; fails=$((fails + 1)); count=$((count + 1)); }
check() { local name="$1"; shift; if "$@"; then ok; else fail "$name"; fi; }
# succeeds <name> <command…> / refused <name> <message> <command…>: output goes to $T/log.
succeeds() { local name="$1"; shift; if "$@" >"$T/log" 2>&1; then ok; else fail "$name"; fi; }
refused() {
    local name="$1" message="$2"
    shift 2
    if "$@" >"$T/log" 2>&1; then fail "$name: expected a refusal"
    elif grep -q -- "$message" "$T/log"; then ok
    else fail "$name: expected '$message'"; fi
}

OPENSSL=""
for candidate in openssl /opt/homebrew/opt/openssl@{3,4}/bin/openssl /usr/local/opt/openssl@{3,4}/bin/openssl; do
    if [[ "$("$candidate" version 2>/dev/null)" =~ ^OpenSSL\ [3-9]\. ]]; then OPENSSL="$candidate"; break; fi
done
[[ -n "$OPENSSL" ]] || { echo "install-test: OpenSSL 3 or newer is required" >&2; exit 1; }
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }

case "$(uname -m)" in x86_64 | amd64) ARCH=x86_64 ;; *) ARCH=arm64 ;; esac

mkdir -p "$T/home" "$T/tmp" "$T/stubs" "$T/brew" "$T/release"
# Nothing the installer runs may reach the real service managers or apps.
for tool in launchctl systemctl osascript open; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$tool" "$T" > "$T/stubs/$tool"
    chmod +x "$T/stubs/$tool"
done
# The installer runs under a clean PATH, so hand it the OpenSSL found above; otherwise its own find_openssl sees only
# the system one (LibreSSL on macOS), skips the signature check and the signature cases fail.
printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$OPENSSL")" > "$T/stubs/openssl"
chmod +x "$T/stubs/openssl"

# --- Fake releases ----------------------------------------------------------
"$OPENSSL" genpkey -algorithm ed25519 -out "$T/key.pem" 2>/dev/null
"$OPENSSL" genpkey -algorithm ed25519 -out "$T/other.pem" 2>/dev/null
PUBLIC_KEY="$("$OPENSSL" pkey -in "$T/key.pem" -pubout -outform DER | tail -c 32 | "$OPENSSL" base64 -A)"
INSTALLER="$T/install.sh"
sed "s|^UPDATE_PUBLIC_KEY=.*|UPDATE_PUBLIC_KEY=\"$PUBLIC_KEY\"|" scripts/install.sh > "$INSTALLER"

# fake_binary <file> <version>
fake_binary() {
    if [[ "$OS" == Darwin ]]; then
        printf '#include <stdio.h>\n#include <string.h>\n#include <unistd.h>\nint main(int c, char **v) { if (c > 1 && !strcmp(v[1], "version")) puts("kinhin %s"); else sleep(60); return 0; }\n' "$2" > "$T/fake.c"
        cc -o "$1" "$T/fake.c"
    else
        printf '#!/bin/sh\necho "kinhin %s"\n' "$2" > "$1"
        chmod +x "$1"
    fi
}

fake_app_dmg() { # <dmg> <version>
    local root="$T/dmgroot"
    rm -rf "$root"
    mkdir -p "$root/kinhin.app/Contents/MacOS" "$root/kinhin.app/Contents/Resources/bin"
    fake_binary "$root/kinhin.app/Contents/MacOS/kinhin" "$2"
    fake_binary "$root/kinhin.app/Contents/Resources/bin/kinhin" "$2"
    cat > "$root/kinhin.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>test.kinhin.fake</string>
<key>CFBundleExecutable</key><string>kinhin</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
    codesign --force --sign - "$root/kinhin.app" 2>/dev/null
    hdiutil create -quiet -srcfolder "$root" -format UDZO -ov "$1"
}

sign() { # <version dir> [key]
    "$OPENSSL" pkeyutl -sign -inkey "${2:-$T/key.pem}" -rawin -in "$1/checksums.txt" | "$OPENSSL" base64 -A > "$1/checksums.txt.sig"
    echo >> "$1/checksums.txt.sig"
}

checksums() { # <version dir>
    (cd "$1" && sha kinhin-* > checksums.txt)
}

# release <version> [reported version]: download/v<version>/ with the CLI archive, a DMG, checksums and signature.
release() {
    local v="$1" dir="$T/release/download/v$1" work="$T/work"
    rm -rf "$work" "$dir"
    mkdir -p "$work" "$dir"
    fake_binary "$work/kinhin" "${2:-$v}"
    if [[ "$OS" == Darwin ]]; then
        (cd "$work" && zip -q "$dir/kinhin-cli-$v-arm64.zip" kinhin)
        fake_app_dmg "$dir/kinhin-$v-arm64.dmg" "$v"
    else
        tar -czf "$dir/kinhin-cli-$v-linux-$ARCH.tar.gz" -C "$work" kinhin
        echo dmg > "$dir/kinhin-$v-arm64.dmg"
    fi
    checksums "$dir"
    sign "$dir"
}

latest() { # <version>
    rm -rf "$T/release/latest"
    mkdir -p "$T/release/latest"
    cp -R "$T/release/download/v$1" "$T/release/latest/download"
}

DATA="$T/home/data/kinhin"
BIN="$T/home/bin"
APPS="$T/home/Applications"
BASE="file://$T/release"
# run [VAR=value…] -- [installer args]: the installer with a clean environment.
run() {
    local vars=()
    while [[ $# -gt 0 && "$1" != -- ]]; do vars+=("$1"); shift; done
    shift
    env -i HOME="$T/home" TMPDIR="$T/tmp" PATH="$T/stubs:/usr/bin:/bin:/usr/sbin:/sbin" HOMEBREW_PREFIX="$T/brew" \
        BIN_DIR="$BIN" INSTALL_DIR="$APPS" KINHIN_DATA_DIR="$DATA" KINHIN_DOWNLOAD_BASE="$BASE" \
        ${vars[@]+"${vars[@]}"} bash "${SCRIPT:-$INSTALLER}" "$@"
}
cli() { run -- --cli-only "$@"; }
installed() { [[ "$("$BIN/kinhin" version 2>/dev/null)" == "kinhin $1" ]]; }
versions() { local d out=""; for d in "$DATA"/versions/* "$DATA"/versions/.[!.]*; do [[ -e "$d" ]] && out+="$(basename "$d") "; done; echo "$out"; }
has_versions() { [[ "$(versions)" == "$1 " ]] || { echo "versions: $(versions)" >"$T/log"; return 1; }; }
untouched() { [[ ! -e "$DATA" && ! -e "$BIN/kinhin" && ! -e "$APPS/kinhin.app" ]]; }

release 1.0.0
release 1.1.0
release 1.2.0-beta-2

# --- Refusals that must leave nothing behind --------------------------------
latest 1.0.0
SCRIPT="$PWD/scripts/install.sh"
if [[ "$OS" == Linux ]]; then
    refused "unstamped installer on Linux" "no signing key" cli
    check "unstamped: nothing written" untouched
fi
unset SCRIPT
refused "http base" "refusing to download" run KINHIN_DOWNLOAD_BASE=http://example.invalid -- --cli-only
refused "data dir name" "ending in /kinhin" run KINHIN_DATA_DIR="$T/home/other" -- --cli-only
refused "unknown flag" "unknown option" cli --frob
mkdir -p "$T/brew/Cellar/kinhin-cli"
refused "brew formula installed" "Homebrew installed kinhin" cli
check "formula: nothing written" untouched
rm -rf "$T/brew/Cellar"
mkdir -p "$BIN" "$T/brew/Cellar/kinhin-cli/1/bin" "$T/npm/lib/node_modules/@kinhin/cli/bin"
touch "$T/brew/Cellar/kinhin-cli/1/bin/kinhin" "$T/npm/lib/node_modules/@kinhin/cli/bin/kinhin.js"
ln -s "$T/brew/Cellar/kinhin-cli/1/bin/kinhin" "$BIN/kinhin"
refused "bin link owned by brew" "Homebrew installed kinhin" cli
ln -sf "$T/npm/lib/node_modules/@kinhin/cli/bin/kinhin.js" "$BIN/kinhin"
refused "bin link owned by npm" "npm installed kinhin" cli
rm "$BIN/kinhin"
mv "$T/brew/Cellar" "$T/brew-away"
mkdir -p "$T/npm/bin"
ln -s ../lib/node_modules/@kinhin/cli/bin/kinhin.js "$T/npm/bin/kinhin"
chmod +x "$T/npm/lib/node_modules/@kinhin/cli/bin/kinhin.js"
refused "npm global on PATH" "npm installed kinhin" run PATH="$T/npm/bin:$T/stubs:/usr/bin:/bin:/usr/sbin:/sbin" -- --cli-only
echo "mine" > "$BIN/kinhin"
refused "foreign file at the link" "not a kinhin link" cli
check "foreign file kept" grep -qx mine "$BIN/kinhin"
rm -rf "$BIN" "$T/brew-away" "$T/npm"
check "refusals: nothing installed" untouched

# --- Install, upgrade, retention, rollback ----------------------------------
latest 1.0.0
succeeds "fresh install of the latest" cli
# The installer skips the signature on a Mac where it finds no OpenSSL 3, and the refusals below would then not test it.
check "fresh: signature verified" grep -q "Signature OK" "$T/log"
check "fresh: version runs" installed 1.0.0
check "fresh: layout" has_versions 1.0.0
check "fresh: current is relative" test "$(readlink "$DATA/current")" = versions/1.0.0
check "fresh: bin link" test "$(readlink "$BIN/kinhin")" = "$DATA/current/kinhin"
latest 1.1.0
succeeds "upgrade" cli
check "upgrade: version" installed 1.1.0
check "upgrade: previous kept" has_versions "1.0.0 1.1.0"
succeeds "upgrade to a pinned beta" run KINHIN_VERSION=1.2.0-beta-2 -- --cli-only
check "beta: version" installed 1.2.0-beta-2
check "beta: one previous only" has_versions "1.1.0 1.2.0-beta-2"
succeeds "reinstall" cli v1.2.0-beta-2
check "reinstall keeps the previous one" has_versions "1.1.0 1.2.0-beta-2"
succeeds "rollback" cli v1.1.0
check "rollback: version" installed 1.1.0
check "rollback keeps the newer one" has_versions "1.1.0 1.2.0-beta-2"

# --- One install at a time --------------------------------------------------
# Holds the installer's lock from another process, as a running install would.
(
    exec 9>>"$DATA/.install.lock"
    if [[ "$OS" == Darwin ]]; then perl -e 'flock(STDIN, 6) or exit 1' <&9; else flock -n 9; fi
    exec sleep 30
) &
holder=$!
sleep 1
refused "a second install waits its turn" "another kinhin install is running" run -- v1.0.0 --cli-only
check "locked out: unchanged" installed 1.1.0
kill "$holder" 2>/dev/null
wait "$holder" 2>/dev/null
succeeds "a lock file left behind does not block" run -- v1.1.0 --cli-only

# --- Verification failures leave the installed version alone ----------------
unchanged() { installed 1.1.0 && has_versions "1.1.0 1.2.0-beta-2"; }
release 1.3.0
sign "$T/release/download/v1.3.0" "$T/other.pem"
refused "signature from another key" "bad signature" cli v1.3.0
check "bad signature: unchanged" unchanged
release 1.3.0
echo "0000  extra" >> "$T/release/download/v1.3.0/checksums.txt"
refused "edited checksums.txt" "bad signature" cli v1.3.0
release 1.3.0
for f in "$T"/release/download/v1.3.0/kinhin-cli-*; do echo tampered >> "$f"; done
refused "tampered archive" "checksum mismatch" cli v1.3.0
check "bad checksum: unchanged" unchanged
release 1.3.0 9.9.9
refused "binary reporting another version" "expected 'kinhin 1.3.0'" cli v1.3.0
check "wrong version: unchanged" unchanged
release 1.3.0
rm "$T/release/download/v1.3.0/checksums.txt"
refused "no checksums.txt" "unverified download" cli v1.3.0
if [[ "$OS" == Linux ]]; then
    release 1.3.0
    rm "$T/release/download/v1.3.0/checksums.txt.sig"
    refused "no signature on Linux" "unsigned download" cli v1.3.0
    check "no signature: unchanged" unchanged
else
    release 1.3.0
    sed 's|^TEAM_ID=.*|TEAM_ID="ABCDE12345"|' "$INSTALLER" > "$T/install-team.sh"
    SCRIPT="$T/install-team.sh"
    refused "binary from another signer" "Developer ID" cli v1.3.0
    unset SCRIPT
    check "other signer: unchanged" unchanged
fi
refused "release that does not exist" "no checksums.txt" cli v7.7.7
head -n "$(($(wc -l < "$INSTALLER") - 1))" "$INSTALLER" > "$T/truncated.sh"
SCRIPT="$T/truncated.sh"
succeeds "truncated script does nothing" cli v1.0.0
unset SCRIPT
check "truncated: unchanged" unchanged
check "no staging or temp files left" test -z "$(ls -A "$T/tmp")"

# --- The Docker hint: a line of text on Linux, and never an install ----------
rm -rf "$DATA" "$BIN/kinhin"
mkdir -p "$T/no-docker" "$T/has-docker"
for tool in sudo apt-get usermod; do
    printf '#!/bin/sh\necho "%s $*" >> "%s/privileged"\n' "$tool" "$T" > "$T/stubs/$tool"
    chmod +x "$T/stubs/$tool"
done
printf '#!/bin/sh\necho "docker $*" >> "%s/privileged"\n' "$T" > "$T/has-docker/docker"
chmod +x "$T/has-docker/docker"
# The system tools without `docker`, which a CI machine may have.
for file in /usr/sbin/* /sbin/* /usr/bin/* /bin/*; do
    [[ "$(basename "$file")" == docker ]] || ln -sf "$file" "$T/no-docker/"
done
succeeds "first install without Docker" run PATH="$T/stubs:$T/no-docker" -- --cli-only v1.0.0
if [[ "$OS" == Linux ]]; then
    check "no Docker: hint shown" grep -q 'kinhin setup repair docker' "$T/log"
    rm -rf "$DATA" "$BIN/kinhin"
    succeeds "first install with Docker" run PATH="$T/stubs:$T/has-docker:$T/no-docker" -- --cli-only v1.0.0
    check "Docker present: no hint" test "$(grep -ci docker "$T/log")" = 0
else
    check "macOS: Docker not mentioned" test "$(grep -ci docker "$T/log")" = 0
fi
check "installer ran nothing privileged" test ! -e "$T/privileged"
rm "$T/stubs/sudo" "$T/stubs/apt-get" "$T/stubs/usermod"

# --- Uninstall --------------------------------------------------------------
if [[ "$OS" == Linux ]]; then
    unit="$T/home/.config/systemd/user/kinhin.service"
else
    unit="$T/home/Library/LaunchAgents/com.kinhin.daemon.plist"
fi
mkdir -p "$(dirname "$unit")"
echo "ExecStart=\"$DATA/current/kinhin\" daemon" > "$unit"
echo keep > "$DATA/keep"
succeeds "uninstall" run -- --uninstall
check "uninstall: service file removed" test ! -e "$unit"
check "uninstall: service stopped" grep -qE '^(systemctl --user disable|launchctl bootout)' "$T/calls"
check "uninstall: link removed" test ! -L "$BIN/kinhin"
check "uninstall: versions removed" test ! -e "$DATA/versions" -a ! -L "$DATA/current"
check "uninstall: other files kept" test -f "$DATA/keep"
rm -rf "$DATA"
echo "ExecStart=\"/x/Cellar/kinhin-cli/1/bin/kinhin\" daemon" > "$unit"
succeeds "uninstall beside brew" run -- --uninstall
check "a brew daemon is left alone" test -f "$unit"
# Nor is a daemon that runs a copy in some other folder, by a full or a command line only uninstall.
echo "ExecStart=\"$T/elsewhere/kinhin.app/Contents/Resources/bin/kinhin\" daemon" > "$unit"
: > "$T/calls"
succeeds "uninstall beside a copy elsewhere" run -- --uninstall
check "a daemon elsewhere keeps its service file" test -f "$unit"
check "a daemon elsewhere is not stopped" test ! -s "$T/calls"
succeeds "uninstall --cli-only beside a copy elsewhere" run -- --uninstall --cli-only
check "cli-only: a daemon elsewhere is left alone" test -f "$unit" -a ! -s "$T/calls"
rm "$unit"

# --- The macOS app ----------------------------------------------------------
if [[ "$OS" == Darwin ]]; then
    latest 1.0.0
    succeeds "app install of the latest" run --
    check "app: installed" test -d "$APPS/kinhin.app"
    check "app: linked" installed 1.0.0
    succeeds "app upgrade from a local DMG" run -- "$T/release/download/v1.1.0/kinhin-1.1.0-arm64.dmg"
    check "app: upgraded" installed 1.1.0
    check "app: no stage left" test "$(ls -A "$APPS")" = kinhin.app

    # A copy running from a symlinked INSTALL_DIR reports its real path; it must still count as running.
    ln -s "$APPS" "$T/apps-link"
    "$APPS/kinhin.app/Contents/MacOS/kinhin" run &
    APP_PID=$!
    refused "app running behind a symlinked INSTALL_DIR" "still running" \
        run INSTALL_DIR="$T/apps-link" KINHIN_QUIT_TIMEOUT=1 -- v1.0.0 --force
    check "symlinked INSTALL_DIR: unchanged" installed 1.1.0
    kill "$APP_PID"
    wait "$APP_PID" 2>/dev/null
    APP_PID=""
    rm "$T/apps-link"

    # An app that may run the fleet itself is never asked to quit. Stand-ins hold the engine lock open.
    support="$T/home/Library/Application Support/Kinhin"
    mkdir -p "$support"
    "$APPS/kinhin.app/Contents/MacOS/kinhin" run &
    APP_PID=$!
    : > "$T/calls"
    refused "running app, no engine lock" "may be running the fleet" run -- v1.0.0
    refused "uninstall under a running app" "may be running the fleet" run -- --uninstall
    echo "$APP_PID" > "$support/daemon.lock"
    refused "running app named by the lock" "may be running the fleet" run -- v1.0.0
    sleep 60 &
    other=$!
    echo "$other" > "$support/daemon.lock"
    refused "lock nobody holds open" "may be running the fleet" run -- v1.0.0
    kill "$other" "$APP_PID"
    wait "$other" "$APP_PID" 2>/dev/null
    "$APPS/kinhin.app/Contents/MacOS/kinhin" run 9<"$support/daemon.lock" &
    APP_PID=$!
    sleep 60 9<"$support/daemon.lock" &
    other=$!
    echo "$other" > "$support/daemon.lock"
    refused "app holding the lock open" "may be running the fleet" run -- v1.0.0
    check "owning app: unchanged" installed 1.1.0
    check "owning app: never asked to quit" test ! -s "$T/calls"
    refused "--force quits it anyway" "still running" run KINHIN_QUIT_TIMEOUT=1 -- v1.0.0 --force
    check "--force: asked to quit" grep -q "^osascript" "$T/calls"
    kill "$APP_PID"
    wait "$APP_PID" 2>/dev/null

    # Another process (the daemon) holds the lock from here on, so the app may be quit.
    "$APPS/kinhin.app/Contents/MacOS/kinhin" run &
    APP_PID=$!
    refused "app that will not quit" "still running" run KINHIN_QUIT_TIMEOUT=1 -- v1.0.0
    check "running app: unchanged" installed 1.1.0
    # An osascript that really ends the app.
    printf '#!/bin/sh\nkill %s\n' "$APP_PID" > "$T/stubs/osascript"
    succeeds "quits the running app, then swaps it" run -- v1.0.0
    wait "$APP_PID" 2>/dev/null
    APP_PID=""
    check "quit: swapped" installed 1.0.0
    check "quit: reopened" grep -q "^open $APPS/kinhin.app" "$T/calls"
    kill "$other"
    wait "$other" 2>/dev/null

    mkdir -p "$T/brew/Caskroom/kinhin/1.0.0"
    ln -s "$APPS/kinhin.app" "$T/brew/Caskroom/kinhin/1.0.0/kinhin.app"
    refused "app owned by a cask" "Homebrew installed kinhin" run -- v1.1.0
    refused "uninstall of a cask app" "Homebrew installed kinhin" run -- --uninstall
    check "cask: unchanged" installed 1.0.0
    rm -rf "$T/brew/Caskroom"

    succeeds "cli-only beside the app" cli v1.1.0
    check "cli-only takes the link over" installed 1.1.0
    succeeds "uninstall --cli-only" run -- --uninstall --cli-only
    check "cli-only uninstall keeps the app" test -d "$APPS/kinhin.app" -a ! -e "$DATA/versions"
    succeeds "app reinstall" run -- v1.0.0
    succeeds "app uninstall" run -- --uninstall
    check "app uninstall" test ! -e "$APPS/kinhin.app" -a ! -L "$BIN/kinhin"
fi

# --- stamp-version.sh, on a copy of the two files it edits ------------------
mkdir -p "$T/tree/scripts" "$T/tree/Sources/KinhinKit/Core"
cp scripts/stamp-version.sh "$T/tree/scripts/"
cp Sources/KinhinKit/Core/Version.swift Sources/KinhinKit/Core/UpdateKey.swift "$T/tree/Sources/KinhinKit/Core/"
succeeds "stamp" "$T/tree/scripts/stamp-version.sh" 9.8.7-beta-10 "$PUBLIC_KEY"
check "stamp: version" grep -qF 'current = "9.8.7-beta-10"' "$T/tree/Sources/KinhinKit/Core/Version.swift"
check "stamp: key" grep -qF "publicKey = \"$PUBLIC_KEY\"" "$T/tree/Sources/KinhinKit/Core/UpdateKey.swift"
refused "stamp: bad version" "is not MAJOR" "$T/tree/scripts/stamp-version.sh" '1.0;x'
refused "stamp: bad key" "base64" "$T/tree/scripts/stamp-version.sh" 1.0.0 short

echo "install-test: $count checks, $fails failed ($OS)"
[[ "$fails" == 0 ]]
