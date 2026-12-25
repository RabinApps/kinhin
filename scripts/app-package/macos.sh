# shellcheck shell=bash
# Sourced by scripts/app-package.sh on macOS: the app with the CLI in it, signed, in a disk image.
#
# Environment:
#   CODESIGN_IDENTITY          a Developer ID identity. Without one the signature is ad hoc, which is for tests only
#   KINHIN_SPARKLE_PUBLIC_KEY  the key that updates are signed with; a signed build without it is refused, because its
#                              updater could never install anything (as in scripts/build-app.sh)
#   KINHIN_APPCAST_URL         another feed
#   KINHIN_APP_REPLACES_SWIFT  1 gives the app the bundle id and the name of the Swift app, so that it takes its place.
#                              Off until the switch: the app is called kinhin_app then, and runs beside the Swift app
#   NOTARY_…                   as in scripts/notarize.sh; without them nothing is notarized
#
# scripts/make-dmg.sh is not used: it builds the Swift app.
IDENTITY="${CODESIGN_IDENTITY:--}"
PUBLIC_KEY="${KINHIN_SPARKLE_PUBLIC_KEY:-}"
REPLACES="${KINHIN_APP_REPLACES_SWIFT:-0}"
[[ "$REPLACES" == 0 || "$REPLACES" == 1 ]] || die "KINHIN_APP_REPLACES_SWIFT is 1, or not set"
if [[ "$IDENTITY" != - && -z "$PUBLIC_KEY" ]]; then
    die "KINHIN_SPARKLE_PUBLIC_KEY is required for a signed build (the updater verifies updates against it)"
fi
if [[ "$IDENTITY" != - && $REPACK -eq 1 ]]; then
    die "--repack is for tests, and never signed with a Developer ID"
fi
if [[ "$REPLACES" == 1 ]]; then
    APP_NAME=kinhin BUNDLE_ID=com.RabinApps.kinhin
else
    APP_NAME=kinhin_app BUNDLE_ID=com.RabinApps.kinhinApp
fi

# take_the_place <AppInfo.xcconfig>: the name and the id of the Swift app. The module keeps its name, because the
# shortcuts that people saved name it.
take_the_place() {
    local text
    text="$(sed -E -e 's/^PRODUCT_NAME = .*/PRODUCT_NAME = kinhin/' \
        -e 's/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = com.RabinApps.kinhin/' "$1")"
    grep -qx 'PRODUCT_NAME = kinhin' <<<"$text" || die "$1 has no PRODUCT_NAME"
    grep -qx 'PRODUCT_BUNDLE_IDENTIFIER = com.RabinApps.kinhin' <<<"$text" || die "$1 has no PRODUCT_BUNDLE_IDENTIFIER"
    printf '%s\n\nPRODUCT_MODULE_NAME = kinhin_app\n' "$text" >"$1"
}

# In a subshell, so that the settings are put back however it ends.
build_system() (
    settings="$ROOT/app/macos/Runner/Configs/AppInfo.xcconfig"
    if [[ "$REPLACES" == 1 ]]; then
        kept="$(mktemp)"
        cp -p "$settings" "$kept"
        trap 'cp -p "$kept" "$settings"; rm -f "$kept"' EXIT
        trap 'exit 130' INT TERM
        take_the_place "$settings"
    fi
    # Flutter hands what follows FLUTTER_XCODE_ to Xcode as a build setting.
    export FLUTTER_XCODE_KINHIN_SPARKLE_PUBLIC_KEY="$PUBLIC_KEY"
    [[ -z "${KINHIN_APPCAST_URL:-}" ]] || export FLUTTER_XCODE_KINHIN_APPCAST_URL="$KINHIN_APPCAST_URL"
    build_app macos "$(bundle_version "$VERSION")"
    swift build --package-path "$ROOT" -c release --product kinhin-macos-helper
)

# The program for what only Apple's own calls can do (docs/plans/rust-flutter/09-macos-helper.md).
built_helper() {
    local folder
    folder="$(swift build --package-path "$ROOT" -c release --show-bin-path)"
    [[ -x "$folder/kinhin-macos-helper" ]] || die "the helper is not built"
    echo "$folder/kinhin-macos-helper"
}

plist() { /usr/libexec/PlistBuddy -c "$1" "$APP/Contents/Info.plist"; }

# expect_plist <key> <value>: what Info.plist must say.
expect_plist() {
    local said
    said="$(plist "Print :$1")" || die "Info.plist has no $1"
    [[ "$said" == "$2" ]] || die "$1 is '$said', not '$2'"
}

# sign <arguments of codesign…>
sign() {
    if [[ "$IDENTITY" == - ]]; then
        codesign --force --sign - "$@"
    else
        # Notarization wants the hardened runtime and a timestamp.
        codesign --force --sign "$IDENTITY" --options runtime --timestamp "$@"
    fi
}

