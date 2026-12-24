#!/bin/bash
# Builds the Flutter app and the Rust CLI, and packs them for this system, with the CLI where the app looks for it. They go
# to dist/app-packages/. Nothing is published, and the Swift app stays the one that is released.
#
#   scripts/app-package.sh                    the version of Sources/KinhinKit/Core/Version.swift
#   scripts/app-package.sh --version 0.9.3    another version
#   scripts/app-package.sh --pack             only pack what the last run built
#   scripts/app-package.sh --repack 9.9.9     the same, under another version, to test an upgrade with. Never release it
#   scripts/app-package.sh --out <folder>     somewhere else
#
#   Linux      a tar archive, a deb and an rpm. Needs dpkg-dev, patchelf, rpm and what building the app needs
#   macOS      a disk image; what it signs with is in scripts/app-package/macos.sh
#   Windows    an MSI, from Git Bash. Needs WiX Toolset 3.14 and Visual Studio, as in scripts/app-package/windows.sh
#
# KINHIN_BUILD_JOBS limits the jobs of cargo. docs/plans/rust-flutter/11-packaging-release.md has the decisions, and
# scripts/app-package-test.sh the tests.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/dist/app-packages"
VERSION=""
BUILD=1
REPACK=0
usage() {
    echo "usage: $0 [--version X.Y.Z[-beta-N]] [--pack | --repack X.Y.Z[-beta-N]] [--out <folder>]" >&2
    exit 2
}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --pack) BUILD=0; shift ;;
        --version | --repack | --out)
            [[ $# -ge 2 ]] || usage
            case "$1" in
                --version) VERSION="$2" ;;
                --repack) VERSION="$2" BUILD=0 REPACK=1 ;;
                --out) OUT="$2" ;;
            esac
            shift 2
            ;;
        *) usage ;;
    esac
done

source "$ROOT/scripts/app-package/common.sh"
VERSION="${VERSION:-$(source_version "$ROOT")}"
is_version "$VERSION" || die "version '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]"
case "$(uname -s)" in
    Linux) source "$ROOT/scripts/app-package/linux.sh" ;;
    Darwin) source "$ROOT/scripts/app-package/macos.sh" ;;
    MINGW* | MSYS*) source "$ROOT/scripts/app-package/windows.sh" ;;
    *) die "no package for $(uname -s)" ;;
esac

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-package.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
trap 'exit 130' INT TERM

if [[ $BUILD -eq 1 ]]; then
    build_cli
    build_system
fi
built_cli >/dev/null || die "the CLI is not built"
package_system
