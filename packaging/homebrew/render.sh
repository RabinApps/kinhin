#!/bin/bash
# Renders the tap's cask and formula for one release.
#
# Usage: packaging/homebrew/render.sh <version> <checksums.txt> <out-dir>
#
# Writes <out-dir>/Casks/kinhin.rb and <out-dir>/Formula/kinhin-cli.rb, with each sha256 taken from checksums.txt, and
# <out-dir>/README.md, the tap's front page.
set -euo pipefail

usage="usage: packaging/homebrew/render.sh <version> <checksums.txt> <out-dir>"
VERSION="${1:?$usage}"
CHECKSUMS="${2:?$usage}"
OUT="${3:?$usage}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || {
    echo "error: version '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]" >&2
    exit 1
}
[[ -f "$CHECKSUMS" ]] || { echo "error: no such file: $CHECKSUMS" >&2; exit 1; }
SRC="$(cd "$(dirname "$0")" && pwd)"

sha() {
    local found
    found="$(awk -v f="$1" '$2 == f || $2 == "*" f {print $1; exit}' "$CHECKSUMS")"
    [[ "$found" =~ ^[0-9a-f]{64}$ ]] || { echo "error: $CHECKSUMS has no sha256 for $1" >&2; return 1; }
    echo "$found"
}

# Assigned one at a time so that a missing entry stops the script.
dmg="$(sha "kinhin-$VERSION-arm64.dmg")"
macos="$(sha "kinhin-cli-$VERSION-arm64.zip")"
linux_arm="$(sha "kinhin-cli-$VERSION-linux-arm64.tar.gz")"
linux_intel="$(sha "kinhin-cli-$VERSION-linux-x86_64.tar.gz")"

mkdir -p "$OUT/Casks" "$OUT/Formula"
for file in Casks/kinhin.rb Formula/kinhin-cli.rb; do
    sed -e "s/@VERSION@/$VERSION/g" \
        -e "s/@SHA256_DMG@/$dmg/g" \
        -e "s/@SHA256_MACOS_ARM64@/$macos/g" \
        -e "s/@SHA256_LINUX_ARM64@/$linux_arm/g" \
        -e "s/@SHA256_LINUX_X86_64@/$linux_intel/g" \
        "$SRC/$file" > "$OUT/$file"
done
cp "$SRC/README.md" "$OUT/README.md"
echo "rendered $VERSION into $OUT"
