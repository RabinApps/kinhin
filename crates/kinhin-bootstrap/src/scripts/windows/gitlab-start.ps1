{{enter}}

# Arguments can be seen by every process.
$env:CI_SERVER_URL = {{url}}
$env:CI_SERVER_TOKEN = {{token}}
Set-Content -LiteralPath deregister.ps1 -Value @'
{{deregister}}
'@
Set-Content -LiteralPath run.cmd -Value @'
{{run}}
'@

{{start}}
