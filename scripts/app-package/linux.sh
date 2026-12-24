# shellcheck shell=bash
# Sourced by scripts/app-package.sh on Linux: a tar archive, a deb and an rpm from one tree of files.
#
# The app and its CLI are together in /usr/lib/kinhin, and /usr/bin/kinhin is a link to the CLI. The path never changes,
# because the unit of a user's daemon runs the CLI there (docs/plans/rust-flutter/11-packaging-release.md).
APP_ID=com.RabinApps.kinhin_app
# AppStream wants the domain in lower case.
METAINFO=com.rabinapps.kinhin_app.metainfo.xml
# shellcheck disable=SC2153 # the caller sets it
FILES="$ROOT/packaging/app/linux"

# fill <template> <file> [name value]…: replaces @NAME@ by its value.
fill() {
    local text name value before target="$2"
    text="$(cat "$1")"
    shift 2
    while [[ $# -gt 0 ]]; do
        name="@$1@" value="$2" before=""
        # Not ${text//…}, in which some versions of bash give characters of the value a meaning.
        while [[ "$text" == *"$name"* ]]; do
            before+="${text%%"$name"*}$value"
            text="${text#*"$name"}"
        done
        text="$before$text"
        shift 2
    done
    ! grep -qE '@[A-Z_]+@' <<<"$text" || die "$target still has a name to fill in"
    printf '%s\n' "$text" >"$target"
}

# The names that Debian and rpm have for this processor.
deb_arch() { case "$1" in x86_64) echo amd64 ;; aarch64) echo arm64 ;; *) die "no package for $1" ;; esac; }

