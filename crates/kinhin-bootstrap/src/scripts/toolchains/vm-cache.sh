# shared toolchain cache (macOS mounts the shares of Tart by itself, Linux by hand)
if [ "$(uname -s)" = "Linux" ]; then
  SUDO=""
  if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    SUDO="sudo"
  fi
  if ! mountpoint -q /mnt/shared 2>/dev/null; then
    $SUDO mkdir -p /mnt/shared
    $SUDO mount -t virtiofs com.apple.virtio-fs.automount /mnt/shared 2>/dev/null \
      || echo "note: virtiofs share not available; continuing without the shared toolchain cache"
  fi
  if [ -d "/mnt/shared/{{share}}" ] && [ ! -e /var/kinhin-cache ]; then
    $SUDO ln -s "/mnt/shared/{{share}}" /var/kinhin-cache
  fi
  KINHIN_CACHE_ROOT=/var/kinhin-cache
else
  KINHIN_CACHE_ROOT="/Volumes/My Shared Files/{{share}}"
fi
