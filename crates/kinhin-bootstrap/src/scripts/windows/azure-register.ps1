{{enter}}

Remove-Item -Path .agent, .credentials, .credentials_rsaparams -Force -ErrorAction SilentlyContinue
{{capabilities}}
# The agent takes its settings from these variables, where no text needs quoting and no other process sees the token.
$env:VSTS_AGENT_INPUT_URL = {{url}}
$env:VSTS_AGENT_INPUT_AUTH = 'pat'
$env:VSTS_AGENT_INPUT_TOKEN = {{token}}
$env:VSTS_AGENT_INPUT_POOL = {{pool}}
$env:VSTS_AGENT_INPUT_AGENT = {{name}}
$env:VSTS_AGENT_INPUT_WORK = '_work'
$said = & (Join-Path $agent 'bin\Agent.Listener.exe') configure --unattended --replace --acceptTeeEula
$status = $LASTEXITCODE
# An agent tells its environment to the server, and jobs inherit it.
Remove-Item -Path Env:VSTS_AGENT_INPUT_*
if ($status -ne 0) {
    $said | Select-Object -Last 20
    throw "kinhin: the Azure Pipelines agent could not register (exit $status)"
}

{{start}}
