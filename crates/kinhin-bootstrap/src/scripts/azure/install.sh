set -euo pipefail
{{prerequisites}}
if [ ! -x /opt/azure-agent/config.sh ]; then
  mkdir -p /opt/azure-agent
  cd /opt/azure-agent
  {{download}}
  tar xzf agent.tar.gz
  rm agent.tar.gz
  ./bin/installdependencies.sh
  ./bin/Agent.Listener --version
fi
echo "linux azure pipelines agent v{{version}} installed"
