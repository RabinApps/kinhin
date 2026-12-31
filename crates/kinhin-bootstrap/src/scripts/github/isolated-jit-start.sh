cd '/opt/actions-runner-{{index}}'
{{write_config}}
# JIT runners are already registered by the scale-set API; config.sh does not take a JIT config.
{{before}}{{start}} {{user}} sh -c {{run}} sh '/opt/actions-runner-{{index}}/.kinhin-jitconfig' >/dev/null 2>&1 </dev/null{{after}} &
runner_pid=$!

sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null; then
  echo "runner exited immediately:"
  kinhin_as {{user}} tail -n 20 run.log
  exit 1
fi
echo "runner started"
