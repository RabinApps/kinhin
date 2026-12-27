#!/bin/bash
# Builds the Linux CLI release archive, kinhin-cli-<version>-linux-<arch>.tar.gz, with the binary at its root.
#
# Usage: scripts/build-linux.sh [--arch arm64|x86_64] [--out <dir>] <version>
#
# Inside Linux with a Swift toolchain (CI runs it in a swift:6.3 container) it builds this checkout directly, for the
# machine's own architecture. Anywhere else it runs itself in that container through Docker, on a copy of the sources,
# so the checkout is never written to. The Swift standard library is linked statically and the base image is the
# oldest Ubuntu swift:6.3 is published for, so the binary needs only the system's glibc, libstdc++, libcurl and zlib.
# SQLite is linked statically too; the build installs its headers and archive when the container lacks them.
#
# Version.swift must already name <version> (scripts/stamp-version.sh).
#
#   KINHIN_LINUX_IMAGE   build image (default swift:6.3-jammy)
#   KINHIN_LINUX_CACHE   Docker volume that keeps the build directory between runs (default: none)
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "FATAL: $*" >&2; exit 1; }
usage() { echo "usage: scripts/build-linux.sh [--arch arm64|x86_64] [--out <dir>] <version>" >&2; exit 2; }

host_arch() {
    case "$(uname -m)" in
        aarch64 | arm64) echo arm64 ;;
        x86_64 | amd64) echo x86_64 ;;
        *) die "unsupported architecture $(uname -m)" ;;
    esac
}

ARCH=""
OUT="dist"
VERSION=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --arch) ARCH="${2:?}"; shift 2 ;;
        --out) OUT="${2:?}"; shift 2 ;;
        -*) usage ;;
        *) [[ -z "$VERSION" ]] || usage; VERSION="$1"; shift ;;
    esac
done
[[ -n "$VERSION" ]] || usage
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-beta-[0-9]+)?$ ]] || die "version '$VERSION' is not MAJOR.MINOR.PATCH[-beta-N]"
ARCH="${ARCH:-$(host_arch)}"
case "$ARCH" in arm64 | x86_64) ;; *) die "--arch must be arm64 or x86_64" ;; esac
grep -qF "current = \"$VERSION\"" Sources/KinhinKit/Core/Version.swift \
    || die "Version.swift does not say $VERSION; run scripts/stamp-version.sh first"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
NAME="kinhin-cli-$VERSION-linux-$ARCH.tar.gz"

if [[ "$(uname -s)" != "Linux" ]] || ! command -v swift >/dev/null 2>&1; then
    command -v docker >/dev/null 2>&1 || die "Docker is needed to build the Linux CLI from $(uname -s)"
    platform=linux/arm64
    [[ "$ARCH" == arm64 ]] || platform=linux/amd64
    cache=()
    [[ -z "${KINHIN_LINUX_CACHE:-}" ]] || cache=(-v "$KINHIN_LINUX_CACHE:/build")
    # The checkout is mounted read-only and copied: resolving Linux's dependencies may rewrite Package.resolved.
    docker run --rm --platform "$platform" \
        -v "$PWD:/checkout:ro" -v "$OUT:/out" ${cache[@]+"${cache[@]}"} \
        "${KINHIN_LINUX_IMAGE:-swift:6.3-jammy}" bash -ceu '
            mkdir -p /src /build
            cd /checkout
            # firewall is what Sources/KinhinKit/Runtimes/GuestFirewall/firewall links to.
            cp -R Package.swift Package.resolved Sources Tests Plugins firewall scripts /src/
            dangling="$(find /src -xtype l)"
            [ -z "$dangling" ] || { echo "FATAL: the copy lacks what these links point to: $dangling" >&2; exit 1; }
            KINHIN_LINUX_SCRATCH=/build /src/scripts/build-linux.sh --arch "$1" --out /out "$2"
        ' bash "$ARCH" "$VERSION"
    exit 0
fi

[[ "$ARCH" == "$(host_arch)" ]] || die "this container builds $(host_arch), not $ARCH"
scripts/ci-install-swift.sh  # libsqlite3-dev
scratch="${KINHIN_LINUX_SCRATCH:-.build}"
build=(swift build --scratch-path "$scratch" -c release --product kinhin --static-swift-stdlib)
"${build[@]}"
bin="$("${build[@]}" --show-bin-path)/kinhin"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp "$bin" "$stage/kinhin"
strip --strip-debug "$stage/kinhin"
chmod 755 "$stage/kinhin"
reported="$("$stage/kinhin" version)"
[[ "$reported" == "kinhin $VERSION" ]] || die "the binary reports '$reported', expected 'kinhin $VERSION'"
echo "==> shared libraries:"
ldd "$stage/kinhin"
if ldd "$stage/kinhin" | grep -qE 'not found|libswift|libFoundation|libsqlite3'; then
    die "the binary needs libraries a plain system does not have"
fi
tar -czf "$OUT/$NAME" --owner=0 --group=0 -C "$stage" kinhin
echo "==> $OUT/$NAME"
