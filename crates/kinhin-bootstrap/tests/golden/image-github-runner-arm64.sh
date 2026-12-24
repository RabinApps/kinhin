set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v curl >/dev/null 2>&1 || need="$need curl"
command -v tar >/dev/null 2>&1 || need="$need tar"
command -v gzip >/dev/null 2>&1 || need="$need gzip"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi
mkdir -p /opt/actions-runner
cd /opt/actions-runner
if [ ! -x config.sh ]; then
  if [ ! -x ./config.sh ]; then
    curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/actions/runner/releases/download/v2.337.0/actions-runner-linux-arm64-2.337.0.tar.gz' -o 'runner.tar.gz'
  expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/actions/runner/releases/tags/v2.337.0' | grep -o 'BEGIN SHA linux-arm64 -->[0-9a-f]*' | head -1 | sed 's/.*-->//' || true)"
  if [ -z "$expected" ]; then
    echo "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install" >&2
    rm -f 'runner.tar.gz'
    exit 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum 'runner.tar.gz' | cut -d' ' -f1)"
  else
    actual="$(shasum -a 256 'runner.tar.gz' | cut -d' ' -f1)"
  fi
  if [ "$actual" != "$expected" ]; then
    echo "error: SHA-256 mismatch for runner.tar.gz (expected $expected, got $actual)" >&2
    rm -f 'runner.tar.gz'
    exit 1
  fi
    tar xzf runner.tar.gz
    rm runner.tar.gz
    ./bin/installdependencies.sh || echo "warning: installdependencies.sh reported issues"
  fi
fi
cd /opt/actions-runner
for index in {2..10}; do
  mkdir -p "/opt/actions-runner-$index"
  cp -a /opt/actions-runner/. "/opt/actions-runner-$index/"
done
echo "linux actions-runner v2.337.0 installed"