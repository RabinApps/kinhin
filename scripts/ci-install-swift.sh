#!/bin/bash
# Installs Swift on a CI runner that has none: the Linux job runs directly on a kinhin fleet runner (Ubuntu 24.04,
# root), which cannot start a `container:` image. The packages and the toolchain layout follow the official
# swift:6.3-noble image (swiftlang/swift-docker), plus libsqlite3-dev, which building KinhinKit needs and that image
# lacks. Where `swift` already exists (the official images), it only installs libsqlite3-dev.
#
# Usage: scripts/ci-install-swift.sh
set -euo pipefail

SWIFT_VERSION=6.3.3
# The fingerprint of the Swift 6.x release signing key.
SIGNING_KEY=52BB7E3DE28A71BE22EC05FFEF80A866B47A981F

die() { echo "FATAL: $*" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
if command -v swift >/dev/null 2>&1; then
    if [[ ! -e /usr/include/sqlite3.h ]]; then
        apt-get update -qq
        apt-get install -y -qq libsqlite3-dev
    fi
    swift --version
    exit 0
fi

[[ "$(id -u)" == 0 ]] || die "installing Swift needs root"
. /etc/os-release
[[ "$ID $VERSION_ID" == "ubuntu 24.04" ]] || die "expected Ubuntu 24.04, got $ID $VERSION_ID"
case "$(uname -m)" in
    aarch64) suffix=-aarch64 ;;
    x86_64) suffix="" ;;
    *) die "unsupported architecture $(uname -m)" ;;
esac

apt-get update -qq
apt-get install -y -qq binutils curl git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev \
    libncurses-dev libpython3-dev libsqlite3-dev libstdc++-13-dev libxml2-dev libz3-dev openssl pkg-config \
    tzdata unzip zlib1g-dev

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"

name="swift-$SWIFT_VERSION-RELEASE-ubuntu24.04$suffix"
url="https://download.swift.org/swift-$SWIFT_VERSION-release/ubuntu2404$suffix/swift-$SWIFT_VERSION-RELEASE/$name.tar.gz"
curl -fsSL --retry 3 -o "$work/swift.tar.gz" "$url"
curl -fsSL --retry 3 -o "$work/swift.tar.gz.sig" "$url.sig"
# swift.org serves this file gzipped even when not asked to; --compressed unpacks it.
curl -fsSL --compressed --retry 3 -o "$work/keys.asc" https://swift.org/keys/all-keys.asc
gpg --batch --quiet --import "$work/keys.asc"
# The last VALIDSIG field is the primary key, so a signature by any other key in the file is refused.
# Captured first: `grep -q` on a pipe can stop reading while gpg still writes, which pipefail reports as a failure.
status="$(gpg --batch --status-fd 1 --verify "$work/swift.tar.gz.sig" "$work/swift.tar.gz")" \
    || die "the toolchain's signature does not verify"
grep -q "^\[GNUPG:\] VALIDSIG .* $SIGNING_KEY\$" <<<"$status" || die "the toolchain is not signed by $SIGNING_KEY"

tar -xzf "$work/swift.tar.gz" --directory / --strip-components=1
chmod -R o+r /usr/lib/swift
swift --version
