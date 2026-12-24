set -euo pipefail
{{exports}}

# Azure Pipelines agent 1 of 1
mkdir -p /opt/azure-agents
rm -rf /opt/azure-agents/{{name}}
cp -a /opt/azure-agent /opt/azure-agents/{{name}}
cd /opt/azure-agents/{{name}}
tok={{token}}
rc=0
VSTS_AGENT_INPUT_TOKEN="$tok" ./config.sh --unattended --url {{url}} --auth pat \
  --pool {{pool}} --agent {{name}} --replace --acceptTeeEula \
  --work "$PWD/_work" > agent.log 2>&1 < /dev/null || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "error: azure pipelines agent '{{plain_name}}' failed to register (config.sh exit $rc):" >&2
  tail -n 40 agent.log >&2
  exit 1
fi
unset tok
{{hold}}nohup /bin/bash -c {{command}} azure-agent >> agent.log 2>&1 &
echo $! > agent.pid
echo "1 azure pipelines agent(s) started"
