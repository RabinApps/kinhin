#!/bin/bash
# Builds the kinhin menu bar app bundle from the Swift package.
# Usage: scripts/build-app.sh [output-dir]
set -euo pipefail

# Single source of truth: Sources/KinhinKit/Core/Version.swift. Release CI
# stamps that file from the tag, so the binaries and the bundle agree.
SOURCE_VERSION="$(sed -n 's/.*current = "\(.*\)".*/\1/p' Sources/KinhinKit/Core/Version.swift)"
if [ -z "$SOURCE_VERSION" ]; then
    echo "FATAL: could not read the version from Sources/KinhinKit/Core/Version.swift" >&2
    exit 1
fi
VERSION="${KINHIN_VERSION:-$SOURCE_VERSION}"
# Info.plist versions must be numeric; a "-beta-N" suffix lives only in Version.swift and the tag.
SHORT_VERSION="${VERSION%%-*}"
# Sparkle compares CFBundleVersion; the mapping lives in one place, shared with the appcast.
source "$(dirname "$0")/bundle-version.sh"
BUNDLE_VERSION="$(bundle_version "$VERSION")"
OUT_DIR="${1:-dist}"
APP="$OUT_DIR/kinhin.app"
CONFIGURATION="${CONFIGURATION:-release}" # lowercase: debug|release
BUNDLE_ID="${KINHIN_BUNDLE_ID:-com.RabinApps.kinhin}"
# Signing identity (see `security find-identity -v -p codesigning`). "-" is an
# ad-hoc signature (CI, forks); set e.g. CODESIGN_IDENTITY="Developer ID
# Application: Your Name (TEAMID)" for a signed build. Siri/Shortcuts index
# App Intents most reliably for apps signed with a real identity.
# KINHIN_LOCAL_SIGNING=1 signs with the self-signed local certificate from
# scripts/local-signing-setup.sh: a stable code identity across rebuilds, so
# the Keychain Always Allow answer survives. Dev-only: no Sparkle key, no
# hardened runtime, no timestamp. Only the exact value 1 enables it, so a
# stray KINHIN_LOCAL_SIGNING=0 in the environment stays ad-hoc.
source "$(dirname "$0")/local-signing.sh"
LOCAL_SIGNING_ID=""
if [ -n "${KINHIN_LOCAL_SIGNING:-}" ] && [ "$KINHIN_LOCAL_SIGNING" != "1" ]; then
    echo "FATAL: KINHIN_LOCAL_SIGNING must be 1 (or unset)." >&2
    exit 1
fi
if [ "${KINHIN_LOCAL_SIGNING:-}" = "1" ]; then
    LOCAL_SIGNING_ID="$(local_signing_id)"
    if [ -z "$LOCAL_SIGNING_ID" ]; then
        echo "FATAL: local signing identity '$LOCAL_SIGNING_NAME' not found. Run scripts/local-signing-setup.sh first." >&2
        exit 1
    fi
fi
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
if [ -n "$LOCAL_SIGNING_ID" ] && [ "$CODESIGN_IDENTITY" != "-" ]; then
    echo "FATAL: set only one of KINHIN_LOCAL_SIGNING and CODESIGN_IDENTITY." >&2
    exit 1
fi
# Sparkle (self-updater): where the appcast lives and the EdDSA public key that
# signs each update (`generate_keys` in Sparkle's tools prints it; the private
# half stays in the release secret). A Developer ID build without a key would
# ship an updater that can never install anything, so it fails here instead.
# A local-signing build is not a release and has no updater key; that is fine,
# and it is also why Sparkle will not install a release update over it.
SPARKLE_FEED_URL="${KINHIN_APPCAST_URL:-https://kinhin.dev/appcast.xml}"
SPARKLE_PUBLIC_KEY="${KINHIN_SPARKLE_PUBLIC_KEY:-}"
if [ -z "$LOCAL_SIGNING_ID" ] && [ "$CODESIGN_IDENTITY" != "-" ] && [ -z "$SPARKLE_PUBLIC_KEY" ]; then
    echo "FATAL: KINHIN_SPARKLE_PUBLIC_KEY is required for a signed build (the updater verifies updates against it)" >&2
    exit 1
fi

# Build the shipped products explicitly: the test-support target is testable-only
# and does not compile in release.
echo "==> swift build -c $CONFIGURATION"
swift build --build-system swiftbuild -c "$CONFIGURATION" --product kinhin-app
swift build --build-system swiftbuild -c "$CONFIGURATION" --product kinhin

BIN_DIR="$(swift build --build-system swiftbuild -c "$CONFIGURATION" --show-bin-path --product kinhin-app)"
# Assemble from scratch — never patch over a previous bundle (stale binaries).
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources/bin"

