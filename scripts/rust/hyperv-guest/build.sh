#!/bin/bash
# Builds the attack guest: a small Linux that tries to get out of a Hyper-V VM and writes down how far it came (init).
#
#   scripts/rust/hyperv-guest/build.sh OUTPUT.efi [KERNEL]
#
# It is one program for UEFI, for \EFI\BOOT\BOOTX64.EFI on a FAT partition. The kernel needs the drivers of Hyper-V built in. Without
# KERNEL it is the one of Ubuntu's linux-image-azure, downloaded and not installed: the kernel of this machine may lack them, and
# GitHub's Linux machines do not all run the same one. Needs Ubuntu with busybox-static, systemd-ukify and systemd-boot-efi.
set -euo pipefail

output="${1:?usage: $0 OUTPUT.efi [KERNEL]}"
here="$(cd "$(dirname "$0")" && pwd)"

folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT
kernel="${2:-}"
if [ -z "$kernel" ]; then
    package="$(apt-cache depends linux-image-azure | sed -n 's/^ *Depends: \(linux-image-[0-9].*\)/\1/p' | head -n 1)"
    (cd "$folder" && apt-get download -q "${package:?Ubuntu names no kernel for linux-image-azure}")
    dpkg-deb -x "$folder"/linux-image-*.deb "$folder/package"
    kernel="$(echo "$folder"/package/boot/vmlinuz-*)"
fi
mkdir -p "$folder/root/bin"
cp "${BUSYBOX:-/usr/bin/busybox}" "$folder/root/bin/busybox"
ln -s busybox "$folder/root/bin/sh"
install -m 755 "$here/init" "$folder/root/init"
(cd "$folder/root" && find . | cpio --quiet -o -H newc | gzip) >"$folder/initramfs"
ukify build --linux="$kernel" --initrd="$folder/initramfs" --cmdline="console=tty0 console=ttyS0 panic=5 quiet" \
    --output="$output"
