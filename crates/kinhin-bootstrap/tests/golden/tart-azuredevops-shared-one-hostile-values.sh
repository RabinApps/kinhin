set -euo pipefail
export 'x_y=true'
export 'a_b___token__=true'
export '___line2=true'
export '_HOME_host=true'

# Azure Pipelines agent 1 of 1
mkdir -p "$HOME/azure-agents"
rm -rf "$HOME/azure-agents"/'kinhin-1'
if ! cp -cR "$HOME/azure-agent" "$HOME/azure-agents"/'kinhin-1' 2>/dev/null; then
  rm -rf "$HOME/azure-agents"/'kinhin-1'
  cp -a "$HOME/azure-agent" "$HOME/azure-agents"/'kinhin-1'
fi
cd "$HOME/azure-agents"/'kinhin-1'
tok='tok'\''en$(id)`id`"\'
rc=0
VSTS_AGENT_INPUT_TOKEN="$tok" ./config.sh --unattended --url 'https://gitea.example.com/it'\''s $(touch pwned)' --auth pat \
  --pool 'acme/api' --agent 'kinhin-1' --replace --acceptTeeEula \
  --work "$PWD/_work" > agent.log 2>&1 < /dev/null || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "error: azure pipelines agent 'kinhin-1' failed to register (config.sh exit $rc):" >&2
  tail -n 40 agent.log >&2
  exit 1
fi
unset tok
nohup /bin/bash -c './run.sh --once < /dev/null || true' azure-agent >> agent.log 2>&1 &
echo $! > agent.pid
echo "1 azure pipelines agent(s) started"