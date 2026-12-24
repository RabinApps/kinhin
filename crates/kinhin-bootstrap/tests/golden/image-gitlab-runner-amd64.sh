set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v curl >/dev/null 2>&1 || need="$need curl"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi
if [ ! -x /opt/gitlab-runner/gitlab-runner ]; then
  mkdir -p /opt/gitlab-runner
  cd /opt/gitlab-runner
  curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://gitlab-runner-downloads.s3.amazonaws.com/v19.4.1/binaries/gitlab-runner-linux-amd64' -o 'gitlab-runner'
  expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://gitlab-runner-downloads.s3.amazonaws.com/v19.4.1/release.sha256' | awk -v a='binaries/gitlab-runner-linux-amd64' '{ sub(/^[*.\/]+/, "", $2) } $2 == a { print $1 }' | head -1 || true)"
  if [ -z "$expected" ]; then
    echo "error: could not determine the published SHA-256 for gitlab-runner; refusing to install" >&2
    rm -f 'gitlab-runner'
    exit 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum 'gitlab-runner' | cut -d' ' -f1)"
  else
    actual="$(shasum -a 256 'gitlab-runner' | cut -d' ' -f1)"
  fi
  if [ "$actual" != "$expected" ]; then
    echo "error: SHA-256 mismatch for gitlab-runner (expected $expected, got $actual)" >&2
    rm -f 'gitlab-runner'
    exit 1
  fi
  chmod +x gitlab-runner
  ./gitlab-runner --version
fi
echo "linux gitlab-runner v19.4.1 installed"