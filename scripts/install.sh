#!/bin/bash
# kinhin one-line installer.
#
#   curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash
#   curl -fsSL ... | bash -s -- v0.1.0                        # pin a version
#   curl -fsSL ... | bash -s -- --cli-only                    # the CLI without the app (macOS or Linux)
#   bash scripts/install.sh /path/to/kinhin-0.1.0-arm64.dmg  # offline / air-gapped
#
# What it does:
#   1. Fetches (or uses the given) release files from GitHub Releases
#   2. Verifies them: checksums.txt.sig (Ed25519, with the public key stamped into release copies; required on
#      Linux, checked on macOS when OpenSSL 3 is there) and then the sha256 in checksums.txt. A download without
#      a checksum is refused; a local DMG is checked against DMG.sha256 when present
#   3. macOS app: mounts the DMG, checks the app's code signature (release copies of this script are pinned to
#      the release's Developer ID Team ID and require Gatekeeper to accept the app), quits a running copy and
#      swaps kinhin.app in /Applications, then symlinks the bundled kinhin CLI into the bin dir
#   3. --cli-only (always on Linux): installs the binary to ~/.local/share/kinhin/versions/<v>/, points the
#      `current` symlink and the bin-dir link at it, and keeps one previous version
#   Quarantine is never stripped: a curl-fetched DMG carries none, and a browser-downloaded one is left for
#   Gatekeeper to assess. Nothing is changed when Homebrew or npm owns `kinhin`.
#
#   A running app that may be running the fleet itself (no daemon) is not quit, and nothing is changed: quitting
#   would delete its VMs and running jobs. --force quits it anyway.
#
#   bash scripts/install.sh --uninstall      # reverses everything above (add --cli-only to keep the app)
#
# Override destinations for testing / custom layouts:
#   REPO=RabinApps/kinhin INSTALL_DIR=/path BIN_DIR=/path KINHIN_DATA_DIR=/path/kinhin \
#       KINHIN_DOWNLOAD_BASE=file:///path bash scripts/install.sh ...
set -euo pipefail

REPO="${REPO:-RabinApps/kinhin}"
[[ "$REPO" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "$REPO" != *..* ]] \
    || { echo "error: REPO must look like owner/name" >&2; exit 1; }
# Stamped with the Developer ID Team ID by the release workflow. A copy that
# still carries the placeholder (run from a checkout, or a fork) cannot pin the
# signer and falls back to the checks it can make.
TEAM_ID="@TEAM_ID@"
# Stamped the same way: the base64 Ed25519 public key that signs checksums.txt.
UPDATE_PUBLIC_KEY="@UPDATE_PUBLIC_KEY@"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
DATA_DIR="${KINHIN_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/kinhin}"
DATA_DIR="${DATA_DIR%/}"
VERSION_RE='^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9]+(-[0-9]+)?)?$'

