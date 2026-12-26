{{enter}}

Remove-Item -Path .runner, .credentials, .credentials_rsaparams -Force -ErrorAction SilentlyContinue
# The runner takes its settings from these variables, where no text needs quoting and no other process sees the token.
$env:ACTIONS_RUNNER_INPUT_TOKEN = {{token}}
$env:ACTIONS_RUNNER_INPUT_URL = {{url}}
$env:ACTIONS_RUNNER_INPUT_LABELS = {{labels}}
$env:ACTIONS_RUNNER_INPUT_NAME = {{name}}
$said = & (Join-Path $agent 'bin\Runner.Listener.exe') configure --unattended --replace {{ephemeral}}--work _work
$status = $LASTEXITCODE
# Jobs inherit the variables of the runner.
Remove-Item -Path Env:ACTIONS_RUNNER_INPUT_*
if ($status -ne 0) {
    $said | Select-Object -Last 20
    throw "kinhin: GitHub's runner could not register (exit $status)"
}

{{start}}
