# {{id}} from its releases
(
os="$(uname -s)"
arch="$(uname -m)"
case "$os" in
  Darwin) platform="apple-darwin" ;;
  Linux) platform="unknown-linux-gnu" ;;
  *) echo "{{id}}: unsupported guest OS $os" >&2; exit 1 ;;
esac
case "$arch" in
  arm64|aarch64) arch="aarch64" ;;
  x86_64|amd64) arch="x86_64" ;;
  *) echo "{{id}}: unsupported architecture $arch" >&2; exit 1 ;;
esac
asset="{{id}}-${arch}-${platform}.tar.gz"
{{url}}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
echo "{{id}}: downloading ${url}"
curl --proto-redir '=https' --tlsv1.2 -fsSL "$url" -o "$tmp/$asset"
{{check}}
mkdir "$tmp/out"
tar -xzf "$tmp/$asset" -C "$tmp/out"
binary="$(find "$tmp/out" -type f -name '{{id}}')"
[ -f "$binary" ] || { echo "{{id}}: ${asset} holds no single '{{id}}' file" >&2; exit 1; }
SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO=sudo; fi
$SUDO install -d -m 0755 "/usr/local/bin"
$SUDO install -m 0755 "$binary" "/usr/local/bin/{{id}}"
)
