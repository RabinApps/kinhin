#!/bin/bash
# Stamps a release's version, and the public key that signs its checksums.txt, into the Swift sources before a build.
# Works with both BSD (macOS) and GNU sed.
#
# Usage: scripts/stamp-version.sh <version> [public-key]
#   <version>     X.Y.Z or X.Y.Z-beta-N (no leading v)
#   [public-key]  base64 of the 32-byte Ed25519 key (KINHIN_SPARKLE_PUBLIC_KEY); left alone when omitted or empty
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "FATAL: $*" >&2; exit 1; }

VERSION="${1:?usage: scripts/stamp-version.sh <version> [public-key]}"
KEY="${2:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || die "version '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]"
[[ -z "$KEY" || "$KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]] || die "the public key is not the base64 of 32 bytes"

# stamp <file> <constant> <value>: replaces the string literal and checks that it landed.
stamp() {
    local file="$1" name="$2" value="$3" tmp
    [[ -f "$file" ]] || die "$file is missing"
    tmp="$(mktemp)"
    sed "s|\($name = \)\"[^\"]*\"|\1\"$value\"|" "$file" > "$tmp"
    cat "$tmp" > "$file" # keeps the file's mode
    rm -f "$tmp"
    grep -qF "$name = \"$value\"" "$file" || die "$file has no '$name = \"…\"' line to stamp"
    echo "stamped $file: $name = \"$value\""
}

stamp Sources/KinhinKit/Core/Version.swift current "$VERSION"
if [[ -n "$KEY" ]]; then
    stamp Sources/KinhinKit/Core/UpdateKey.swift publicKey "$KEY"
fi
