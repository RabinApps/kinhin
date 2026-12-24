set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v curl >/dev/null 2>&1 || need="$need curl"
command -v git >/dev/null 2>&1 || need="$need git"
command -v xz >/dev/null 2>&1 || need="$need xz-utils"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi
# Shared toolchain cache (skipped gracefully when the host share is absent)
if [ -d "/var/kinhin-cache" ]; then
  export MISE_CACHE_DIR="/var/kinhin-cache/mise"
  mkdir -p "/var/kinhin-cache/mise" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NPM_CONFIG_CACHE="/var/kinhin-cache/npm"
  mkdir -p "/var/kinhin-cache/npm" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR NPM_CONFIG_CACHE"
KINHIN_CACHE_MOUNT="/var/kinhin-cache"
# apt packages (guarded so re-runs no-op). "a|b" is one package by alternatives: the first name this
# release's apt knows (a library renamed between base images).
export DEBIAN_FRONTEND=noninteractive
for p in 'curl' 'git' 'unzip' 'xz-utils' 'zip' 'libglu1-mesa' 'clang' 'cmake' 'ninja-build' 'pkg-config' 'libgtk-3-dev' 'liblzma-dev'; do
  installed=""
  for name in ${p//|/ }; do
    if dpkg-query -W -f='${Status}' "$name" 2>/dev/null | grep -q 'install ok installed'; then installed=1; fi
  done
  if [ -z "$installed" ]; then
    apt-get update -qq
    pick="${p%%|*}"
    for name in ${p//|/ }; do
      if apt-cache show "$name" >/dev/null 2>&1; then pick="$name"; break; fi
    done
    apt-get install -y --no-install-recommends "$pick"
  fi
done
# mise bootstrap (Linux base images don't ship it) + shims on PATH. /usr/local/bin is root's: a tart
# guest's admin user installs through sudo (`env` because sudo resets the environment).
if ! command -v mise >/dev/null 2>&1; then
  curl --proto-redir '=https' --tlsv1.2 -fsSL https://mise.run | env MISE_INSTALL_PATH=/usr/local/bin/mise sh
fi
export PATH="$HOME/.local/share/mise/shims:$PATH"
printf '%s\n' 'export PATH="$HOME/.local/share/mise/shims:$PATH"' | tee /etc/profile.d/kinhin-mise.sh > /dev/null
# mise pins — installed AND set globally so every runner shell sees them
mise use --global 'node@22'
# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)
if ! npm ls -g --depth=0 'eas-cli' >/dev/null 2>&1; then
  npm install -g 'eas-cli'
fi
if ! npm ls -g --depth=0 'vercel@latest' >/dev/null 2>&1; then
  npm install -g 'vercel@latest'
fi
if ! npm ls -g --depth=0 'wrangler' >/dev/null 2>&1; then
  npm install -g 'wrangler'
fi
# Stack steps (version-pinned installs, e.g. flutter)
# Flutter SDK (git install into /opt/flutter; blobless clone keeps history + tags small). /opt is
# root's, so the directory is made and handed to the installing user first (a tart guest installs
# as its admin user through sudo; a container bake runs as root).
flutter_ref='3.24.0'
if [ ! -x /opt/flutter/bin/flutter ]; then
  mkdir -p /opt/flutter && chown "$(id -u):$(id -g)" /opt/flutter
  git clone --filter=blob:none https://github.com/flutter/flutter.git /opt/flutter
fi
git -C /opt/flutter fetch --tags --force --quiet origin
if git -C /opt/flutter rev-parse --verify --quiet "origin/$flutter_ref" >/dev/null; then
  git -C /opt/flutter checkout --quiet -B "$flutter_ref" "origin/$flutter_ref"
else
  git -C /opt/flutter checkout --quiet "$flutter_ref"
fi
# PATH for this script and for every runner login shell
export PATH="/opt/flutter/bin:$PATH"
printf '%s\n' 'export PATH="/opt/flutter/bin:$PATH"' | tee /etc/profile.d/kinhin-flutter.sh >/dev/null
# fetch the Dart SDK plus web and Linux-desktop artifacts now, not during the first job
flutter config --no-analytics --no-cli-animations >/dev/null 2>&1 || true
flutter --version
flutter precache --universal --web --linux
# Audit trail: verify every managed tool (output is logged)
node --version && npm --version && /opt/flutter/bin/flutter --version && eas --version && vercel --version && wrangler --version
# Shared toolchain cache (skipped gracefully when the host share is absent)
if [ -d "/var/kinhin-cache" ]; then
  export MISE_CACHE_DIR="/var/kinhin-cache/mise"
  mkdir -p "/var/kinhin-cache/mise" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NPM_CONFIG_CACHE="/var/kinhin-cache/npm"
  mkdir -p "/var/kinhin-cache/npm" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR NPM_CONFIG_CACHE"
KINHIN_CACHE_MOUNT="/var/kinhin-cache"