# Resolve the CLI bin dir: Homebrew on Apple Silicon first (its bin is user-
# writable), then /usr/local/bin if writable, otherwise ~/.local/bin.
default_bin_dir() {
    if [[ -d /opt/homebrew/bin && -w /opt/homebrew/bin ]]; then
        echo /opt/homebrew/bin
    elif [[ -d /usr/local/bin && -w /usr/local/bin ]]; then
        echo /usr/local/bin
    else
        echo "$HOME/.local/bin"
    fi
}
BIN_DIR="${BIN_DIR:-$(default_bin_dir)}"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-install.XXXXXX")"
MNT="$TMP_DIR/mnt"
STAGE=""
cleanup() {
    [[ -z "$STAGE" ]] || rm -rf "$STAGE"
    if [[ -d "$MNT" ]]; then hdiutil detach "$MNT" -quiet 2>/dev/null || true; fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

info() { echo "==> $*"; }
die()  { echo "error: $*" >&2; exit 1; }

need_mac() {
    [[ "$(uname -s)" == "Darwin" ]] || die "the kinhin app installs on macOS only"
    [[ "$(uname -m)" == "arm64" ]] || die "kinhin requires Apple Silicon (arm64)"
}

# --- Who owns `kinhin` ------------------------------------------------------
brew_prefixes() {
    printf '%s\n' "${HOMEBREW_PREFIX:-}" /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew | awk 'NF && !seen[$0]++'
}

resolve_path() { readlink -f "$1" 2>/dev/null || printf '%s\n' "$1"; }

brew_die() { die "Homebrew installed kinhin ($1); use 'brew upgrade' or 'brew uninstall' instead. Nothing was changed."; }
npm_die()  { die "npm installed kinhin ($1); use 'npm i -g @kinhin/cli@latest' or 'npm rm -g @kinhin/cli' instead. Nothing was changed."; }

# True when a Homebrew cask owns the app at INSTALL_DIR: brew leaves a link to it in its Caskroom.
cask_owns_app() {
    local prefix link app
    [[ -d "$INSTALL_DIR/kinhin.app" ]] || return 1
    app="$(resolve_path "$INSTALL_DIR/kinhin.app")"
    while IFS= read -r prefix; do
        for link in "$prefix"/Caskroom/kinhin/*/kinhin.app; do
            [[ -L "$link" && "$(resolve_path "$link")" == "$app" ]] && return 0
        done
    done < <(brew_prefixes)
    return 1
}

# Refuses, before anything changes, to replace a copy that Homebrew or npm manages, or a `kinhin` that is not ours.
check_ownership() {
    local cli_only="$1" link="$BIN_DIR/kinhin" target="" prefix other have_own=0
    if [[ -L "$link" || -e "$link" ]]; then
        case "$(resolve_path "$link")" in
            */Cellar/* | */Caskroom/*) brew_die "$link" ;;
            */node_modules/*) npm_die "$link" ;;
        esac
        target="$(readlink "$link" 2>/dev/null || true)"
        case "$target" in
            */kinhin.app/Contents/Resources/bin/* | */kinhin/current/kinhin | "$DATA_DIR/current/kinhin") ;;
            *) die "$link already exists and is not a kinhin link; move it aside and re-run" ;;
        esac
    fi
    if [[ "$cli_only" == 0 ]]; then
        if cask_owns_app; then brew_die "$INSTALL_DIR/kinhin.app"; fi
        [[ ! -d "$INSTALL_DIR/kinhin.app" ]] || have_own=1
    else
        [[ ! -L "$DATA_DIR/current" ]] || have_own=1
    fi
    # The cask also owns its prefix's bin link, which points into the app rather than the Caskroom.
    while IFS= read -r prefix; do
        [[ "$BIN_DIR" != "$prefix/bin" || ! -d "$prefix/Caskroom/kinhin" ]] || brew_die "$prefix/Caskroom/kinhin"
    done < <(brew_prefixes)
    # A first install must not add a second copy next to a managed one. Updating our own copy is always allowed.
    [[ "$have_own" == 0 ]] || return 0
    while IFS= read -r prefix; do
        [[ ! -d "$prefix/Caskroom/kinhin" ]] || brew_die "$prefix/Caskroom/kinhin"
        [[ ! -d "$prefix/Cellar/kinhin-cli" ]] || brew_die "$prefix/Cellar/kinhin-cli"
    done < <(brew_prefixes)
    while IFS= read -r other; do
        [[ -n "$other" ]] || continue
        case "$(resolve_path "$other")" in
            */Cellar/kinhin-cli/* | */Caskroom/kinhin/*) brew_die "$other" ;;
            # Only global installs: `npx` puts this installer's own node_modules/.bin on PATH.
            */lib/node_modules/@kinhin/* | */lib/node_modules/kinhin-cli/*) npm_die "$other" ;;
        esac
    done < <(type -aP kinhin 2>/dev/null || true)
}

# --- Downloads and verification ---------------------------------------------
# fetch <url> <file>: https with TLS 1.2+, or file:// when KINHIN_DOWNLOAD_BASE says so.
fetch() {
    case "$1" in
        https://*) curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o "$2" "$1" ;;
        file://*) curl --proto '=file' -fsS -o "$2" "$1" ;;
        *) die "refusing to download from '$1' (https:// or file:// only)" ;;
    esac
}

# The first OpenSSL that can verify Ed25519 (3 or newer; macOS ships LibreSSL, which cannot).
find_openssl() {
    local candidate
    for candidate in openssl /opt/homebrew/opt/openssl@{3,4}/bin/openssl /usr/local/opt/openssl@{3,4}/bin/openssl; do
        if [[ "$("$candidate" version 2>/dev/null || true)" =~ ^OpenSSL\ ([3-9]|[1-9][0-9])\. ]]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}

# verify_signature <checksums.txt> <checksums.txt.sig>
verify_signature() {
    local openssl
    openssl="$(find_openssl)" || return 2
    # The PEM body is the fixed Ed25519 SubjectPublicKeyInfo header followed by the 32 raw key bytes.
    printf -- '-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEA%s\n-----END PUBLIC KEY-----\n' "$UPDATE_PUBLIC_KEY" \
        > "$TMP_DIR/update-key.pem"
    "$openssl" base64 -d -A -in "$2" -out "$TMP_DIR/checksums.sig.bin" 2>/dev/null || return 1
    "$openssl" pkeyutl -verify -pubin -inkey "$TMP_DIR/update-key.pem" -rawin -in "$1" \
        -sigfile "$TMP_DIR/checksums.sig.bin" >/dev/null 2>&1
}

# Fetches the release's checksums.txt into TMP_DIR and checks its signature. Linux has no code signing to fall
# back on, so it refuses without a valid one; macOS also has the Team ID check and accepts an unsigned list.
fetch_checksums() {
    local tag="$1" sums="$TMP_DIR/checksums.txt" sig="$TMP_DIR/checksums.txt.sig" have_sig=0 stamped=0 status=0
    fetch "$BASE/download/$tag/checksums.txt" "$sums" \
        || die "no checksums.txt in release $tag; refusing to install an unverified download"
    fetch "$BASE/download/$tag/checksums.txt.sig" "$sig" 2>/dev/null && have_sig=1
    [[ "$UPDATE_PUBLIC_KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]] && stamped=1
    if [[ "$(uname -s)" == "Linux" ]]; then
        [[ "$stamped" == 1 ]] \
            || die "this copy of install.sh has no signing key; use the install.sh attached to a release"
        [[ "$have_sig" == 1 ]] || die "release $tag has no checksums.txt.sig; refusing to install an unsigned download"
        find_openssl >/dev/null || die "OpenSSL 3 or newer is needed to verify the release signature"
    fi
    if [[ "$stamped" == 1 && "$have_sig" == 1 ]]; then
        verify_signature "$sums" "$sig" || status=$?
        case "$status" in
            0) info "Signature OK" ;;
            2) ;; # no OpenSSL 3 on this Mac: the Team ID check below still applies
            *) die "checksums.txt has a bad signature — do not install this release" ;;
        esac
    fi
}

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | awk '{print $1}'
}

# verify_sha256 <file> <checksum list>
verify_sha256() {
    local file="$1" list="$2" expected
    info "Verifying sha256"
    # Exact file-name match (optional `*` binary marker), first hit only.
    expected="$(awk -v f="$(basename "$file")" '$2 == f || $2 == "*" f {print $1; exit}' "$list")"
    [[ -n "$expected" ]] || die "checksum file does not mention $(basename "$file")"
    [[ "$(sha256_of "$file")" == "$expected" ]] || die "checksum mismatch — do not install this download"
    info "Checksum OK"
}

# --- Links and processes ----------------------------------------------------
# swap_link <target> <link>: replaces the link in one rename, so it never goes missing.
swap_link() {
    local tmp
    tmp="$(dirname "$2")/.kinhin-link.$$"
    rm -f "$tmp"
    ln -s "$1" "$tmp"
    if [[ "$(uname -s)" == "Darwin" ]]; then /bin/mv -fh "$tmp" "$2"; else mv -fT "$tmp" "$2"; fi
}

path_note() {
    case ":$PATH:" in
        *":$BIN_DIR:"*) ;;
        *) echo "note: $BIN_DIR is not in your PATH — add it to use 'kinhin' in a shell" >&2 ;;
    esac
}

# Processes running the app from INSTALL_DIR (not the CLI or daemon in its Resources).
app_pids() {
    local dir="$INSTALL_DIR/kinhin.app/Contents/MacOS"
    # A process reports its path with symlinks resolved, or as it was launched; match either.
    ps -axww -o pid=,command= | awk -v p="$dir/" -v r="$(resolve_path "$dir")/" \
        '{ pid = $1; sub(/^ *[0-9]+ +/, ""); if (index($0, p) == 1 || index($0, r) == 1) print pid }'
}

# Whether quitting the app running as <pid…> could delete a fleet's VMs. It is safe only when another live process
# is seen to hold the engine lock (the daemon, `kinhin start`): the app then runs no engine. Anything unclear counts
# as unsafe.
app_may_own_engine() {
    local lock="${KINHIN_SUPPORT_DIR:-$HOME/Library/Application Support/Kinhin}/daemon.lock"
    local pids="$*" open owner holders
    # The app holding any engine lock, wherever its support folder is.
    open="$(/usr/sbin/lsof -a -p "${pids// /,}" -Fn 2>/dev/null || true)"
    ! grep -q '/daemon\.lock$' <<<"$open" || return 0
    owner="$(head -n 1 "$lock" 2>/dev/null || true)"
    [[ "$owner" =~ ^[0-9]+$ && " $pids " != *" $owner "* ]] || return 0
    holders="$(/usr/sbin/lsof -t -- "$lock" 2>/dev/null || true)"
    ! grep -qx "$owner" <<<"$holders"
}

# Refuses, before anything changes, to quit an app that may be running the fleet itself.
FORCE=0
guard_running_app() {
    local pids
    pids="$(app_pids | tr '\n' ' ')"
    [[ -n "$pids" && "$FORCE" == 0 ]] || return 0
    # shellcheck disable=SC2086 # one argument per pid
    ! app_may_own_engine $pids || die "kinhin is running and may be running the fleet itself; quitting it would \
delete its VMs and running jobs. Quit kinhin when idle, or update from the app (--force goes ahead anyway). \
Nothing was changed."
}

# Asks a running app to quit and waits. It is never killed: it may be finishing work.
APP_WAS_RUNNING=0
quit_app() {
    local waited=0
    [[ -n "$(app_pids)" ]] || return 0
    guard_running_app
    APP_WAS_RUNNING=1
    info "Quitting the running kinhin app"
    osascript -e 'on run argv' -e 'tell application (item 1 of argv) to quit' -e 'end run' \
        "$INSTALL_DIR/kinhin.app" </dev/null >/dev/null 2>&1 || true
    while [[ -n "$(app_pids)" ]]; do
        [[ "$waited" -lt "${KINHIN_QUIT_TIMEOUT:-60}" ]] \
            || die "kinhin is still running; quit it and run this again. Nothing was changed."
        sleep 1
        waited=$((waited + 1))
    done
}

# --- CLI only ----------------------------------------------------------------
# One install at a time may switch versions and prune old ones: two at once could remove the one left current. The
# kernel drops the lock when this process ends, however it ends, so a killed run leaves nothing to clean up. macOS
# has no `flock` command, so Perl takes the lock on the shell's own descriptor, handed to it as stdin.
lock_install() {
    exec 9>>"$DATA_DIR/.install.lock"
    if [[ "$(uname -s)" == "Darwin" ]]; then
        /usr/bin/perl -e 'flock(STDIN, 6) or exit 1' <&9
    else
        flock -n 9
    fi || die "another kinhin install is running; run this again when it is done. Nothing was changed."
}

# install_cli <tag>
install_cli() {
    local tag="$1" version="${1#v}" arch asset previous="" reported dir name
    case "$(uname -s)" in
        Darwin)
            need_mac
            asset="kinhin-cli-$version-arm64.zip"
            ;;
        Linux)
            case "$(uname -m)" in
                aarch64 | arm64) arch=arm64 ;;
                x86_64 | amd64) arch=x86_64 ;;
                *) die "no kinhin build for $(uname -m)" ;;
            esac
            asset="kinhin-cli-$version-linux-$arch.tar.gz"
            ;;
    esac
    [[ ! -e "$DATA_DIR/current" || -L "$DATA_DIR/current" ]] \
        || die "$DATA_DIR/current is not a symlink; move it aside and re-run"
    fetch_checksums "$tag"
    fetch "$BASE/download/$tag/$asset" "$TMP_DIR/$asset" || die "could not download $asset from release $tag"
    verify_sha256 "$TMP_DIR/$asset" "$TMP_DIR/checksums.txt"

    mkdir -p "$DATA_DIR/versions"
    STAGE="$(mktemp -d "$DATA_DIR/versions/.staging.XXXXXX")"
    case "$asset" in
        *.zip) unzip -q "$TMP_DIR/$asset" kinhin -d "$STAGE" </dev/null || die "could not unpack $asset" ;;
        *) tar -xzf "$TMP_DIR/$asset" -C "$STAGE" kinhin </dev/null || die "could not unpack $asset" ;;
    esac
    [[ -f "$STAGE/kinhin" && ! -L "$STAGE/kinhin" ]] || die "$asset has no kinhin binary at its root"
    chmod 755 "$STAGE/kinhin"

    if [[ "$(uname -s)" == "Darwin" ]]; then
        info "Checking the code signature"
        codesign --verify --strict "$STAGE/kinhin" || die "kinhin has an invalid code signature"
        if [[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]; then
            codesign --verify --strict -R="$(team_requirement)" "$STAGE/kinhin" \
                || die "kinhin is not signed by the kinhin Developer ID (team $TEAM_ID); refusing to install it"
        fi
    fi
    reported="$("$STAGE/kinhin" version </dev/null)" || {
        if [[ "$(uname -s)" == "Linux" ]]; then
            ldd "$STAGE/kinhin" 2>/dev/null | grep 'not found' >&2 || true
            die "the downloaded kinhin does not run here (on Debian or Ubuntu: apt-get install libcurl4 ca-certificates)"
        fi
        die "the downloaded kinhin does not run"
    }
    [[ "$reported" == "kinhin $version" ]] || die "$asset reports '$reported', expected 'kinhin $version'"

    lock_install
    if [[ -L "$DATA_DIR/current" ]]; then previous="$(basename "$(readlink "$DATA_DIR/current")")"; fi
    info "Installing kinhin $version to $DATA_DIR/versions/$version"
    mkdir -p "$DATA_DIR/versions/$version" "$BIN_DIR"
    mv -f "$STAGE/kinhin" "$DATA_DIR/versions/$version/kinhin"
    swap_link "versions/$version" "$DATA_DIR/current"
    info "Linking kinhin into $BIN_DIR"
    swap_link "$DATA_DIR/current/kinhin" "$BIN_DIR/kinhin"
    path_note

    # Keep this version and the one it replaced. A reinstall of the same version removes nothing.
    if [[ -n "$previous" && "$previous" != "$version" ]]; then
        for dir in "$DATA_DIR"/versions/*; do
            name="$(basename "$dir")"
            if [[ -d "$dir" && "$name" =~ $VERSION_RE && "$name" != "$version" && "$name" != "$previous" ]]; then
                rm -rf "$dir"
            fi
        done
    fi

    echo
    echo "==> Installed kinhin $tag (command line only)"
    if [[ -n "$previous" && "$previous" != "$version" ]]; then
        echo "    A running daemon still uses $previous: kinhin daemon restart"
    else
        echo "    Next steps:"
        echo "      kinhin config init    # then set accounts: + labels in the config"
        echo "      kinhin auth set       # forge token"
        if [[ "$(uname -s)" == "Linux" ]] && ! command -v docker >/dev/null 2>&1; then
            echo "      kinhin setup repair docker  # optional: jobs need Docker, and this installs it (it asks first)"
        fi
        echo "      kinhin doctor         # prerequisites + capacity check"
    fi
    echo "    To remove later: bash install.sh --uninstall"
}

team_requirement() {
    echo "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"$TEAM_ID\""
}

# --- Uninstall ---------------------------------------------------------------
# Whether the daemon whose service file this is runs from what is being removed. A daemon running a copy somewhere
# else (another folder, a source build, Homebrew or npm) is that copy's business and is never stopped.
removes_daemon() {
    local file="$1" cli_only="$2" root
    local roots=("$DATA_DIR")
    [[ -f "$file" ]] || return 1
    [[ "$cli_only" != 0 ]] || roots+=("$INSTALL_DIR/kinhin.app" "$INSTALL_DIR/Orchard.app")
    if ! grep -qE '/(Cellar|Caskroom|node_modules)/|/opt/kinhin-cli/' "$file"; then
        for root in "${roots[@]}"; do
            # The service file names the binary with its symlinks resolved.
            grep -qF -e "$root/" -e "$(resolve_path "$root")/" "$file" && return 0
        done
    fi
    echo "note: left $file alone: its daemon runs a copy that is not being removed" >&2
    return 1
}

uninstall() {
    local cli_only="$1" label plist unit candidate legacy_id
    if [[ "$cli_only" == 0 ]]; then
        if cask_owns_app; then brew_die "$INSTALL_DIR/kinhin.app"; fi
        [[ "$(uname -s)" != "Darwin" ]] || quit_app
    fi
    # Stop the headless daemon first: its service points into what is being removed.
    if [[ "$(uname -s)" == "Darwin" ]]; then
        for label in com.kinhin.daemon com.orchard.daemon; do
            plist="$HOME/Library/LaunchAgents/$label.plist"
            if removes_daemon "$plist" "$cli_only"; then
                info "Stopping and removing the $label LaunchAgent"
                launchctl bootout "gui/$(id -u)" "$plist" 2>/dev/null || true
                rm -f "$plist"
            fi
        done
    else
        unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/kinhin.service"
        if removes_daemon "$unit" "$cli_only"; then
            info "Stopping and removing the kinhin.service systemd unit"
            systemctl --user disable --now kinhin.service 2>/dev/null || true
            rm -f "$unit"
            systemctl --user daemon-reload 2>/dev/null || true
        fi
    fi
    if [[ "$cli_only" == 0 && "$(uname -s)" == "Darwin" ]]; then
        if [[ -e "$INSTALL_DIR/kinhin.app" ]]; then
            info "Removing $INSTALL_DIR/kinhin.app"
            rm -rf "$INSTALL_DIR/kinhin.app"
        else
            info "No kinhin.app at $INSTALL_DIR (nothing to do there)"
        fi
        # Pre-rename installs lived at Orchard.app; remove it only when it really is ours.
        if [[ -e "$INSTALL_DIR/Orchard.app" ]]; then
            legacy_id="$(defaults read "$INSTALL_DIR/Orchard.app/Contents/Info" CFBundleIdentifier 2>/dev/null || true)"
            if [[ "$legacy_id" == com.RabinApps.* || "$legacy_id" == com.orchard.* || "$legacy_id" == com.kinhin.* ]]; then
                info "Removing legacy $INSTALL_DIR/Orchard.app"
                rm -rf "$INSTALL_DIR/Orchard.app"
            else
                echo "note: left $INSTALL_DIR/Orchard.app alone (bundle id '${legacy_id:-unknown}' is not kinhin's)" >&2
            fi
        fi
    fi
    if [[ -e "$DATA_DIR/versions" || -L "$DATA_DIR/current" ]]; then
        info "Removing the command line install in $DATA_DIR"
        # Only what this script made: the data dir may hold other files.
        rm -rf "$DATA_DIR/versions"
        [[ ! -L "$DATA_DIR/current" ]] || rm -f "$DATA_DIR/current"
        rm -f "$DATA_DIR/.install.lock"
        rmdir "$DATA_DIR" 2>/dev/null || true
    fi
    # Sweep every candidate bin dir; only remove kinhin links that the removals above left dangling, so a
    # foreign `kinhin`/`orchard`, or a link to another working copy, is never touched.
    for candidate in "$BIN_DIR/kinhin" \
        /opt/homebrew/bin/kinhin /usr/local/bin/kinhin "$HOME/.local/bin/kinhin" \
        /opt/homebrew/bin/orchard /usr/local/bin/orchard "$HOME/.local/bin/orchard"; do
        if [[ -L "$candidate" && ! -e "$candidate" ]]; then
            case "$(readlink "$candidate")" in
                */kinhin.app/Contents/Resources/bin/* | */Orchard.app/Contents/Resources/bin/* | \
                    */kinhin/current/kinhin | "$DATA_DIR/current/kinhin")
                    info "Removing $candidate"
                    rm -f "$candidate"
                    ;;
            esac
        fi
    done
    if [[ "$(uname -s)" == "Darwin" ]]; then
        echo "note: kept your config, logs, and Keychain token:"
        echo "      ~/Library/Application Support/Kinhin/   (remove manually if wanted)"
        echo "      a pre-rename Orchard/ support directory is migrated automatically on next launch"
        echo "      'kinhin auth clear' removes the Keychain PAT"
    else
        echo "note: kept your config, logs, and tokens"
    fi
    echo "==> kinhin uninstalled."
}

