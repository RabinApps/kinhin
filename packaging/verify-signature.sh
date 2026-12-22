#!/bin/bash
# Checks the Ed25519 signature on a release's checksums.txt before a channel republishes what it lists.
#
# Usage: packaging/verify-signature.sh <public-key> <checksums.txt>
#
# <public-key> is base64 of the 32 raw bytes (the SUPublicEDKey value); the signature is <checksums.txt>.sig, one line of
# base64. Needs OpenSSL 3 (set OPENSSL to point at it where the system one is LibreSSL).
set -euo pipefail

usage="usage: packaging/verify-signature.sh <public-key> <checksums.txt>"
KEY="${1:?$usage}"
FILE="${2:?$usage}"
OPENSSL="${OPENSSL:-openssl}"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-verify.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

# The fixed DER header of an Ed25519 public key, then the raw key.
{ printf '\060\052\060\005\006\003\053\145\160\003\041\000'; printf '%s' "$KEY" | "$OPENSSL" base64 -d -A; } > "$TMP/key.der"
[[ "$(wc -c < "$TMP/key.der")" -eq 44 ]] || { echo "error: the public key is not 32 bytes of base64" >&2; exit 1; }
tr -d '\r\n' < "$FILE.sig" | "$OPENSSL" base64 -d -A > "$TMP/signature"

"$OPENSSL" pkeyutl -verify -pubin -inkey "$TMP/key.der" -keyform DER -rawin -in "$FILE" -sigfile "$TMP/signature" \
    >/dev/null || { echo "error: the signature on $FILE does not verify" >&2; exit 1; }
echo "signature OK: $FILE"
