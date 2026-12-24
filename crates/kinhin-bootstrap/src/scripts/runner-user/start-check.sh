if ! kill -0 "$kinhin_pid_{{index}}" 2>/dev/null; then
  kinhin_status=0
  wait "$kinhin_pid_{{index}}" || kinhin_status=$?
  if [ "$kinhin_status" -ne 0 ]; then
    echo {{exited}}"$kinhin_status"
    cd {{directory}} || true
    kinhin_as {{user}} tail -n 20 {{log}} || true
    kinhin_stop_agents
    exit 1
  fi
fi