echo "==> assembling $APP"
# Chain of custody: hash every binary before and after copying so a stale
# artifact can never sneak into the bundle (this class of bug once shipped an
# old CLI in the DMG and made the app's buttons appear broken).
cp "$BIN_DIR/kinhin-app" "$APP/Contents/MacOS/kinhin"
# The CLI lives at Resources/bin/kinhin — a different directory from MacOS/,
# so it never collides with the bundle executable on case-insensitive APFS
# (the pre-rename bundle relied on 'Orchard' vs 'orchard' casing to avoid this).
cp "$BIN_DIR/kinhin" "$APP/Contents/Resources/bin/kinhin"

app_src_hash="$(shasum -a 256 "$BIN_DIR/kinhin-app" | awk '{print $1}')"
app_dst_hash="$(shasum -a 256 "$APP/Contents/MacOS/kinhin" | awk '{print $1}')"
cli_src_hash="$(shasum -a 256 "$BIN_DIR/kinhin" | awk '{print $1}')"
cli_dst_hash="$(shasum -a 256 "$APP/Contents/Resources/bin/kinhin" | awk '{print $1}')"
if [ "$app_src_hash" != "$app_dst_hash" ] || [ "$cli_src_hash" != "$cli_dst_hash" ]; then
    echo "FATAL: bundle binaries do not match build products" >&2
    echo "  kinhin-app: $app_src_hash vs $app_dst_hash" >&2
    echo "  kinhin:     $cli_src_hash vs $cli_dst_hash" >&2
    exit 1
fi
echo "==> hashes verified: kinhin-app $app_src_hash / kinhin $cli_src_hash"

# Sparkle (the self-updater) is a framework the app loads from Contents/Frameworks. SwiftPM builds it
# next to the products; the binary's rpath must reach it from there.
SPARKLE_SRC="$BIN_DIR/Sparkle.framework"
if [ ! -d "$SPARKLE_SRC" ]; then
    echo "FATAL: $SPARKLE_SRC missing — did the kinhin-app build link Sparkle?" >&2
    exit 1
fi
mkdir -p "$APP/Contents/Frameworks"
cp -R "$SPARKLE_SRC" "$APP/Contents/Frameworks/"
if ! otool -l "$APP/Contents/MacOS/kinhin" | grep -q '@executable_path/../Frameworks'; then
    # Added after the hash check above on purpose: it edits the copied binary, not the build product.
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/kinhin"
fi

# SwiftPM resource bundle (forge icons). ForgeIcon looks for it in
# Contents/Resources; without it the app falls back to a generic symbol.
RESOURCE_BUNDLE="kinhin_kinhin-app.bundle"
if [ ! -d "$BIN_DIR/$RESOURCE_BUNDLE/Contents/Resources/ForgeIcons" ]; then
    echo "FATAL: $BIN_DIR/$RESOURCE_BUNDLE/Contents/Resources/ForgeIcons missing — did the kinhin-app build copy its resources?" >&2
    exit 1
fi
cp -R "$BIN_DIR/$RESOURCE_BUNDLE" "$APP/Contents/Resources/$RESOURCE_BUNDLE"

# App icon (generated by scripts/make-icons.swift, committed).
ICON_SRC="assets/brand/AppIcon.icns"
if [ ! -f "$ICON_SRC" ]; then
    echo "FATAL: $ICON_SRC missing — run swift scripts/make-icons.swift" >&2
    exit 1
fi
cp "$ICON_SRC" "$APP/Contents/Resources/AppIcon.icns"