# stage_app <bundle> <cli> <folder>: the app with its CLI beside it.
stage_app() {
    local library
    mkdir -p "$3"
    cp -R "$1/." "$3/"
    cp "$2" "$3/kinhin"
    # CMake leaves the folder of the build in the plugins, and whoever can write there could give the app a library.
    for library in "$3"/lib/*_plugin.so; do
        strip --strip-unneeded "$library"
        # shellcheck disable=SC2016 # the linker reads $ORIGIN, not the shell
        patchelf --set-rpath '$ORIGIN' "$library"
    done
    strip --strip-all "$3/kinhin_app" "$3/kinhin"
    find "$3" -type d -exec chmod 755 {} +
    find "$3" -type f -exec chmod 644 {} +
    chmod 755 "$3/kinhin" "$3/kinhin_app"
}

# stage_system <root> <date>: what a desktop and the shell need outside the app's folder.
stage_system() {
    local share="$1/usr/share" size
    mkdir -p "$1/usr/bin" "$share/applications" "$share/metainfo" "$share/man/man1"
    ln -s ../lib/kinhin/kinhin "$1/usr/bin/kinhin"
    cp "$FILES/$APP_ID.desktop" "$share/applications/"
    fill "$FILES/$METAINFO" "$share/metainfo/$METAINFO" \
        VERSION "$(linux_version "$VERSION")" DATE "$2"
    fill "$FILES/kinhin.1" "$share/man/man1/kinhin.1" VERSION "$VERSION"
    gzip -9n "$share/man/man1/kinhin.1"
    for size in 32 48 64 128 256 512; do
        mkdir -p "$share/icons/hicolor/${size}x$size/apps"
        cp "$ROOT/app/linux/icons/$size.png" "$share/icons/hicolor/${size}x$size/apps/$APP_ID.png"
    done
}

# with_old_names: Debian and Ubuntu renamed some libraries when 32-bit systems got a 64-bit clock. The older name is
# offered too, so that a package that was built on a new system can be installed on an old one.
with_old_names() {
    sed -E 's/(^|, )([a-z0-9.+-]+)t64( \([^)]*\))?/\1\2t64\3 | \2\3/g'
}

# deb_depends <folder>: the libraries that the programs in it need, with the oldest version that has all they call. What
# they open by name while they run is in the control file: libEGL, libGL and libGLESv2, without which the app ends.
deb_depends() {
    local scratch="$WORK/shlibs" found file
    local programs=()
    while IFS= read -r file; do programs+=("$file"); done < <(find "$1" -maxdepth 2 \( -name '*.so' -o -perm -u+x -type f \) | sort)
    mkdir -p "$scratch/debian"
    printf 'Source: kinhin\n\nPackage: kinhin\nArchitecture: any\n' >"$scratch/debian/control"
    # libapp.so is Dart's own code in a form that the tool cannot read; it needs no library.
    found="$(cd "$scratch" && dpkg-shlibdeps -O -l"$1/lib" -x"kinhin" --ignore-missing-info "${programs[@]}" 2>"$scratch/log")" || {
        cat "$scratch/log" >&2
        die "the libraries that the app needs are not known"
    }
    with_old_names <<<"${found#shlibs:Depends=}"
}

# Tells `kinhin update` who installed the CLI in the folder $1, so who can update it: $2.
say_method() {
    echo "$2" >"$1/install-method"
    chmod 644 "$1/install-method"
}

make_tar() {
    local name root="$WORK/tar"
    name="kinhin-app-$VERSION-linux-$(uname -m).tar.gz"
    step "$name"
    mkdir -p "$root"
    # Always the same name, so that a newer version takes the place of the old one.
    cp -a "$TREE/usr/lib/kinhin" "$root/kinhin"
    say_method "$root/kinhin" tar
    cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$WORK/THIRD-PARTY-NOTICES" "$root/kinhin/"
    fill "$FILES/README.txt" "$root/kinhin/README.txt" VERSION "$VERSION"
    chmod 644 "$root/kinhin/"{LICENSE,NOTICE,THIRD-PARTY-NOTICES,README.txt}
    tar -C "$root" --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$EPOCH" --format=gnu -cf - kinhin |
        gzip -9n >"$OUT/$name"
}

make_deb() {
    local arch name root="$WORK/deb" doc
    arch="$(deb_arch "$(uname -m)")"
    name="kinhin_${VERSION}_$arch.deb"
    doc="$root/usr/share/doc/kinhin"
    step "$name"
    mkdir -p "$root/DEBIAN" "$doc" "$root/usr/share/lintian/overrides"
    cp -a "$TREE/." "$root/"
    say_method "$root/usr/lib/kinhin" deb
    cp "$FILES/copyright" "$ROOT/NOTICE" "$WORK/THIRD-PARTY-NOTICES" "$doc/"
    printf 'kinhin (%s) stable; urgency=medium\n\n  * See https://github.com/RabinApps/kinhin/blob/main/CHANGELOG.md\n\n -- %s  %s\n' \
        "$(linux_version "$VERSION")" "Rabin Apps <support@rabinapps.com>" "$(LC_ALL=C date -u -d "@$EPOCH" -R)" >"$doc/changelog"
    gzip -9n "$doc/changelog" "$doc/THIRD-PARTY-NOTICES"
    cp "$FILES/lintian-overrides" "$root/usr/share/lintian/overrides/kinhin"
    fill "$FILES/control" "$root/DEBIAN/control" VERSION "$(linux_version "$VERSION")" ARCH "$arch" \
        SIZE "$(du -sk --apparent-size "$TREE" | cut -f1)" DEPENDS "$(deb_depends "$TREE/usr/lib/kinhin")"
    fill "$FILES/postrm" "$root/DEBIAN/postrm" REMOVED "$(cat "$FILES/removed.txt")"
    find "$root" -type d -exec chmod 755 {} +
    chmod 755 "$root/DEBIAN/postrm"
    chmod 644 "$root/DEBIAN/control" "$doc"/* "$root/usr/share/lintian/overrides/kinhin"
    (cd "$root" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | LC_ALL=C sort -z | xargs -0 md5sum) >"$root/DEBIAN/md5sums"
    chmod 644 "$root/DEBIAN/md5sums"
    # dpkg-deb gives files that are newer than this the same date.
    find "$root" -exec touch -h -d "@$EPOCH" {} +
    # Debian reads zstd only since 12.
    SOURCE_DATE_EPOCH="$EPOCH" dpkg-deb --root-owner-group -Zxz --build "$root" "$OUT/$name" >/dev/null
}

make_rpm() {
    local arch name root="$WORK/rpm-root" top="$WORK/rpm" built
    arch="$(uname -m)"
    name="kinhin-$VERSION.$arch.rpm"
    step "$name"
    mkdir -p "$root/usr/share/licenses/kinhin" "$top"
    cp -a "$TREE/." "$root/"
    say_method "$root/usr/lib/kinhin" rpm
    cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$WORK/THIRD-PARTY-NOTICES" "$root/usr/share/licenses/kinhin/"
    chmod 644 "$root/usr/share/licenses/kinhin/"*
    find "$root" -type d -exec chmod 755 {} +
    find "$root" -exec touch -h -d "@$EPOCH" {} +
    fill "$FILES/kinhin.spec" "$top/kinhin.spec" RPM_VERSION "$(linux_version "$VERSION")" VERSION "$VERSION" \
        TREE "$root" RPM_DATE "$(LC_ALL=C date -u -d "@$EPOCH" '+%a %b %d %Y')" REMOVED "$(cat "$FILES/removed.txt")"
    SOURCE_DATE_EPOCH="$EPOCH" rpmbuild -bb --quiet \
        --define "_topdir $top" --define "_buildhost localhost" --define "use_source_date_epoch_as_buildtime 1" \
        --define "clamp_mtime_to_source_date_epoch 1" --define "_rpmfilename built.rpm" "$top/kinhin.spec" >"$top/log" 2>&1 || {
        cat "$top/log" >&2
        die "rpmbuild failed"
    }
    built="$top/RPMS/built.rpm"
    mv "$built" "$OUT/$name"
}

build_system() {
    build_app linux 1
}

package_system() {
    local tool bundle
    for tool in dpkg-deb dpkg-shlibdeps patchelf rpmbuild; do
        command -v "$tool" >/dev/null 2>&1 || die "$tool is missing (apt install dpkg-dev patchelf rpm)"
    done
    bundle="$(find "$ROOT/app/build/linux" -path '*/release/bundle' -type d | head -1)"
    [[ -n "$bundle" ]] || die "the app is not built"
    TREE="$WORK/tree"
    EPOCH="$(source_date)"
    # The same files on every machine, whatever its umask is.
    umask 022
    stage_app "$bundle" "$(built_cli)" "$TREE/usr/lib/kinhin"
    check_cli "$TREE/usr/lib/kinhin/kinhin"
    check_app "$TREE/usr/lib/kinhin/lib/libapp.so"
    stage_system "$TREE" "$(date -u -d "@$EPOCH" +%Y-%m-%d)"
    write_notices "$WORK/THIRD-PARTY-NOTICES" "$TREE/usr/lib/kinhin/data/flutter_assets"
    make_tar
    make_deb
    make_rpm
    report "kinhin-app-$VERSION-linux-$(uname -m).tar.gz" "kinhin_${VERSION}_$(deb_arch "$(uname -m)").deb" "kinhin-$VERSION.$(uname -m).rpm"
}
