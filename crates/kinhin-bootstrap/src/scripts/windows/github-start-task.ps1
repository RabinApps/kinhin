# This script runs in a session that ends with it, and could take the processes it started along. A scheduled task goes on.
$task = 'kinhin-runner'
Stop-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
Remove-Item -Path run.log -Force -ErrorAction SilentlyContinue
# A task inherits no variables. The file is gone before the runner starts, so no job finds it.
if ($env:ACTIONS_RUNNER_INPUT_JITCONFIG) {
    [IO.File]::WriteAllText((Join-Path $agent 'kinhin.jit'), $env:ACTIONS_RUNNER_INPUT_JITCONFIG)
}
$launcher = Join-Path $agent 'kinhin-start.ps1'
Set-Content -LiteralPath $launcher -Encoding ASCII -Value @'
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$config = Join-Path $PSScriptRoot 'kinhin.jit'
if (Test-Path -LiteralPath $config) {
    $env:ACTIONS_RUNNER_INPUT_JITCONFIG = [IO.File]::ReadAllText($config)
    Remove-Item -LiteralPath $config -Force
}
cmd.exe /d /c 'run.cmd > run.log 2>&1 < NUL'
exit $LASTEXITCODE
'@
$options = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$launcher`""
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $options
# The same user without a password: what the runner needs of the network has tokens of its own.
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType S4U -RunLevel Highest
# By default a task ends after three days, yields to every other program and waits for a laptop to be plugged in.
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -Priority 5 `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName $task -Action $action -Principal $principal -Settings $settings -Force | Out-Null
Start-ScheduledTask -TaskName $task
# A runner that dies at once (bad config, job already cancelled) must fail the registration with its own output, not look
# started.
for ($try = 0; $try -lt 60 -and -not (Test-Path -LiteralPath run.log); $try++) { Start-Sleep -Milliseconds 500 }
Start-Sleep -Seconds 2
if ((Get-ScheduledTask -TaskName $task).State -ne 'Running') {
    'runner exited immediately:'
    Get-Content -LiteralPath run.log -Tail 20 -ErrorAction SilentlyContinue
    exit 1
}
'runner started'
