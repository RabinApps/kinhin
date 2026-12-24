if [ -n "$runner_slot_{{index}}" ]; then
  runners_started=$((runners_started + 1))
  cd '/opt/actions-runner-{{index}}'
{{start}} {{user}} sh -c 'trap "" HUP; ./run.sh > run-{{index}}.log 2>&1 </dev/null' \
  >/dev/null 2>&1 </dev/null &
fi
