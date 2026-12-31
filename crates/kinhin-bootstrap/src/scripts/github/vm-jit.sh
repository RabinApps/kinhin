set -euo pipefail
agent_dir="$HOME"/'actions-runner'

cd "$agent_dir"
(umask 077; rm -f .kinhin-jitconfig && printf '%s' {{config}} > .kinhin-jitconfig)
{{before}}nohup sh -c {{run}} sh .kinhin-jitconfig >/dev/null 2>&1 </dev/null{{after}} &
runner_pid=$!

# A runner that dies at once (bad config, job already cancelled) must fail
# registration with its own output, not look started.
sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null; then
  echo "runner exited immediately:"
  tail -n 20 run.log
  exit 1
fi
echo "runner started"
