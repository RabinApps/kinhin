tree() {
  for child in $(ps -A -o pid= -o ppid= | awk -v parent="$1" '$2 == parent { print $1 }'); do
    tree "$child"
  done
  echo "$1"
}
pid="$(cat "$1")" && [ "$pid" -gt 1 ] || exit 0
pids="$(tree "$pid")"
kill $pids
for second in 1 2 3 4 5; do
  alive=""
  for p in $pids; do kill -0 "$p" 2>/dev/null && alive="$alive $p"; done
  [ -n "$alive" ] || exit 0
  sleep 1
done
kill -9 $alive
