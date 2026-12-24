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
  export GOMODCACHE="/var/kinhin-cache/go/mod"
  mkdir -p "/var/kinhin-cache/go/mod" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export GOCACHE="/var/kinhin-cache/go/build"
  mkdir -p "/var/kinhin-cache/go/build" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NPM_CONFIG_CACHE="/var/kinhin-cache/npm"
  mkdir -p "/var/kinhin-cache/npm" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export GRADLE_USER_HOME="/var/kinhin-cache/gradle"
  mkdir -p "/var/kinhin-cache/gradle" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR GOMODCACHE GOCACHE NPM_CONFIG_CACHE GRADLE_USER_HOME"
KINHIN_CACHE_MOUNT="/var/kinhin-cache"
# mise bootstrap (Linux base images don't ship it) + shims on PATH. /usr/local/bin is root's: a tart
# guest's admin user installs through sudo (`env` because sudo resets the environment).
if ! command -v mise >/dev/null 2>&1; then
  curl --proto-redir '=https' --tlsv1.2 -fsSL https://mise.run | env MISE_INSTALL_PATH=/usr/local/bin/mise sh
fi
export PATH="$HOME/.local/share/mise/shims:$PATH"
printf '%s\n' 'export PATH="$HOME/.local/share/mise/shims:$PATH"' | tee /etc/profile.d/kinhin-mise.sh > /dev/null
# mise pins — installed AND set globally so every runner shell sees them
mise use --global 'go@1.23.4' 'node@22.23.3' 'awscli@latest' 'custom:tool@2' 'java@temurin-21'
# rust: guest-local mise cache (see above)
env -u MISE_CACHE_DIR mise use --global 'rust@1.80'
# Audit trail: verify every managed tool (output is logged)
go version && node --version && npm --version && cargo --version && aws --version && java -version
# Shared toolchain cache (skipped gracefully when the host share is absent)
if [ -d "/var/kinhin-cache" ]; then
  export MISE_CACHE_DIR="/var/kinhin-cache/mise"
  mkdir -p "/var/kinhin-cache/mise" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export GOMODCACHE="/var/kinhin-cache/go/mod"
  mkdir -p "/var/kinhin-cache/go/mod" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export GOCACHE="/var/kinhin-cache/go/build"
  mkdir -p "/var/kinhin-cache/go/build" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NPM_CONFIG_CACHE="/var/kinhin-cache/npm"
  mkdir -p "/var/kinhin-cache/npm" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export GRADLE_USER_HOME="/var/kinhin-cache/gradle"
  mkdir -p "/var/kinhin-cache/gradle" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR GOMODCACHE GOCACHE NPM_CONFIG_CACHE GRADLE_USER_HOME"
KINHIN_CACHE_MOUNT="/var/kinhin-cache"