# Everything below runs inside main(), invoked on the last line: a download that is
# cut off mid-script (curl | bash) defines the function but never calls it.
main() {
local arg="" cli_only=0 remove=0 a
for a in "$@"; do
    case "$a" in
        --cli-only) cli_only=1 ;;
        --uninstall) remove=1 ;;
        --force) FORCE=1 ;;
        -*) die "unknown option: $a" ;;
        "") ;;
        *) [[ -z "$arg" ]] || die "only one version or DMG may be given"; arg="$a" ;;
    esac
done
case "$(uname -s)" in
    Darwin) ;;
    Linux) cli_only=1 ;; # there is no Linux app
    *) die "kinhin installs on macOS and Linux only" ;;
esac
[[ "$DATA_DIR" == /*/kinhin ]] || die "KINHIN_DATA_DIR must be an absolute path ending in /kinhin"

if [[ "$remove" == 1 ]]; then
    # A Linux uninstall removes the whole CLI layout; `cli_only` there only skips the app.
    [[ "$(uname -s)" == "Darwin" ]] || cli_only=0
    uninstall "$cli_only"
    exit 0
fi

# ---------------------------------------------------------------------------
# Locate the release: local DMG argument, pinned version, or latest release
# ---------------------------------------------------------------------------
BASE="${KINHIN_DOWNLOAD_BASE:-https://github.com/$REPO/releases}"
BASE="${BASE%/}"
DMG=""
TAG=""
if [[ -n "$arg" && "$arg" != v* ]]; then
    [[ "$cli_only" == 0 ]] || die "a local file cannot be combined with a command line only install"
    [[ -f "$arg" ]] || die "not a file: $arg"
    DMG="$arg"
    info "Using local DMG: $DMG"
else
    [[ "$cli_only" == 1 ]] || need_mac
    command -v curl >/dev/null 2>&1 || die "curl is needed to download the release (Debian or Ubuntu: apt-get install curl)"
fi
check_ownership "$cli_only"
# Asked again right before the swap; asked here so nothing is downloaded first.
[[ "$cli_only" == 1 || "$(uname -s)" != "Darwin" ]] || guard_running_app
if [[ -z "$DMG" ]]; then
    if [[ -n "$arg" || -n "${KINHIN_VERSION:-}" ]]; then
        TAG="${arg:-$KINHIN_VERSION}"
        [[ "$TAG" == v* ]] || TAG="v$TAG"
    else
        info "Looking up the latest release"
        # The latest release's file names carry its version.
        fetch "$BASE/latest/download/checksums.txt" "$TMP_DIR/latest.txt" \
            || die "could not read the latest release at $BASE (pin one: install.sh v0.1.0)"
        TAG="$(awk '{ sub(/^\*/, "", $2); print $2 }' "$TMP_DIR/latest.txt" \
            | sed -n 's/^kinhin-\([0-9].*\)-arm64\.dmg$/v\1/p' | head -n1)"
        [[ -n "$TAG" ]] || die "the latest release's checksums.txt names no kinhin version"
    fi
    [[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9]+(-[0-9]+)?)?$ ]] || die "unexpected release tag: $TAG"
    info "Fetching kinhin $TAG"
    if [[ "$cli_only" == 1 ]]; then
        install_cli "$TAG"
        exit 0
    fi
    DMG_NAME="kinhin-${TAG#v}-arm64.dmg"
    fetch_checksums "$TAG"
    fetch "$BASE/download/$TAG/$DMG_NAME" "$TMP_DIR/$DMG_NAME" || die "could not download $DMG_NAME"
    DMG="$TMP_DIR/$DMG_NAME"
