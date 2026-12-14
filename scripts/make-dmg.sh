#!/bin/bash
# Packages the app bundle into a distributable DMG.
# Usage: scripts/make-dmg.sh
#
# With CODESIGN_IDENTITY set to a Developer ID identity the DMG is signed too;
# with NOTARY_KEY_PATH / NOTARY_KEY_ID / NOTARY_ISSUER_ID set it is also
# notarized and stapled (see scripts/notarize.sh).
set -euo pipefail

# Single source of truth: Sources/KinhinKit/Core/Version.swift. Release CI
# stamps that file from the tag, so the binaries and the bundle agree.
SOURCE_VERSION="$(sed -n 's/.*current = "\(.*\)".*/\1/p' Sources/KinhinKit/Core/Version.swift)"
if [ -z "$SOURCE_VERSION" ]; then
    echo "FATAL: could not read the version from Sources/KinhinKit/Core/Version.swift" >&2
    exit 1
fi
VERSION="${KINHIN_VERSION:-$SOURCE_VERSION}"
OUT_DIR="dist"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

# A DMG is a release-shaped artifact. Local signing (build-app.sh) has no
# Sparkle key, no hardened runtime, and no notarization, so it must never
# end up in one. Refuse it here instead of trusting the caller not to set it.
if [ -n "${KINHIN_LOCAL_SIGNING:-}" ]; then
    echo "FATAL: KINHIN_LOCAL_SIGNING is not allowed for a DMG build. Unset it (ad-hoc or Developer ID)." >&2
    exit 1
fi

./scripts/build-app.sh "$OUT_DIR"

# Stage only the app and an /Applications shortcut: packaging $OUT_DIR itself
# would also pull in any other artifact left there (CLI zip, older DMGs).
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$OUT_DIR/kinhin.app" "$STAGE/kinhin.app"
ln -s /Applications "$STAGE/Applications"

DMG="$OUT_DIR/kinhin-$VERSION-arm64.dmg"
echo "==> hdiutil create $DMG"
rm -f "$DMG"
hdiutil create \
    -volname "kinhin $VERSION" \
    -srcfolder "$STAGE" \
    -ov \
    -format UDZO \
    "$DMG"

if [ "$CODESIGN_IDENTITY" != "-" ]; then
    echo "==> codesign DMG ($CODESIGN_IDENTITY)"
    codesign --force --sign "$CODESIGN_IDENTITY" --timestamp "$DMG"
    codesign --verify --strict "$DMG"
fi

./scripts/notarize.sh "$DMG"

echo "==> DMG ready: $DMG"
echo "    Install by dragging kinhin.app to /Applications."
if [ "$CODESIGN_IDENTITY" = "-" ]; then
    echo "    Unsigned build: right-click -> Open on first launch, or:"
    echo "      xattr -cr /Applications/kinhin.app"
fi