# From the inside out: a signature covers those of what is inside. Never --deep, which gives all of them the same options.
sign_app() {
    local each sparkle="$APP/Contents/Frameworks/Sparkle.framework"
    # The Keychain knows the CLI by this name, so every copy has the same one (scripts/build-app.sh).
    sign --identifier kinhin "$APP/Contents/Resources/bin/kinhin"
    sign --identifier kinhin-macos-helper "$APP/Contents/Resources/bin/kinhin-macos-helper"
    [[ -d "$sparkle" ]] || die "Sparkle is not in the app"
    # The one XPC service that has entitlements keeps them, as Sparkle's documentation says.
    for each in "$sparkle"/Versions/Current/XPCServices/*.xpc "$sparkle/Versions/Current/Updater.app" \
        "$sparkle/Versions/Current/Autoupdate"; do
        [[ ! -e "$each" ]] || sign --preserve-metadata=entitlements "$each"
    done
    for each in "$APP"/Contents/Frameworks/*; do
        sign "$each"
    done
    sign --identifier "$BUNDLE_ID" --entitlements "$ROOT/app/macos/Runner/Release.entitlements" "$APP"
    codesign --verify --deep --strict --verbose=2 "$APP"
}

package_system() {
    local built="$ROOT/app/build/macos/Build/Products/Release/$APP_NAME.app" name="kinhin-app-$VERSION-macos-arm64.dmg"
    local stage="$WORK/dmg"
    [[ -d "$built" ]] || die "$built is missing: the app is not built, or under its other name"
    APP="$stage/$APP_NAME.app"
    step "$APP_NAME.app"
    mkdir -p "$stage"
    ditto "$built" "$APP"
    mkdir -p "$APP/Contents/Resources/bin"
    cp "$(built_cli)" "$APP/Contents/Resources/bin/kinhin"
    local helper
    helper="$(built_helper)"
    # kinhin looks for it beside itself and nowhere else.
    cp "$helper" "$APP/Contents/Resources/bin/kinhin-macos-helper"
    chmod 755 "$APP/Contents/Resources/bin/kinhin" "$APP/Contents/Resources/bin/kinhin-macos-helper"
    # Tells `kinhin update` who installed it. It is not a program, so the signature of the app covers it.
    echo app >"$APP/Contents/Resources/bin/install-method"
    # The strip of cargo leaves a program with the signature of the linker, so it runs.
    check_cli "$APP/Contents/Resources/bin/kinhin"
    check_app "$APP/Contents/Frameworks/App.framework/App"
    cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$APP/Contents/Resources/"
    write_notices "$APP/Contents/Resources/THIRD-PARTY-NOTICES" \
        "$APP/Contents/Frameworks/App.framework/Resources/flutter_assets"
    if [[ $REPACK -eq 1 ]]; then
        plist "Set :CFBundleShortVersionString ${VERSION%%-*}"
        plist "Set :CFBundleVersion $(bundle_version "$VERSION")"
    fi
    expect_plist CFBundleIdentifier "$BUNDLE_ID"
    expect_plist CFBundleExecutable "$APP_NAME"
    expect_plist CFBundleShortVersionString "${VERSION%%-*}"
    # Sparkle compares it.
    expect_plist CFBundleVersion "$(bundle_version "$VERSION")"
    [[ "$IDENTITY" == - ]] || expect_plist SUPublicEDKey "$PUBLIC_KEY"
    local program
    for program in "$APP/Contents/MacOS/$APP_NAME" "$APP/Contents/Resources/bin/kinhin" \
        "$APP/Contents/Resources/bin/kinhin-macos-helper"; do
        lipo -archs "$program" | grep -qw arm64 || die "$program does not run on Apple silicon"
    done
    step "signature ($IDENTITY)"
    sign_app
    # Again, because the signature changed the file.
    check_cli "$APP/Contents/Resources/bin/kinhin"

    step "$name"
    ln -s /Applications "$stage/Applications"
    rm -f "$OUT/$name"
    local attempt
    for attempt in 1 2 3; do
        # "Resource busy" now and then, while the system still looks at the files that were just written.
        hdiutil create -volname "kinhin $VERSION" -srcfolder "$stage" -ov -format UDZO "$OUT/$name" && break
        [[ $attempt -lt 3 ]] || die "hdiutil made no disk image"
        sleep 10
    done
    if [[ "$IDENTITY" != - ]]; then
        codesign --force --sign "$IDENTITY" --timestamp "$OUT/$name"
        codesign --verify --strict "$OUT/$name"
    fi
    if [[ $REPACK -eq 0 ]]; then "$ROOT/scripts/notarize.sh" "$OUT/$name"; fi
    report "$name"
}
