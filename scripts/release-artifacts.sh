#!/bin/bash
# The release artifacts that follow the DMG: the signed CLI zip, the Gatekeeper
# verification pass, the fixed-name DMG copy, the stamped installer, checksums.txt,
# its Ed25519 signature and the appcast.
#
# Usage: scripts/release-artifacts.sh [--no-notarize] <version>
#
# Called by scripts/release.sh (a local run from this checkout) and by
# .github/workflows/release.yml (the v* tag publish), so both paths execute
# the same code and cannot drift apart. Environment:
#   CODESIGN_IDENTITY   Developer ID identity; ad-hoc ("-") is refused here.
#   NOTARY_KEYCHAIN_PROFILE, or NOTARY_KEY_PATH / NOTARY_KEY_ID / NOTARY_ISSUER_ID
#                       notarization credentials (see scripts/notarize.sh).
#   SPARKLE_ED_PRIVATE_KEY     signs checksums.txt and the appcast, as `generate_keys -x` writes it
#   KINHIN_SPARKLE_PUBLIC_KEY  its public half, stamped into the CLI and install.sh
#   SPARKLE_TOOLS              Sparkle distribution with bin/sign_update (default: the SwiftPM artifact)
# Both keys are required: a release without checksums.txt.sig cannot be installed on Linux or by `kinhin update`.
# Expects dist/kinhin-<version>-arm64.dmg (make-dmg.sh) and both Linux archives,
# dist/kinhin-cli-<version>-linux-{arm64,x86_64}.tar.gz (build-linux.sh), to already exist.
#
# --no-notarize is for local smoke runs only: it skips notarization and every
# check that depends on it (stapler, spctl), so the output is NOT Gatekeeper-
# verified and must never be published. It also tolerates missing keys (no .sig,
# no appcast) and missing Linux archives.
set -euo pipefail
cd "$(dirname "$0")/.."

NO_NOTARIZE=0
if [ "${1:-}" = "--no-notarize" ]; then
    NO_NOTARIZE=1
    shift
fi
VERSION="${1:?usage: release-artifacts.sh [--no-notarize] <version>}"
# Same shape release.yml accepts for a tag: plain semver, optional beta suffix.
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || {
    echo "FATAL: version '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]" >&2
    exit 1
}

# Resolved like release.sh does: a resume run has no inherited env, so fall
# back to the first Developer ID identity in the keychain. Ad-hoc ("-") is
# never a release — it cannot be notarized and Gatekeeper refuses it.
# Names are resolved to the identity's SHA-1 hash: this keychain holds two
# certificates with the same "Developer ID Application: …" name, and codesign
# refuses a name as ambiguous, while the hash is unique and equally accepted.
identity_hash() {
    security find-identity -v -p codesigning |
        awk -v want="$1" -F'"' '$2 == want { sub(/^.*\) /, "", $1); gsub(/[ \t]/, "", $1); print $1; exit }'
}
if [ -z "${CODESIGN_IDENTITY:-}" ]; then
    CODESIGN_IDENTITY="$(security find-identity -v -p codesigning |
        sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
fi
if [ "$CODESIGN_IDENTITY" != "-" ] && [ -n "$CODESIGN_IDENTITY" ]; then
    resolved="$(identity_hash "$CODESIGN_IDENTITY" || true)"
    [ -n "$resolved" ] && CODESIGN_IDENTITY="$resolved"
fi
if [ -z "$CODESIGN_IDENTITY" ] || [ "$CODESIGN_IDENTITY" = "-" ]; then
    echo "FATAL: CODESIGN_IDENTITY must name a Developer ID identity (ad-hoc is never a release)" >&2
    exit 1
fi
echo "==> codesign: $CODESIGN_IDENTITY"

DMG="dist/kinhin-$VERSION-arm64.dmg"
# A leftover from another run must never be uploaded beside this release's files.
rm -f dist/appcast.xml dist/checksums.txt dist/checksums.txt.sig dist/kinhin-arm64.dmg

# Everything the later steps need is checked now: notarization below can take hours.
PUBLIC_KEY="${KINHIN_SPARKLE_PUBLIC_KEY:-}"
PRIVATE_KEY="${SPARKLE_ED_PRIVATE_KEY:-}"
SPARKLE_TOOLS="${SPARKLE_TOOLS:-$PWD/.build/artifacts/sparkle/Sparkle}"
export SPARKLE_TOOLS
if [ "$NO_NOTARIZE" = 0 ] && { [ -z "$PUBLIC_KEY" ] || [ -z "$PRIVATE_KEY" ]; }; then
    echo "FATAL: SPARKLE_ED_PRIVATE_KEY and KINHIN_SPARKLE_PUBLIC_KEY are required: checksums.txt must be signed" >&2
    exit 1
