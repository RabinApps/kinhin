#!/bin/bash
# Tests what scripts/app-package.sh decides, without building anything: versions, file names, the stamp of the crates, the
# files it fills in, the notices and the source of the MSI. What a package does on a system is tested by linux-test.sh,
# macos-test.sh and windows-test.ps1 in scripts/app-package/, which need packages. Runs on all three systems.
#
#   scripts/app-package-test.sh
# shellcheck disable=SC2016 # what looks like a variable is one of WiX, or the text of a script
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

T="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-package-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT
fails=0
count=0
ok() { count=$((count + 1)); }
fail() { echo "FAIL: $1" >&2; fails=$((fails + 1)); count=$((count + 1)); }
check() { local name="$1"; shift; if "$@"; then ok; else fail "$name"; fi; }
# expect <name> <wanted> <said>
expect() { if [[ "$2" == "$3" ]]; then ok; else fail "$1: '$3' instead of '$2'"; fi; }
# refused <name> <message> <command…>
refused() {
    local name="$1" message="$2"
    shift 2
    if ("$@") >"$T/log" 2>&1; then fail "$name: expected a refusal"
    elif grep -q -- "$message" "$T/log"; then ok
    else fail "$name: expected '$message', not '$(cat "$T/log")'"; fi
}

ROOT="$PWD"
OUT="$T/out" WORK="$T/work" REPACK=0 VERSION=0.9.3
mkdir -p "$OUT" "$WORK"
source scripts/app-package/common.sh

# --- Versions ---------------------------------------------------------------
check "the version of the sources" is_version "$(source_version "$ROOT")"
for good in 0.0.1 1.20.300 0.9.3-beta-2 0.0.1-beta-10; do check "$good is a version" is_version "$good"; done
for bad in "" 1.2 v1.2.3 1.2.3.4 1.2.3-beta 1.2.3-beta-0 1.2.3-rc-1 01.2.3 "1.2.3 " '1.2.3;id'; do
    if is_version "$bad"; then fail "'$bad' is no version"; else ok; fi
done
expect "Linux, a beta" 0.9.3~beta2 "$(linux_version 0.9.3-beta-2)"
expect "Linux, a release" 0.9.3 "$(linux_version 0.9.3)"
expect "MSI, a beta" 0.9.3002 "$(msi_version 0.9.3-beta-2)"
expect "MSI, a release" 0.9.3999 "$(msi_version 0.9.3)"
expect "MSI, the most" 255.255.64999 "$(msi_version 255.255.64)"
expect "macOS, a beta" 0.9.3.2 "$(bundle_version 0.9.3-beta-2)"
for bad in 256.0.0 0.256.0 0.0.65 0.0.1-beta-999 0.0.1-beta-1000; do
    refused "MSI cannot hold $bad" "cannot hold" msi_version "$bad"
done
# Each version is newer than the one before it, for the system that compares them.
older=""
for each in 0.0.1-beta-2 0.0.1-beta-10 0.0.1 0.0.2-beta-1 0.0.2 0.1.0 1.0.0; do
    number="$(msi_version "$each")"
    if [[ -n "$older" ]]; then
        expect "MSI: $each is newer" "$number" "$(printf '%s\n' "$older" "$number" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)"
        if command -v dpkg >/dev/null 2>&1; then
            check "deb: $each is newer" dpkg --compare-versions "$(linux_version "$before")" lt "$(linux_version "$each")"
        fi
    fi
    older="$number" before="$each"
done

# --- The crates --------------------------------------------------------------
cp Cargo.toml "$T/Cargo.toml"
stamp_cargo "$T/Cargo.toml" 0.9.3-beta-2
expect "one line of Cargo.toml changes" '> version = "0.9.3-beta-2"' "$(diff Cargo.toml "$T/Cargo.toml" | grep '^>')"
printf '[package]\nversion = "1.0.0"\n' >"$T/other.toml"
refused "a Cargo.toml without a version of the workspace" "no version in" stamp_cargo "$T/other.toml" 0.9.3

