hold=/tmp/kinhin-job-hold
SECONDS=0
until [ -e "$hold/released" ]; do
  if [ -e "$hold/held" ]; then : > "$hold/released"; exit; fi
  [ "$SECONDS" -lt "${KINHIN_HOLD_SECONDS:-60}" ] || exit 3
  sleep 0.2
done
