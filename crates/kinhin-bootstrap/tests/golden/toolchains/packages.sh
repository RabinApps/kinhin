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
if [ -d "/var/kinhin-cache" ]; then
  export npm_config_store_dir="/var/kinhin-cache/pnpm-store"
  mkdir -p "/var/kinhin-cache/pnpm-store" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NUGET_PACKAGES="/var/kinhin-cache/nuget"
  mkdir -p "/var/kinhin-cache/nuget" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR NPM_CONFIG_CACHE npm_config_store_dir NUGET_PACKAGES"
KINHIN_CACHE_MOUNT="/var/kinhin-cache"
# apt packages (guarded so re-runs no-op). "a|b" is one package by alternatives: the first name this
# release's apt knows (a library renamed between base images).
export DEBIAN_FRONTEND=noninteractive
for p in 'php-cli' 'build-essential' 'libcurl4t64|libcurl4' 'libedit2' 'libncurses6' 'libpython3-dev' 'libsqlite3-0' 'libxml2' 'tzdata' 'ruby' 'ruby-dev' 'dotnet-sdk-10.0' 'yamllint'; do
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
mise use --global 'node@22' 'swift@6.4.0' 'gh@latest'
# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)
if ! npm ls -g --depth=0 'pnpm' >/dev/null 2>&1; then
  npm install -g 'pnpm'
fi
if ! npm ls -g --depth=0 'typescript@5.6.2' >/dev/null 2>&1; then
  npm install -g 'typescript@5.6.2'
fi
# Ruby globals (guarded so re-runs no-op)
if ! command -v gem >/dev/null 2>&1; then
  apt-get update -qq
  apt-get install -y --no-install-recommends ruby
fi
for g in 'fastlane'; do
  if ! gem list -i "^$g$" >/dev/null 2>&1; then
    gem install --no-document "$g"
  fi
done
# trimtest from its releases
(
os="$(uname -s)"
arch="$(uname -m)"
case "$os" in
  Darwin) platform="apple-darwin" ;;
  Linux) platform="unknown-linux-gnu" ;;
  *) echo "trimtest: unsupported guest OS $os" >&2; exit 1 ;;
esac
case "$arch" in
  arm64|aarch64) arch="aarch64" ;;
  x86_64|amd64) arch="x86_64" ;;
  *) echo "trimtest: unsupported architecture $arch" >&2; exit 1 ;;
esac
asset="trimtest-${arch}-${platform}.tar.gz"
url='https://github.com/RabinApps/trimtest/releases/latest/download'/${asset}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
echo "trimtest: downloading ${url}"
curl --proto-redir '=https' --tlsv1.2 -fsSL "$url" -o "$tmp/$asset"
echo "trimtest: no checksum configured, so this download is not verified"
mkdir "$tmp/out"
tar -xzf "$tmp/$asset" -C "$tmp/out"
binary="$(find "$tmp/out" -type f -name 'trimtest')"
[ -f "$binary" ] || { echo "trimtest: ${asset} holds no single 'trimtest' file" >&2; exit 1; }
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO=sudo; fi
$SUDO install -d -m 0755 "/usr/local/bin"
$SUDO install -m 0755 "$binary" "/usr/local/bin/trimtest"
)
# Audit trail: verify every managed tool (output is logged)
node --version && npm --version && pnpm --version && tsc --version && php --version && swift --version && fastlane --version && dotnet --list-sdks && gh --version && yamllint --version && trimtest --version
# Shared toolchain cache (skipped gracefully when the host share is absent)
if [ -d "/var/kinhin-cache" ]; then
  export MISE_CACHE_DIR="/var/kinhin-cache/mise"
  mkdir -p "/var/kinhin-cache/mise" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NPM_CONFIG_CACHE="/var/kinhin-cache/npm"
  mkdir -p "/var/kinhin-cache/npm" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export npm_config_store_dir="/var/kinhin-cache/pnpm-store"
  mkdir -p "/var/kinhin-cache/pnpm-store" 2>/dev/null || true
fi
if [ -d "/var/kinhin-cache" ]; then
  export NUGET_PACKAGES="/var/kinhin-cache/nuget"
  mkdir -p "/var/kinhin-cache/nuget" 2>/dev/null || true
fi
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} MISE_CACHE_DIR NPM_CONFIG_CACHE npm_config_store_dir NUGET_PACKAGES"
KINHIN_CACHE_MOUNT="/var/kinhin-cache"