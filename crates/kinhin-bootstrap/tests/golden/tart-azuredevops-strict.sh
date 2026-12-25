set -euo pipefail
export 'kinhin=true'
export 'team=ios'

# Azure Pipelines agent 1 of 1
mkdir -p "$HOME/azure-agents"
rm -rf "$HOME/azure-agents"/'kinhin-1'
if ! cp -cR "$HOME/azure-agent" "$HOME/azure-agents"/'kinhin-1' 2>/dev/null; then
  rm -rf "$HOME/azure-agents"/'kinhin-1'
  cp -a "$HOME/azure-agent" "$HOME/azure-agents"/'kinhin-1'
fi
cd "$HOME/azure-agents"/'kinhin-1'
tok='REGTOKEN'
rc=0
VSTS_AGENT_INPUT_TOKEN="$tok" ./config.sh --unattended --url 'https://dev.azure.com/acme' --auth pat \
  --pool 'acme/api' --agent 'kinhin-1' --replace --acceptTeeEula \
  --work "$PWD/_work" > agent.log 2>&1 < /dev/null || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "error: azure pipelines agent 'kinhin-1' failed to register (config.sh exit $rc):" >&2
  tail -n 40 agent.log >&2
  exit 1
fi
unset tok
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
nohup /bin/bash -c 'exec env agent.disableupdate=1 VSTS_AGENT_CHANNEL_TIMEOUT=300 ./bin/Agent.Listener run --once < /dev/null' azure-agent >> agent.log 2>&1 &
echo $! > agent.pid
echo "1 azure pipelines agent(s) started"