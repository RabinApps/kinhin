#!/bin/bash
# Assembles the publishable npm packages from one release's files.
#
# Usage: npm/build.sh <version> <dist-dir> [out-dir]
#
# <dist-dir> holds the release assets: checksums.txt, install.sh and the three CLI archives. Each is checked against
# checksums.txt first (packaging/verify-signature.sh checks the signature on that file). The packages land in <out-dir>
# (default <dist-dir>/npm), one folder each, ready for `npm publish`.
set -euo pipefail

usage="usage: npm/build.sh <version> <dist-dir> [out-dir]"
VERSION="${1:?$usage}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || {
    echo "error: version '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]" >&2
    exit 1
}
DIST="$(cd "${2:?$usage}" && pwd)"
OUT="${3:-$DIST/npm}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
SRC="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$SRC")"

die() { echo "error: $*" >&2; exit 1; }

verify() {
    local expected actual
    [[ -f "$DIST/$1" ]] || die "$DIST/$1 is missing"
    expected="$(awk -v f="$1" '$2 == f || $2 == "*" f {print $1; exit}' "$DIST/checksums.txt")"
    [[ -n "$expected" ]] || die "checksums.txt does not mention $1"
    actual="$(shasum -a 256 "$DIST/$1" | awk '{print $1}')"
    [[ "$actual" == "$expected" ]] || die "checksum mismatch for $1"
}

# Package folder and the release archive its binary comes from.
PLATFORMS=(
    "cli-darwin-arm64 kinhin-cli-$VERSION-arm64.zip"
    "cli-linux-arm64 kinhin-cli-$VERSION-linux-arm64.tar.gz"
    "cli-linux-x64 kinhin-cli-$VERSION-linux-x86_64.tar.gz"
)

[[ -f "$DIST/checksums.txt" ]] || die "$DIST/checksums.txt is missing"
verify install.sh
for entry in "${PLATFORMS[@]}"; do verify "${entry#* }"; done
# An unstamped installer cannot pin the signer or check an update's signature; it is never published.
! grep -Eq '^(TEAM_ID|UPDATE_PUBLIC_KEY)="@' "$DIST/install.sh" || die "install.sh is not stamped for a release"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-npm.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

package() {
    rm -rf "${OUT:?}/$1"
    mkdir -p "$OUT/$1"
    sed "s/@VERSION@/$VERSION/g" "$SRC/$1/package.json" > "$OUT/$1/package.json"
    cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$OUT/$1/"
}

# The README npm shows on a platform package's page: one template, with the package name and platform filled in.
platform_readme() {
    sed -e "s|@NAME@|@kinhin/$1|g" -e "s|@PLATFORM@|$2|g" "$SRC/shared/README-platform.md" > "$OUT/$1/README.md"
}

for entry in "${PLATFORMS[@]}"; do
    name="${entry% *}"
    archive="${entry#* }"
    package "$name"
    mkdir -p "$TMP/$name" "$OUT/$name/bin"
    case "$archive" in
        *.zip) unzip -q "$DIST/$archive" kinhin -d "$TMP/$name" ;;
        *) tar -xzf "$DIST/$archive" -C "$TMP/$name" ;;
    esac
    [[ -f "$TMP/$name/kinhin" && ! -L "$TMP/$name/kinhin" ]] || die "$archive has no kinhin binary at its root"
    cp "$TMP/$name/kinhin" "$OUT/$name/bin/kinhin"
    chmod 755 "$OUT/$name/bin/kinhin"
    case "$name" in
        cli-darwin-arm64) platform_readme "$name" "macOS (Apple Silicon)" ;;
        cli-linux-arm64) platform_readme "$name" "Linux (arm64)" ;;
        cli-linux-x64) platform_readme "$name" "Linux (x86_64)" ;;
    esac
done

for name in cli kinhin; do
    package "$name"
    mkdir -p "$OUT/$name/bin" "$OUT/$name/lib"
    cp "$SRC/$name"/bin/*.js "$OUT/$name/bin/"
    cp "$SRC/shared/run.js" "$OUT/$name/lib/run.js"
    cp "$SRC/$name/README.md" "$OUT/$name/README.md"
    chmod 755 "$OUT/$name"/bin/*.js
done
cp "$DIST/install.sh" "$OUT/kinhin/install.sh"

echo "npm packages for $VERSION are in $OUT"
