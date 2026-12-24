set -euo pipefail
# prerequisites (minimal base images lack them)
need=""
command -v curl >/dev/null 2>&1 || need="$need curl"
command -v git >/dev/null 2>&1 || need="$need git"
[ -e /etc/ssl/certs/ca-certificates.crt ] || need="$need ca-certificates"
if [ -n "$need" ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y --no-install-recommends $need
fi
if [ ! -x /opt/buildkite-agent/buildkite-agent ]; then
  mkdir -p /opt/buildkite-agent
  cd /opt/buildkite-agent
  curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/buildkite/agent/releases/download/v4.0.9/buildkite-agent-linux-amd64-4.0.9.tar.gz' -o 'agent.tar.gz'
  expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/buildkite/agent/releases/download/v4.0.9/buildkite-agent-4.0.9.SHA256SUMS' | awk -v a='buildkite-agent-linux-amd64-4.0.9.tar.gz' '{ sub(/^[*.\/]+/, "", $2) } $2 == a { print $1 }' | head -1 || true)"
  if [ -z "$expected" ]; then
    echo "error: could not determine the published SHA-256 for agent.tar.gz; refusing to install" >&2
    rm -f 'agent.tar.gz'
    exit 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum 'agent.tar.gz' | cut -d' ' -f1)"
  else
    actual="$(shasum -a 256 'agent.tar.gz' | cut -d' ' -f1)"
  fi
  if [ "$actual" != "$expected" ]; then
    echo "error: SHA-256 mismatch for agent.tar.gz (expected $expected, got $actual)" >&2
    rm -f 'agent.tar.gz'
    exit 1
  fi
  tar xzf agent.tar.gz
  rm -f agent.tar.gz
  if [ ! -x ./buildkite-agent ]; then
    echo "buildkite-agent is missing from the release archive" >&2
    exit 1
  fi
  ./buildkite-agent --version
fi
echo "linux buildkite-agent v4.0.9 installed"