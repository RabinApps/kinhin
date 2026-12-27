./runner --config config.yaml daemon --once > run.log 2>&1 &
runner=$!
# The runner waits for its job for ever. One that takes longer than this was cancelled.
(waited=0
while kill -0 "$runner" 2>/dev/null && ! grep -q {{taken}} run.log; do
  if [ "$waited" -ge 300 ]; then
    echo "no job came within 5 minutes" >> run.log
    kill "$runner"
    break
  fi
  waited=$((waited + 1))
  sleep 1
done) &
wait "$runner"