# String Catalog: SwiftPM compiles Localizable.xcstrings into <lang>.lproj folders inside that resource
# bundle. SwiftUI and AppKit resolve user-facing strings through Bundle.main, so hoist the folders into
# the app's own Resources (the nested copy above stays for code that looks the bundle up by hand).
LPROJS=()
for lproj in "$BIN_DIR/$RESOURCE_BUNDLE"/Contents/Resources/*.lproj; do
    [ -d "$lproj" ] && LPROJS+=("$lproj")
done
if [ ${#LPROJS[@]} -eq 0 ]; then
    echo "FATAL: no *.lproj in $BIN_DIR/$RESOURCE_BUNDLE/Contents/Resources — was Localizable.xcstrings compiled into the resource bundle?" >&2
    exit 1
fi
LOCALIZATIONS_PLIST=""
for lproj in "${LPROJS[@]}"; do
    cp -R "$lproj" "$APP/Contents/Resources/"
    lang="$(basename "$lproj" .lproj)"
    [ "$lang" = "en" ] || LOCALIZATIONS_PLIST+="        <string>$lang</string>"$'\n'
done
echo "==> localizations: $(for l in "${LPROJS[@]}"; do basename "$l" .lproj; done | tr '\n' ' ')"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
$LOCALIZATIONS_PLIST    </array>
    <key>CFBundleName</key>
    <string>kinhin</string>
    <key>CFBundleDisplayName</key>
    <string>kinhin</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>
    <string>$BUNDLE_VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$SHORT_VERSION</string>
    <key>SUFeedURL</key>
    <string>$SPARKLE_FEED_URL</string>
    <key>SUPublicEDKey</key>
    <string>$SPARKLE_PUBLIC_KEY</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>
    <key>SUScheduledCheckInterval</key>
    <integer>86400</integer>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleExecutable</key>
    <string>kinhin</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>kinhin connects to the virtual machines it starts on this Mac to register them as CI runners.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <!-- A self-hosted Kinhin Relay on this Mac (http://localhost:3000) is plain http; everything else stays https. -->
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Rabin Apps, LLC — Apache License 2.0</string>
</dict>
</plist>
PLIST

# App Intents (Siri / Shortcuts / Spotlight): SwiftPM does not run Xcode's
# metadata step, so generate Metadata.appintents from the compiler's
# const-values output and put it in the bundle's Resources.
echo "==> generating App Intents metadata"
BUILD_ROOT="$(dirname "$(dirname "$BIN_DIR")")"
META_TMP="$(mktemp -d)"
trap 'rm -rf "$META_TMP"' EXIT
find "$BUILD_ROOT" -path "*kinhin-app*" -name '*.swiftconstvalues' > "$META_TMP/constvalues.txt"
find Sources/kinhin-app -name '*.swift' | sed "s|^|$PWD/|" > "$META_TMP/sources.txt"
if [ ! -s "$META_TMP/constvalues.txt" ]; then
    echo "FATAL: no .swiftconstvalues found under $BUILD_ROOT; App Intents metadata cannot be generated" >&2
    exit 1
fi
xcrun appintentsmetadataprocessor \
    --output "$APP/Contents/Resources" \
    --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" \
    --module-name kinhin_app \
    --sdk-root "$(xcrun --show-sdk-path)" \
    --xcode-version "$(xcodebuild -version | awk '/Build version/ {print $3}')" \
    --platform-family macOS \
    --deployment-target 15.0 \
    --target-triple arm64-apple-macos15.0 \
    --source-file-list "$META_TMP/sources.txt" \
    --swift-const-vals-list "$META_TMP/constvalues.txt"

# Sign inside-out (nested CLI first, then the bundle). A Developer ID
# identity gets the hardened runtime + secure timestamp that notarization
# requires. A local identity gets neither: it is only for this Mac, and the
# timestamp needs network access. The CLI gets a fixed identifier too, so its
# designated requirement (identifier + certificate) stays the same across
# rebuilds; ad-hoc gives it a content-hash requirement instead.
CLI_ID_ARGS=()
if [ -n "$LOCAL_SIGNING_ID" ]; then
    SIGN_ARGS=(--force --sign "$LOCAL_SIGNING_ID")
    echo "==> codesign (local: $LOCAL_SIGNING_NAME)"
    CLI_ID_ARGS=(--identifier com.RabinApps.kinhin.cli)
else
    SIGN_ARGS=(--force --sign "$CODESIGN_IDENTITY")
    if [ "$CODESIGN_IDENTITY" != "-" ]; then
        SIGN_ARGS+=(--options runtime --timestamp)
    fi
    echo "==> codesign ($CODESIGN_IDENTITY)"
    # Spelled out: Keychain access follows the identifier, so every release copy of the CLI must carry the same one.
    CLI_ID_ARGS=(--identifier kinhin)
fi
# The guarded form: macOS bash 3.2 fails on an empty array under `set -u`.
codesign "${SIGN_ARGS[@]}" ${CLI_ID_ARGS[@]+"${CLI_ID_ARGS[@]}"} "$APP/Contents/Resources/bin/kinhin"
# Sparkle's helpers (XPC services, Updater.app, the Autoupdate tool) and then the framework itself.
SPARKLE_VERSIONED="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for helper in "$SPARKLE_VERSIONED"/XPCServices/*.xpc "$SPARKLE_VERSIONED/Updater.app" "$SPARKLE_VERSIONED/Autoupdate"; do
    [ -e "$helper" ] && codesign "${SIGN_ARGS[@]}" "$helper"
done
codesign "${SIGN_ARGS[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
codesign "${SIGN_ARGS[@]}" --identifier "$BUNDLE_ID" "$APP"
codesign --verify --deep --strict "$APP"

echo "==> app bundle ready: $APP"
if [ -n "$LOCAL_SIGNING_ID" ]; then
    echo "note: locally signed build (stable identity). Approve it once with" >&2
    echo "      'kinhin auth repair' (CLI) and Diagnostics > Restore Keychain" >&2
    echo "      access (app), then later rebuilds need no new prompt." >&2
    echo "      Not notarized: clear Gatekeeper with xattr -cr if needed." >&2
elif [ "$CODESIGN_IDENTITY" = "-" ]; then
    echo "note: ad-hoc signed build. After you replace the installed app, run" >&2
    echo "      'kinhin auth repair' in Terminal.app and click Always Allow, or the" >&2
    echo "      daemon cannot read the Keychain token saved by the previous build." >&2
    echo "      Approve the app binary too: Diagnostics > Restore Keychain access." >&2
fi
