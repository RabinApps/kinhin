{{enter}}

Remove-Item -Path .runner -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path joblogs | Out-Null
# The fleet reads the output of the job from there.
Set-Content -LiteralPath config.yaml -Value @"
log:
  job:
    dir: '$agent\joblogs'
host:
  workdir_parent: '$agent\work'
"@
$token = Join-Path $agent '.kinhin-token'
[IO.File]::WriteAllText($token, {{token}})
# `&` would not quote a quotation mark in an argument. These are quoted already, and Start-Process leaves them alone.
$arguments = {{arguments}}
$register = Start-Process -FilePath (Join-Path $agent 'gitea-runner.exe') -ArgumentList $arguments -NoNewWindow -Wait `
    -PassThru -RedirectStandardOutput register.log -RedirectStandardError register-errors.log
Remove-Item -LiteralPath $token
if ($register.ExitCode -ne 0) {
    Get-Content -Path register.log, register-errors.log -Tail 20
    throw "kinhin: the runner could not register (exit $($register.ExitCode))"
}
Set-Content -LiteralPath run.cmd -Value '@gitea-runner.exe -c config.yaml daemon'

{{start}}
