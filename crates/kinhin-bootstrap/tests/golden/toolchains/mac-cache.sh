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
  if [ -d "/mnt/shared/kinhin-cache" ] && [ ! -e /var/kinhin-cache ]; then
    $SUDO ln -s "/mnt/shared/kinhin-cache" /var/kinhin-cache
  fi
  KINHIN_CACHE_ROOT=/var/kinhin-cache
else
  KINHIN_CACHE_ROOT="/Volumes/My Shared Files/kinhin-cache"
fi
# Shared toolchain cache (skipped gracefully when the host share is absent)
if [ -d "$KINHIN_CACHE_ROOT" ]; then
  export MISE_CACHE_DIR="$KINHIN_CACHE_ROOT/mise"
  mkdir -p "$KINHIN_CACHE_ROOT/mise" 2>/dev/null || true
fi
if [ -d "$KINHIN_CACHE_ROOT" ]; then
  export HOMEBREW_CACHE="$KINHIN_CACHE_ROOT/brew"
  mkdir -p "$KINHIN_CACHE_ROOT/brew" 2>/dev/null || true
fi
if [ -d "$KINHIN_CACHE_ROOT" ]; then
  export NPM_CONFIG_CACHE="$KINHIN_CACHE_ROOT/npm"
  mkdir -p "$KINHIN_CACHE_ROOT/npm" 2>/dev/null || true
fi
if [ -d "$KINHIN_CACHE_ROOT" ]; then
  export npm_config_store_dir="$KINHIN_CACHE_ROOT/pnpm-store"
  mkdir -p "$KINHIN_CACHE_ROOT/pnpm-store" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR HOMEBREW_CACHE NPM_CONFIG_CACHE npm_config_store_dir"
KINHIN_CACHE_MOUNT="$KINHIN_CACHE_ROOT"
