as_root=""
if [ "$(id -u)" != 0 ] && sudo -n true 2>/dev/null; then as_root="sudo -n"; fi
date +%z
for log in {{logs}}; do
  $as_root test -f "$log" || continue
  echo "KINHIN-RUNNER-LOG"
  $as_root grep -E '^\[[^]]*\] (Executing step\.|Completing step with result |Finished executing step\.)' "$log" | tail -n 60 | cut -c 1-200
done
exit 0
