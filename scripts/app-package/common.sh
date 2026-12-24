# shellcheck shell=bash
# Sourced by scripts/app-package.sh and the script of each system beside this one: what they all do. Runs under bash 3.2
# (macOS) and Git Bash (Windows). The caller has set ROOT, OUT, VERSION, REPACK and WORK.
source "$(dirname "${BASH_SOURCE[0]}")/version.sh"

die() {
    echo "FATAL: $*" >&2
    exit 1
}

step() {
    echo ""
    echo "==> package: $1"
}

# Where cargo puts what it builds.
target_folder() {
    local folder="${CARGO_TARGET_DIR:-$ROOT/target}"
    # Git Bash cannot write to C:\… in every place.
    if command -v cygpath >/dev/null 2>&1; then cygpath -u "$folder"; else echo "$folder"; fi
}

# The CLI's file name is `kinhin-rs` until the crate is renamed (docs/plans/rust-flutter/11-packaging-release.md).
built_cli() {
    local folder suffix="" name
    folder="$(target_folder)/release"
    [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* ]] && suffix=.exe
    for name in kinhin kinhin-rs; do
        if [[ -f "$folder/$name$suffix" ]]; then
            echo "$folder/$name$suffix"
            return
        fi
    done
    return 1
}

# stamp_cargo <Cargo.toml> <version>: the version of every crate of the workspace, which the CLI and the daemon report.
stamp_cargo() {
    local stamped
    stamped="$(awk -v version="$2" '
        /^\[/ { inside = ($0 == "[workspace.package]") }
        inside && /^version = "/ { print "version = \"" version "\""; next }
        { print }' "$1")"
    grep -qxF "version = \"$2\"" <<<"$stamped" || die "$1 has no version in [workspace.package] to stamp"
    printf '%s\n' "$stamped" >"$1"
}

# In a subshell, so that the two files are put back however it ends.
build_cli() (
    # shellcheck disable=SC2153 # the caller sets it
    step "CLI $VERSION (cargo build --release)"
    cd "$ROOT" || exit 1
    # The stamp below has cargo write the lock file, so whether it was up to date is checked here.
    cargo metadata --locked --format-version 1 >/dev/null
    kept="$(mktemp -d)"
    cp -p Cargo.toml Cargo.lock "$kept/"
    trap 'cp -p "$kept/Cargo.toml" "$kept/Cargo.lock" "$ROOT/"; rm -rf "$kept"' EXIT
    trap 'exit 130' INT TERM
    stamp_cargo Cargo.toml "$VERSION"
    # The names of functions are three quarters of the file, and nothing reads them.
    CARGO_PROFILE_RELEASE_STRIP=symbols cargo build --release -p kinhin-cli ${KINHIN_BUILD_JOBS:+-j "$KINHIN_BUILD_JOBS"}
)

# build_app <linux|macos|windows> <build number>
build_app() (
    step "app $VERSION (flutter build $1 --release)"
    cd "$ROOT/app" || exit 1
    flutter pub get --enforce-lockfile
    # The name must be numeric on macOS and Windows; the app shows KINHIN_VERSION.
    flutter build "$1" --release --build-name "${VERSION%%-*}" --build-number "$2" \
        "--dart-define=KINHIN_VERSION=$VERSION"
)

# check_cli <program>: that it runs, and has the version of the app. Another one hides updates from the app, or has it
# restart the daemon at every launch.
check_cli() {
    local said
    said="$("$1" --version | tr -d '\r')" || die "$1 does not run"
    if [[ $REPACK -eq 1 ]]; then
        echo "    $said, packed as $VERSION: only for a test of upgrades"
        return
    fi
    case "$said" in
        "kinhin $VERSION") ;;
        "kinhin-rs $VERSION") echo "    note: it calls itself kinhin-rs, until the crate is renamed" ;;
        *) die "$1 says '$said', not 'kinhin $VERSION'" ;;
    esac
}

# check_app <its compiled Dart code>: that this version was built, and not another one that still lies there.
check_app() {
    [[ $REPACK -eq 1 ]] || LC_ALL=C grep -qF -- "$VERSION" "$1" || die "the app that is built is not version $VERSION"
}

# write_notices <file> <flutter_assets folder>: the licenses of everything that is built in.
write_notices() {
    {
        node "$ROOT/scripts/app-package/notices.mjs" "$ROOT"
        printf '\n%s\n\n' "======== The app: Flutter, and the Dart packages that it uses ========"
        gzip -dc <"$2/NOTICES.Z"
    } >"$1"
}

# The moment that archives say their files are from, so that packing the same files twice gives the same archive.
source_date() {
    if [[ -n "${SOURCE_DATE_EPOCH:-}" ]]; then
        echo "$SOURCE_DATE_EPOCH"
    else
        git -C "$ROOT" log -1 --format=%ct
    fi
}

report() {
    step "done"
    (cd "$OUT" && ls -l "$@")
}