fi
LINUX_ARCHIVES=()
for arch in arm64 x86_64; do
    archive="kinhin-cli-$VERSION-linux-$arch.tar.gz"
    if [ -f "dist/$archive" ]; then
        LINUX_ARCHIVES+=("$archive")
    elif [ "$NO_NOTARIZE" = 0 ]; then
        echo "FATAL: dist/$archive missing — run scripts/build-linux.sh --arch $arch $VERSION" >&2
        exit 1
    else
        echo "WARNING: dist/$archive missing; this smoke run leaves it out" >&2
    fi
done
if [ ! -f "$DMG" ]; then
    echo "FATAL: $DMG missing — run scripts/make-dmg.sh first" >&2
    exit 1
fi
if [ "$NO_NOTARIZE" = 1 ]; then
    echo "WARNING: --no-notarize — artifacts below are signed but not notarized," >&2
    echo "         Gatekeeper checks are skipped, and nothing here may be published." >&2
fi

stage() {
    echo ""
    echo "==> $1"
}

# The CLI built here carries the public key; the source file is put back on exit.
MOUNT=""
KEY_BACKUP=""
cleanup() {
    [ -z "$MOUNT" ] || hdiutil detach "$MOUNT" -quiet || true
    if [ -n "$KEY_BACKUP" ]; then
        cat "$KEY_BACKUP" >Sources/KinhinKit/Core/UpdateKey.swift
        rm -f "$KEY_BACKUP"
    fi
}
trap cleanup EXIT
if [ -n "$PUBLIC_KEY" ]; then
    grep -qF "current = \"$VERSION\"" Sources/KinhinKit/Core/Version.swift || {
        echo "FATAL: Version.swift does not say $VERSION; run scripts/stamp-version.sh first" >&2
        exit 1
    }
    KEY_BACKUP="$(mktemp)"
    cat Sources/KinhinKit/Core/UpdateKey.swift >"$KEY_BACKUP"
    scripts/stamp-version.sh "$VERSION" "$PUBLIC_KEY"
fi

# --- 1. CLI zip -------------------------------------------------------------
# The app bundle carries the CLI at Resources/bin/kinhin; this is the zip for
# installs that only want the command.
stage "CLI zip: dist/kinhin-cli-$VERSION-arm64.zip"
ZIP="dist/kinhin-cli-$VERSION-arm64.zip"
if [ -f "$ZIP" ] && [ -f "$ZIP.notary" ]; then
    # A previous run uploaded it and is still waiting on Apple: rebuilding would
    # produce different bytes (zip embeds mtimes) and force a second submission.
    echo "    resuming the recorded submission (not rebuilding)"
else
    BIN_DIR="$(swift build --build-system swiftbuild -c release --show-bin-path --product kinhin)"
    mkdir -p dist/cli
    cp "$BIN_DIR/kinhin" dist/cli/kinhin
    codesign --force --sign "$CODESIGN_IDENTITY" --options runtime --timestamp --identifier kinhin dist/cli/kinhin
    codesign --verify --strict --verbose=2 dist/cli/kinhin
    # zip updates an existing archive in place, which would keep stale entries —
    # and its notary sidecar would otherwise describe the bytes we just replaced.
    rm -f "$ZIP" "$ZIP.notary"
    (cd dist/cli && zip ../kinhin-cli-"$VERSION"-arm64.zip kinhin)
fi
if [ "$NO_NOTARIZE" = 0 ]; then
    ./scripts/notarize.sh "$ZIP"
else
    echo "    (notarization skipped: --no-notarize)"
fi

# --- 2. Gatekeeper + version verification -----------------------------------
# Everything below runs against the mounted DMG, so what ships is what passes.
stage "verify Gatekeeper acceptance: $DMG"
if [ "$NO_NOTARIZE" = 0 ]; then
    xcrun stapler validate "$DMG"
    spctl -a -vv -t open --context context:primary-signature "$DMG"
else
    echo "    (stapler/spctl skipped: --no-notarize)"
fi
MOUNT="$(mktemp -d)"
hdiutil attach "$DMG" -mountpoint "$MOUNT" -nobrowse -quiet
codesign --verify --deep --strict --verbose=2 "$MOUNT/kinhin.app"
reported="$("$MOUNT/kinhin.app/Contents/Resources/bin/kinhin" version)"
if [ "$reported" != "kinhin $VERSION" ]; then
    echo "FATAL: bundle CLI reports '$reported', expected 'kinhin $VERSION'" >&2
    exit 1
fi
if [ "$NO_NOTARIZE" = 0 ]; then
    spctl -a -vv -t exec "$MOUNT/kinhin.app"
