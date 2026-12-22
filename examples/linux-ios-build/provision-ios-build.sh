#!/bin/bash
# Bakes what a Linux container needs to build an Xcode project for iOS without macOS: the SweetPad CLI
# (which drives Apple's open-source Swift Build), its pinned Swift toolchain, and the Apple SDK you exported
# from your own Xcode. Experimental: see docs/ios-on-linux-builds.md for what works and what does not.
#
# Before the bake, on the Mac, export the SDK from your Xcode:
#
#   sweetpad sdk export --xcode /Applications/Xcode.app --output-file "$HOME/apple-sdk.tar.gz"
#
# The bake then needs to read that archive, and the two Linux runtimes differ:
# - Docker (`kinhin image prepare --docker`) mounts kinhin's toolchain cache at /var/kinhin-cache. Put the
#   archive and the .sha256 file the export wrote beside it in the cache's apple-sdk folder
#   (~/Library/Application Support/Kinhin/toolchain-cache/apple-sdk/) and leave SDK_URL empty.
# - Apple container (`kinhin image prepare --container`) builds without that mount. Serve the archive over
#   http(s) for the length of the bake and set SDK_URL and SDK_SHA256 below.
#
# Point a pool's `provision_script` (or `docker.provision_script`) at a copy of this file, or pass it with
# `--provision-script FILE`. It runs once, as root, in an Ubuntu 24.04 image after the runner agents install,
# and is safe to run again.
#
# The SDK and the Swift toolchain land in root's home, so jobs must run as root: keep `runners_per_vm` at 1
# for this pool. Apple's SDK agreement limits the SDK to Apple-branded computers; whether your host
# qualifies is yours to decide. kinhin runs this file as is and does not pass your shell's environment in.
set -euo pipefail

# The SweetPad CLI release to install, and the SHA-256 of its archive for each architecture (from the
# release's own .sha256 files). Change all three together.
SWEETPAD_VERSION=0.1.36
SWEETPAD_SHA256_ARM64=baae1c7ed6e4dac908d85993bc6f3688ef4bb60b5e6f7387b40e1183b9f5bc80
SWEETPAD_SHA256_X64=92e2caf0bd25923124f13232809c9193d3310bd2727ef6febfec3dc8d6ae63eb
# Where a Docker bake finds the SDK archive you exported (the toolchain cache, as the guest sees it).
SDK_ARCHIVE=/var/kinhin-cache/apple-sdk/apple-sdk.tar.gz
# For an Apple container bake: where to download the archive from, and its SHA-256 (the export writes it to
# apple-sdk.tar.gz.sha256). Both stay empty for a Docker bake.
SDK_URL=""
SDK_SHA256=""
export DEBIAN_FRONTEND=noninteractive

# Fail before anything is installed when there is no SDK to import: nothing else here is useful without it.
if [ ! -f "$SDK_ARCHIVE" ] && [ -z "$SDK_URL" ]; then
  echo "provision-ios-build.sh: no SDK archive at $SDK_ARCHIVE and SDK_URL is empty." >&2
  echo "Export it on the Mac with 'sweetpad sdk export', then see the top of this script." >&2
  exit 1
fi
if [ -n "$SDK_URL" ] && [ -z "$SDK_SHA256" ]; then
  echo "provision-ios-build.sh: SDK_URL is set, so SDK_SHA256 must be too." >&2
  exit 1
fi

case "$(uname -m)" in
  aarch64 | arm64) asset_arch=arm64 sha="$SWEETPAD_SHA256_ARM64" ;;
  x86_64 | amd64) asset_arch=x64 sha="$SWEETPAD_SHA256_X64" ;;
  *)
    echo "provision-ios-build.sh: unsupported architecture $(uname -m)." >&2
    exit 1
    ;;
esac

apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl git

# SweetPad's sandbox helper needs user namespaces, which a container does not give it. With bash as /bin/sh
# it skips the helper (SweetPad's own advice for a custom build image).
ln -sf bash /bin/sh

asset="sweetpad-cli-${SWEETPAD_VERSION}-linux-${asset_arch}.tar.gz"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl --proto-redir '=https' --tlsv1.2 -fsSL \
  "https://github.com/sweetpad-dev/sweetpad/releases/download/cli-v${SWEETPAD_VERSION}/${asset}" -o "$tmp/$asset"
printf '%s  %s\n' "$sha" "$tmp/$asset" | sha256sum -c -
mkdir "$tmp/pkg"
tar -xzf "$tmp/$asset" -C "$tmp/pkg"
# The CLI looks for its helpers in ../libexec/sweetpad beside its own binary.
install -D -m 0755 "$tmp/pkg/sweetpad" /usr/local/bin/sweetpad
rm -rf /usr/local/libexec/sweetpad
mkdir -p /usr/local/libexec
cp -R "$tmp/pkg/libexec/sweetpad" /usr/local/libexec/sweetpad

if [ ! -f "$SDK_ARCHIVE" ]; then
  SDK_ARCHIVE="$tmp/apple-sdk.tar.gz"
  curl -fsSL "$SDK_URL" -o "$SDK_ARCHIVE"
  printf '%s  %s\n' "$SDK_SHA256" "$SDK_ARCHIVE" | sha256sum -c -
  # `sweetpad setup` checks the archive against the .sha256 file beside it.
  printf '%s  apple-sdk.tar.gz\n' "$SDK_SHA256" >"$SDK_ARCHIVE.sha256"
fi

# Installs the pinned Swift toolchain and the system packages it needs, imports the SDK and builds SweetPad's
# sample app as a check. `--replace-sdk` makes a rebuild with a newer export take the new SDK.
sweetpad setup --sdk "$SDK_ARCHIVE" --install-system-packages --replace-sdk --json --non-interactive >"$tmp/setup.json" || {
  tail -c 3000 "$tmp/setup.json" >&2
  exit 1
}
rm -rf /var/lib/apt/lists/*

# Refuse to commit an image that cannot build for iOS.
sweetpad doctor --target ios --non-interactive
echo "provision-ios-build.sh: $(sweetpad --version) is ready to build for iOS."
