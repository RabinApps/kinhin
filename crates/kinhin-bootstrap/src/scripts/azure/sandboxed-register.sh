IFS= read -r VSTS_AGENT_INPUT_TOKEN || true
export VSTS_AGENT_INPUT_TOKEN
exec ./config.sh --unattended --url "$1" --auth pat --pool "$2" --agent "$3" --replace --acceptTeeEula \
  --work "$PWD/_work" > agent.log 2>&1
