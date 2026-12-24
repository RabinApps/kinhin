if ! kill -0 "$pid_{{offset}}" 2>/dev/null; then
  status=0
  wait "$pid_{{offset}}" || status=$?
  if [ "$status" -ne 0 ]; then
    echo "runner "{{name}}" exited immediately (status $status):"
    tail -n 20 {{directory}}/{{log}}
    exit 1
  fi
fi
