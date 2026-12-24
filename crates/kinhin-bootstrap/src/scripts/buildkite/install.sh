set -euo pipefail
{{prerequisites}}
if [ ! -x /opt/buildkite-agent/buildkite-agent ]; then
  mkdir -p /opt/buildkite-agent
  cd /opt/buildkite-agent
  {{download}}
  tar xzf agent.tar.gz
  rm -f agent.tar.gz
  if [ ! -x ./buildkite-agent ]; then
    echo "buildkite-agent is missing from the release archive" >&2
    exit 1
  fi
  ./buildkite-agent --version
fi
echo "linux buildkite-agent v{{version}} installed"
