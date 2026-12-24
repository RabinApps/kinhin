rm -rf /tmp/kinhin-job-hold
mkdir -m 0700 /tmp/kinhin-job-hold
mv bin/Agent.Worker bin/Agent.Worker.real
cat > bin/Agent.Worker <<'KINHIN_HOLD'
#!/bin/bash
hold=/tmp/kinhin-job-hold
if [ ! -e "$hold/released" ]; then
  : > "$hold/held" || exit 1
  SECONDS=0
  until [ -e "$hold/released" ]; do
    [ "$SECONDS" -lt "${KINHIN_HOLD_SECONDS:-270}" ] || exit 1
    sleep 0.2
  done
fi
exec "${0%/*}/Agent.Worker.real" "$@"
KINHIN_HOLD
chmod 0755 bin/Agent.Worker
