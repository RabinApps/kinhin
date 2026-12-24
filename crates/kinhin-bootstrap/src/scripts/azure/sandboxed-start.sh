if ! printf '%s' {{token}} | kinhin_as {{user}} {{environment}}bash -c {{register}} bash {{url}} {{pool}} {{name}}; then
  echo "error: azure pipelines agent '{{plain_name}}' failed to register:" >&2
  tail -n 40 agent.log >&2
  exit 1
fi
kinhin_start {{user}} {{environment}}bash -c {{run}} >/dev/null 2>&1 < /dev/null &
