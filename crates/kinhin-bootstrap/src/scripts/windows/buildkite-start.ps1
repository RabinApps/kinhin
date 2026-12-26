{{enter}}

# The agent takes its settings from these variables, where no text needs quoting and no other process sees the token. It
# keeps the token from its jobs, but a job is of the same user and can read it all the same.
$env:BUILDKITE_AGENT_TOKEN = {{token}}
$env:BUILDKITE_AGENT_NAME = {{name}}
$env:BUILDKITE_AGENT_TAGS = {{tags}}
$env:BUILDKITE_AGENT_DISCONNECT_AFTER_JOB = '{{one_job}}'
$env:BUILDKITE_BUILD_PATH = Join-Path $agent 'builds'
$env:BUILDKITE_PLUGINS_PATH = Join-Path $agent 'plugins'
Set-Content -LiteralPath run.cmd -Value '@buildkite-agent.exe start'

{{start}}