# program <file> <what it says>
program() { printf '#!/bin/sh\necho "%s"\n' "$2" >"$1"; chmod +x "$1"; }
program "$T/cli" "kinhin 0.9.3"
check "a CLI of the same version" check_cli "$T/cli"
program "$T/cli" "kinhin-rs 0.9.3"
refused "a CLI of another name" "not 'kinhin 0.9.3'" check_cli "$T/cli"
program "$T/cli" "kinhin 0.0.0"
refused "a CLI of another version" "not 'kinhin 0.9.3'" check_cli "$T/cli"
REPACK=1
check "a CLI of another version, in a test package" check_cli "$T/cli" >/dev/null
REPACK=0
printf 'aot\0000.9.3\000' >"$T/aot"
check "the app of this version" check_app "$T/aot"
VERSION=0.9.4
refused "an app of another version" "is not version 0.9.4" check_app "$T/aot"
VERSION=0.9.3

# --- The command line ---------------------------------------------------------
refused "an unknown option" "usage" scripts/app-package.sh --publish
refused "an option without its value" "usage" scripts/app-package.sh --version
refused "a version that is none" "is not MAJOR.MINOR.PATCH" scripts/app-package.sh --version "1.0; id"
CARGO_TARGET_DIR="$T/empty" refused "nothing to pack" "the CLI is not built" scripts/app-package.sh --pack --out "$OUT"

# --- Names of files -----------------------------------------------------------
# Old clients read these from checksums.txt, and refuse a list in which one of them stands for another version
# (SelfUpdate.version(of:)). None of the new names may look like one.
names="$(sed -n 's/.*name="\(kinhin[^"]*\)".*/\1/p' scripts/app-package/{linux,macos,windows}.sh)"
expect "every package has a name" 5 "$(grep -c . <<<"$names")"
for name in $names; do
    case "$name" in
        kinhin-cli-* | 'kinhin-$VERSION-arm64.dmg' | kinhin-arm64.dmg | install.sh | *'$VERSION-arm64.dmg')
            fail "$name is the name of a file of today's releases" ;;
        *) ok ;;
    esac
done

# --- Linux ----------------------------------------------------------------------
source scripts/app-package/linux.sh
fill packaging/app/linux/README.txt "$T/readme" VERSION '0.9.3 & "co" \1'
check "a value is taken as it is" grep -qF 'kinhin 0.9.3 & "co" \1 for Linux' "$T/readme"
refused "a name that nobody fills in" "still has a name" fill packaging/app/linux/README.txt "$T/readme" OTHER x
expect "libraries under both names" \
    "libc6 (>= 2.35), libgtk-3-0t64 (>= 3.21.5) | libgtk-3-0 (>= 3.21.5), libxt64 | libx, zlib1g" \
    "$(with_old_names <<<"libc6 (>= 2.35), libgtk-3-0t64 (>= 3.21.5), libxt64, zlib1g")"
refused "a processor without a package" "no package for" deb_arch riscv64
fill packaging/app/linux/postrm "$T/postrm" REMOVED "$(cat packaging/app/linux/removed.txt)"
check "removing says how to remove the daemon" grep -q 'systemctl --user disable' <(sh "$T/postrm" remove)
for call in upgrade purge failed-upgrade abort-install abort-upgrade disappear; do
    expect "postrm says nothing for $call" "" "$(sh "$T/postrm" "$call")"
done
# The unit of every daemon has this path, so it can never change.
check "the desktop file opens the app where it is" grep -qx 'Exec=/usr/lib/kinhin/kinhin_app' "$FILES/$APP_ID.desktop"
check "the desktop file is named after the window" grep -q "\"$APP_ID\"" app/linux/CMakeLists.txt

# --- macOS ------------------------------------------------------------------------
refused "a signed build without Sparkle's key" "KINHIN_SPARKLE_PUBLIC_KEY is required" \
    env -u KINHIN_SPARKLE_PUBLIC_KEY CODESIGN_IDENTITY="Developer ID" ROOT="$ROOT" REPACK=0 \
    bash -c 'source scripts/app-package/common.sh; source scripts/app-package/macos.sh'
