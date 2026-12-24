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
url='https://mirror.example/it'\''s/releases/download/v1.2.3'/${asset}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
echo "trimtest: downloading ${url}"
curl --proto-redir '=https' --tlsv1.2 -fsSL "$url" -o "$tmp/$asset"
if command -v sha256sum >/dev/null 2>&1; then
  printf '%s  %s\n' 'abababababababababababababababababababababababababababababababab' "$tmp/$asset" | sha256sum -c -
else
  printf '%s  %s\n' 'abababababababababababababababababababababababababababababababab' "$tmp/$asset" | shasum -a 256 -c -
fi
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
trimtest --version