fi

# ---------------------------------------------------------------------------
# Verify checksum when one is available (release checksums.txt or local .sha256)
# ---------------------------------------------------------------------------
if [[ -n "$TAG" ]]; then
    verify_sha256 "$DMG" "$TMP_DIR/checksums.txt"
elif [[ -f "$DMG.sha256" ]]; then
    verify_sha256 "$DMG" "$DMG.sha256"
else
    echo "warning: no $(basename "$DMG").sha256 next to the local DMG; its integrity is not checked" >&2
fi

# ---------------------------------------------------------------------------
# Install
# ---------------------------------------------------------------------------
need_mac
mkdir -p "$MNT"
info "Mounting DMG"
# </dev/null: a piped (curl | bash) script must never be read by hdiutil's licence prompt.
hdiutil attach -nobrowse -readonly -quiet -mountpoint "$MNT" "$DMG" </dev/null \
    || die "could not mount the DMG"
[[ -d "$MNT/kinhin.app" ]] || die "kinhin.app not found in the DMG"

info "Checking the code signature"
codesign --verify --deep --strict "$MNT/kinhin.app" || die "kinhin.app has an invalid code signature"
if [[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]; then
    # Release copy: the app must be signed by our Developer ID (not just by anyone
    # with a matching checksum), and Gatekeeper must accept it.
    codesign --verify --strict -R="$(team_requirement)" "$MNT/kinhin.app" \
        || die "kinhin.app is not signed by the kinhin Developer ID (team $TEAM_ID); refusing to install it"
    spctl -a -t exec "$MNT/kinhin.app" 2>/dev/null \
        || die "Gatekeeper rejects kinhin.app (not notarized or revoked); refusing to install it"
else
    spctl -a -t exec "$MNT/kinhin.app" 2>/dev/null \
        || echo "note: Gatekeeper does not accept this build (ad-hoc or unnotarized, e.g. a fork); the signer is not pinned" >&2
fi

info "Copying kinhin.app to $INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
# Copy beside the destination first, then swap: a failed copy never leaves the
# machine without an app.
STAGE="$(mktemp -d "$INSTALL_DIR/.kinhin-install.XXXXXX")"
ditto "$MNT/kinhin.app" "$STAGE/kinhin.app"
quit_app
rm -rf "$INSTALL_DIR/kinhin.app"
mv "$STAGE/kinhin.app" "$INSTALL_DIR/kinhin.app"
rm -rf "$STAGE"
STAGE=""

info "Linking kinhin CLI into $BIN_DIR"
mkdir -p "$BIN_DIR"
swap_link "$INSTALL_DIR/kinhin.app/Contents/Resources/bin/kinhin" "$BIN_DIR/kinhin"
path_note
if [[ "$APP_WAS_RUNNING" == 1 ]]; then
    open "$INSTALL_DIR/kinhin.app" || echo "note: open kinhin.app again to get the menu bar app back" >&2
fi

"$BIN_DIR/kinhin" version || echo "note: '$BIN_DIR/kinhin version' failed — check the install"

echo
echo "==> Installed kinhin${TAG:+ $TAG} to $INSTALL_DIR/kinhin.app"
echo "    Next steps:"
echo "      kinhin config init    # then set accounts: + labels in the config"
echo "      kinhin auth set       # GitHub PAT (stored in Keychain)"
echo "      kinhin doctor         # prerequisites + capacity check"
echo "      kinhin image prepare  # once; downloads the macOS base image"
echo "      kinhin start          # or: kinhin daemon install"
echo "    To remove later: bash scripts/install.sh --uninstall"
}

main "$@"