source scripts/app-package/macos.sh
expect "it runs beside the Swift app" com.RabinApps.kinhinApp "$BUNDLE_ID"
settings=app/macos/Runner/Configs/AppInfo.xcconfig
check "the project has that id" grep -qx "PRODUCT_BUNDLE_IDENTIFIER = $BUNDLE_ID" "$settings"
check "the project has that name" grep -qx "PRODUCT_NAME = $APP_NAME" "$settings"
cp "$settings" "$T/settings"
take_the_place "$T/settings"
expect "what the switch to the Swift app's place sets" \
    "PRODUCT_NAME = kinhin PRODUCT_BUNDLE_IDENTIFIER = com.RabinApps.kinhin PRODUCT_MODULE_NAME = kinhin_app" \
    "$(grep '^PRODUCT_[NBM]' "$T/settings" | tr '\n' ' ' | sed 's/ $//')"
check "the notifications have the id of the app" grep -q "appUserModelId: '$BUNDLE_ID'" app/lib/desktop/native_notifier.dart

# --- Windows ----------------------------------------------------------------------
wxs=packaging/app/windows/kinhin.wxs
check "the start menu has the id of the notifications" grep -q "System.AppUserModel.ID\" Value=\"$BUNDLE_ID\"" "$wxs"
# Every installed copy is found by it.
check "the upgrade code is the one that it always was" grep -q 'UpgradeCode="0E69C52F-E68C-4A73-8469-A212150E9E92"' "$wxs"
mkdir -p "$T/stage/data/a & b" "$T/stage/empty"
touch "$T/stage/"{kinhin.exe,kinhin-background.exe,kinhin_app.exe,flutter_windows.dll} "$T/stage/data/a & b/"'x$(y).txt'
node scripts/app-package/wix-files.mjs "$T/stage" >"$T/files.wxs"
expect "a component for each file but the programs" 2 "$(grep -c '<File ' "$T/files.wxs")"
expect "each folder with files loses what the installer set aside" 2 "$(grep -c '<RemoveFile .*Name="TBM\*.tmp" On="uninstall"' "$T/files.wxs")"
check "no component for a program" test -z "$(grep 'kinhin' "$T/files.wxs")"
for program in kinhin_app kinhin kinhin-background; do
    check "the installer has $program.exe" grep -qF "Source=\"\$(var.Stage)/$program.exe\"" "$wxs"
done
CARGO_TARGET_DIR="$T/empty" refused "an MSI without the launcher of the daemon" "kinhin-background.exe is not built" built_launcher
check "no folder without files" test -z "$(grep 'empty' "$T/files.wxs")"
check "a name with signs" grep -qF 'Source="$(var.Stage)/data/a &amp; b/x$$(y).txt"' "$T/files.wxs"
node scripts/app-package/wix-files.mjs "$T/stage" >"$T/again.wxs"
check "the same files give the same source" cmp -s "$T/files.wxs" "$T/again.wxs"

# --- Notices ----------------------------------------------------------------------
cat >"$T/notices.test.mjs" <<'JS'
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";
const { shipped, notices } = await import(pathToFileURL(process.argv[2]).href);
const crate = (name, source = "registry") => ({ id: name, name, version: "1.0.0", source, license: "MIT" });
const node = (id, ...deps) => ({ id, deps: deps.map(([pkg, kind]) => ({ pkg, dep_kinds: [{ kind }] })) });
const metadata = {
    packages: [crate("cli", null), crate("own", null), crate("b"), crate("a"), crate("builder"), crate("tester")],
    resolve: {
        nodes: [node("cli", ["own", null], ["tester", "dev"]), node("own", ["b", null], ["builder", "build"]),
            node("b", ["a", null]), node("a"), node("builder"), node("tester")],
    },
};
const crates = shipped(metadata, "cli");
assert.deepEqual(crates.map((each) => each.name), ["a", "b"]);
assert.throws(() => shipped(metadata, "gone"), /no crate is called gone/);
const same = notices(crates, () => ["the license"]);
assert.equal(same.split("the license").length, 2);
assert.match(same, /a 1\.0\.0\nb 1\.0\.0\n\nthe license/);
assert.match(notices(crates, () => []), /a 1\.0\.0: MIT\nb 1\.0\.0: MIT/);
JS
check "the notices" node "$T/notices.test.mjs" "$ROOT/scripts/app-package/notices.mjs"

if [[ $fails -gt 0 ]]; then
    echo "app package tests: $fails of $count failed" >&2
    exit 1
fi
echo "app package tests: all $count passed"
