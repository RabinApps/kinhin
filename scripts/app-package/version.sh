# shellcheck shell=bash
# Sourced by the scripts beside it: the version of a package of the Flutter app, in the form that each system compares.
# There is one source, Sources/KinhinKit/Core/Version.swift, which a release stamps (scripts/stamp-version.sh). The app,
# the CLI beside it and the package all get their version from there.
#
#                    0.9.3-beta-2    0.9.3
#   bundle_version   0.9.3.2         0.9.3.9999   macOS (scripts/bundle-version.sh)
#   linux_version    0.9.3~beta2     0.9.3        deb and rpm: "~" sorts before the release
#   msi_version      0.9.3002        0.9.3999     Windows Installer compares only three numbers, up to 255.255.65535
source "$(dirname "${BASH_SOURCE[0]}")/../bundle-version.sh"

# The version in the Swift sources.
source_version() {
    sed -n 's/.*current = "\(.*\)".*/\1/p' "$1/Sources/KinhinKit/Core/Version.swift"
}

is_version() {
    [[ "$1" =~ ^(0|[1-9][0-9]{0,8})(\.(0|[1-9][0-9]{0,8})){2}(-beta-[1-9][0-9]{0,8})?$ ]]
}

linux_version() {
    echo "${1/-beta-/~beta}"
}

msi_version() {
    local numbers beta major minor patch
    numbers="${1%%-*}"
    beta="${1##*-beta-}"
    [[ "$1" == *-beta-* ]] || beta=999
    IFS=. read -r major minor patch <<<"$numbers"
    if ((major > 255 || minor > 255 || patch > 64 || beta > 999)) || [[ "$1" == *-beta-999 ]]; then
        echo "FATAL: Windows Installer cannot hold version $1 (at most 255.255.64, and beta 998)" >&2
        return 1
    fi
    echo "$major.$minor.$((patch * 1000 + beta))"
}
