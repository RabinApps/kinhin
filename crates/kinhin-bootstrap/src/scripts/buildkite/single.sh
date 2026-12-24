set -euo pipefail

# Buildkite agent 1 of 1
mkdir -p /opt/buildkite-agent/{{name}}
cd /opt/buildkite-agent/{{name}}
(umask 077 && printf '%s' {{token}} > token)
nohup /bin/bash -c '
  BUILDKITE_AGENT_TOKEN="$(cat token)"
  rm -f token
  export BUILDKITE_AGENT_TOKEN
  if [ -n "$3" ]; then export BUILDKITE_AGENT_ACQUIRE_JOB="$3"; fi
  exec "$0" start --name "$1" --tags "$2"{{lifetime}} \
    --build-path "$PWD/builds" --plugins-path "$PWD/plugins"
' /opt/buildkite-agent/buildkite-agent {{name}} {{tags}} {{job}}   > agent.log 2>&1 < /dev/null &
pid_0=$!
echo "$pid_0" > agent.pid
# An agent that cannot register dies within seconds: fail with its log.
sleep 5
if ! kill -0 "$pid_0" 2>/dev/null; then
  status=0
  wait "$pid_0" || status=$?
  if [ "$status" -ne 0 ]; then
    echo "buildkite agent '{{plain_name}}' exited immediately (status $status):"
    tail -n 20 /opt/buildkite-agent/{{name}}/agent.log
    kill "$pid_0" 2>/dev/null || true
    exit 1
  fi
fi
echo "1 buildkite agent(s) started"
