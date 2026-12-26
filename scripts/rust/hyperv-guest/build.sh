#!/bin/bash
# Builds the attack guest: a small Linux that tries to get out of a Hyper-V VM and writes down how far it came (init).
#
#   scripts/rust/hyperv-guest/build.sh OUTPUT.efi [KERNEL]
#
# It is one program for UEFI, for \EFI\BOOT\BOOTX64.EFI on a FAT partition. The kernel needs the drivers of Hyper-V built in, as
# Ubuntu's linux-image-azure has them, which is also what GitHub's Linux machines run. Needs busybox-static and systemd-ukify.
set -euo pipefail

output="${1:?usage: $0 OUTPUT.efi [KERNEL]}"
kernel="${2:-/boot/vmlinuz-$(uname -r)}"
here="$(cd "$(dirname "$0")" && pwd)"

folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
mkdir -p "$folder/root/bin"
cp "${BUSYBOX:-/usr/bin/busybox}" "$folder/root/bin/busybox"
ln -s busybox "$folder/root/bin/sh"
install -m 755 "$here/init" "$folder/root/init"
(cd "$folder/root" && find . | cpio --quiet -o -H newc | gzip) >"$folder/initramfs"
ukify build --linux="$kernel" --initrd="$folder/initramfs" --cmdline="console=tty0 console=ttyS0 panic=5 quiet" \
    --output="$output"