fi
# Pin the installer to the team that actually signed the app: without it
# install.sh falls back to "any valid signature", and the only anchor left is
# a checksum served from the same release.
TEAM_ID="$(codesign -dv --verbose=4 "$MOUNT/kinhin.app" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
hdiutil detach "$MOUNT" -quiet || true
MOUNT=""

# The website's download button needs a name that does not change with the version.
cp "$DMG" dist/kinhin-arm64.dmg

# --- 3. Stamped installer ---------------------------------------------------
stage "stage installer: dist/install.sh"
if ! [[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]; then
    echo "FATAL: could not read the Team ID from the signed app ('$TEAM_ID')" >&2
    exit 1
fi
sed "s/@TEAM_ID@/$TEAM_ID/" scripts/install.sh > dist/install.sh
if grep -q '@TEAM_ID@' dist/install.sh; then
    echo "FATAL: install.sh still carries the @TEAM_ID@ placeholder" >&2
    exit 1
fi
if ! grep -q "^TEAM_ID=\"$TEAM_ID\"" dist/install.sh; then
    echo "FATAL: Team ID was not stamped into install.sh" >&2
    exit 1
fi
echo "    TEAM_ID=$TEAM_ID"
if [ -n "$PUBLIC_KEY" ]; then
    # `|` as the delimiter: base64 has `/`. Only the assignment line is rewritten.
    sed "s|^UPDATE_PUBLIC_KEY=\"@UPDATE_PUBLIC_KEY@\"|UPDATE_PUBLIC_KEY=\"$PUBLIC_KEY\"|" dist/install.sh >dist/install.sh.tmp
    mv dist/install.sh.tmp dist/install.sh
    if ! grep -qxF "UPDATE_PUBLIC_KEY=\"$PUBLIC_KEY\"" dist/install.sh; then
        echo "FATAL: the update public key was not stamped into install.sh" >&2
        exit 1
    fi
    echo "    UPDATE_PUBLIC_KEY=$PUBLIC_KEY"
fi

# --- 4. Checksums -----------------------------------------------------------
# Pinned to this version's files: dist/ is a local workbench, and a wildcard
# would silently checksum whatever older artifacts happen to be lying around.
stage "checksums: dist/checksums.txt"
(cd dist && shasum -a 256 \
    "kinhin-$VERSION-arm64.dmg" \
    kinhin-arm64.dmg \
    "kinhin-cli-$VERSION-arm64.zip" \
    "${LINUX_ARCHIVES[@]+"${LINUX_ARCHIVES[@]}"}" \
    install.sh >checksums.txt)
cat dist/checksums.txt

# --- 5. Signature and appcast -----------------------------------------------
# install.sh and `kinhin update` verify checksums.txt.sig; the in-app updater reads dist/appcast.xml from
# kinhin.dev, which docs.yml publishes after the release.
if [ -n "$PRIVATE_KEY" ] && [ -n "$PUBLIC_KEY" ]; then
    stage "signature: dist/checksums.txt.sig"
    keydir="$(mktemp -d)"
    status=0
    (umask 077 && printf '%s' "$PRIVATE_KEY" >"$keydir/key")
    "$SPARKLE_TOOLS/bin/sign_update" -p --ed-key-file "$keydir/key" dist/checksums.txt >dist/checksums.txt.sig || status=$?
    rm -rf "$keydir"
    if [ "$status" != 0 ]; then
        rm -f dist/checksums.txt.sig
        echo "FATAL: sign_update failed" >&2
        exit 1
    fi
    # Against the public key that was stamped, so a mismatched pair cannot ship.
    cat >dist/.verify.swift <<'SWIFT'
import CryptoKit
import Foundation

let arguments = CommandLine.arguments
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: arguments[1]) ?? Data())
let message = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
let text = try String(contentsOfFile: arguments[3], encoding: .utf8)
let signature = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? Data()
exit(key.isValidSignature(signature, for: message) ? 0 : 1)
SWIFT
    swift dist/.verify.swift "$PUBLIC_KEY" dist/checksums.txt dist/checksums.txt.sig || status=$?
    rm -f dist/.verify.swift
    if [ "$status" != 0 ]; then
        rm -f dist/checksums.txt.sig
        echo "FATAL: checksums.txt.sig does not verify with KINHIN_SPARKLE_PUBLIC_KEY (mismatched key pair?)" >&2
        exit 1
    fi
    stage "appcast: dist/appcast.xml"
    scripts/appcast.sh "$VERSION" "$DMG" dist/appcast.xml
else
    echo ""
    echo "NOTE: no signing keys (smoke run): no dist/checksums.txt.sig and no dist/appcast.xml."
fi

echo ""
echo "release-artifacts: done (version $VERSION)"
