# shellcheck shell=bash
# Sourced by scripts/app-package.sh on Windows, in Git Bash: an MSI for the whole machine.
#
# WiX Toolset 3.14 makes it, which GitHub's Windows runners have. Its license (MS-RL) covers WiX's own files, of which none
# is in the MSI; the maintenance fee is for WiX 6 and later. Nothing is signed: there is no certificate yet.
#
# KINHIN_PACKAGE_FAILS=1 makes, with --repack, a package that fails near its end, to test that Windows takes it back.
FAILS="${KINHIN_PACKAGE_FAILS:-0}"
[[ "$FAILS" == 0 || $REPACK -eq 1 ]] || die "KINHIN_PACKAGE_FAILS is only for --repack"

build_system() {
    # Three numbers are the version; the fourth tells betas apart in the file's properties.
    local build="${VERSION##*-beta-}"
    [[ "$VERSION" == *-beta-* ]] || build=9999
    build_app windows "$build"
}

wix_folder() {
    local folder="${WIX:-}"
    [[ -n "$folder" ]] || die "WiX Toolset 3.14 is not installed (the variable WIX is not set)"
    cygpath -u "$folder/bin"
}

# The C++ libraries that both programs need, from Visual Studio. Microsoft lets an app bring them in its own folder, and
# then no other installer has to run.
runtime_folder() {
    local vswhere found
    vswhere="$(cygpath -u "${PROGRAMFILES_X86:-C:\\Program Files (x86)}")/Microsoft Visual Studio/Installer/vswhere.exe"
    [[ -x "$vswhere" ]] || die "Visual Studio is not installed"
    # Not the ones for other editions of Windows, which lie beside them.
    found="$("$vswhere" -latest -products '*' -find 'VC\Redist\MSVC\**\x64\Microsoft.VC*.CRT\vcruntime140.dll' |
        tr -d '\r' | grep -vi -e onecore -e spectre -e debug | sort -V | tail -1)"
    [[ -n "$found" ]] || die "the C++ runtime is not in Visual Studio's VC\\Redist folder"
    dirname "$(cygpath -u "$found")"
}

package_system() {
    local built="$ROOT/app/build/windows/x64/runner/Release" stage="$WORK/stage" name="kinhin-app-$VERSION-windows-x64.msi"
    local wix number runtime definitions launcher
    wix="$(wix_folder)"
    number="$(msi_version "$VERSION")"
    [[ -f "$built/kinhin_app.exe" ]] || die "the app is not built"
    step "$name"
    mkdir -p "$stage" "$WORK/obj"
    cp -R "$built/." "$stage/"
    # What the linker leaves beside the program.
    find "$stage" -type f \( -name '*.pdb' -o -name '*.lib' -o -name '*.exp' \) -delete
    cp "$(built_cli)" "$stage/kinhin.exe"
    launcher="$(built_launcher)"
    cp "$launcher" "$stage/kinhin-background.exe"
    # Tells `kinhin update` who installed it.
    echo msi >"$stage/install-method"
    runtime="$(runtime_folder)"
    cp "$runtime"/msvcp140*.dll "$runtime"/vcruntime140*.dll "$stage/"
    check_cli "$stage/kinhin.exe"
    check_app "$stage/data/app.so"
    cp "$ROOT/LICENSE" "$stage/LICENSE.txt"
    cp "$ROOT/NOTICE" "$stage/NOTICE.txt"
    write_notices "$stage/THIRD-PARTY-NOTICES.txt" "$stage/data/flutter_assets"
    node "$(cygpath -m "$ROOT/scripts/app-package/wix-files.mjs")" "$(cygpath -m "$stage")" >"$WORK/files.wxs"

    definitions=("-dMsiVersion=$number" "-dVersion=$VERSION" "-dStage=$(cygpath -w "$stage")"
        "-dIcon=$(cygpath -w "$ROOT/app/windows/runner/resources/app_icon.ico")")
    [[ "$FAILS" == 0 ]] || definitions+=(-dFailsForTest=1)
    # Git Bash would turn what looks like a path into one.
    export MSYS2_ARG_CONV_EXCL='*'
    "$wix/candle.exe" -nologo -arch x64 -wx "${definitions[@]}" -out "$(cygpath -w "$WORK/obj")\\" \
        "$(cygpath -w "$ROOT/packaging/app/windows/kinhin.wxs")" "$(cygpath -w "$WORK/files.wxs")"
    # ICE43 and ICE57 take the start menu for that of one user, and want the shortcut to depend on a value in the registry of
    # that user. This package is for all of them.
    "$wix/light.exe" -nologo -sice:ICE43 -sice:ICE57 -spdb -out "$(cygpath -w "$OUT/$name")" \
        "$(cygpath -w "$WORK/obj/kinhin.wixobj")" "$(cygpath -w "$WORK/obj/files.wixobj")"
    unset MSYS2_ARG_CONV_EXCL
    report "$name"
}
