set -euo pipefail

# Buildkite agent 1 of 1
mkdir -p "$HOME/buildkite-agent"/'kinhin-1'
cd "$HOME/buildkite-agent"/'kinhin-1'
(umask 077 && printf '%s' 'tok'\''en$(id)`id`"\' > token)
nohup /bin/bash -c '
  BUILDKITE_AGENT_TOKEN="$(cat token)"
  rm -f token
  export BUILDKITE_AGENT_TOKEN
  if [ -n "$3" ]; then export BUILDKITE_AGENT_ACQUIRE_JOB="$3"; fi
  exec "$0" start --name "$1" --tags "$2" --disconnect-after-job \
    --build-path "$PWD/builds" --plugins-path "$PWD/plugins"
' "$HOME/buildkite-agent/buildkite-agent" 'kinhin-1' 'x y,a'\''b;{{token}},é🙂
line2,$HOME:host' ''   > agent.log 2>&1 < /dev/null &
pid_0=$!
echo "$pid_0" > agent.pid
# An agent that cannot register dies within seconds: fail with its log.
sleep 5
if ! kill -0 "$pid_0" 2>/dev/null; then
  status=0
  wait "$pid_0" || status=$?
  if [ "$status" -ne 0 ]; then
    echo "buildkite agent 'kinhin-1' exited immediately (status $status):"
    tail -n 20 "$HOME/buildkite-agent"/'kinhin-1'/agent.log
    kill "$pid_0" 2>/dev/null || true
    exit 1
  fi
fi
echo "1 buildkite agent(s) started"