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
if [ ! -x /opt/azure-agent/config.sh ]; then
  mkdir -p /opt/azure-agent
  cd /opt/azure-agent
  curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://download.agent.dev.azure.com/agent/4.273.0/vsts-agent-linux-arm64-4.273.0.tar.gz' -o 'agent.tar.gz'
  expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/microsoft/azure-pipelines-agent/releases/tags/v4.273.0' | grep -o 'vsts-agent-linux-arm64-4.273.0.tar.gz) | [0-9a-f]\{64\}' | head -1 | awk '{print $NF}' || true)"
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
  rm agent.tar.gz
  ./bin/installdependencies.sh
  ./bin/Agent.Listener --version
fi
echo "linux azure pipelines agent v4.273.0 installed"