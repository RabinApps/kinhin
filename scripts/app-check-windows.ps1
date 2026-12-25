# Runs one part of scripts/app-check.sh on a GitHub-hosted Windows machine. Used by .github/workflows/app.yml only.
#
# A program that the build leaves behind inherits the output of the step, and then the step never ends and its log is
# lost. A process that the system starts for us inherits nothing, so this script starts the check that way and reads its
# log. While the check runs, it prints only the names of the stages; the whole log follows at the end. The check runs
# below normal priority, so that the program that reports to GitHub always gets its turn.
param(
  [Parameter(Mandatory)][ValidateSet('checks', 'tests', 'build')][string]$Part,
  [Parameter(Mandatory)][int]$Minutes
)
$ErrorActionPreference = 'Stop'

$name = "$env:RUNNER_TEMP\app-check-$Part"
$log = "$name.log"
$end = "$name.exit"
$script = "$name.cmd"
@(
  '@echo off'
  "set `"PATH=$env:PATH`""
  "set `"RUNNER_TEMP=$env:RUNNER_TEMP`""
  'set "CI=true"'
  "cd /d `"$env:GITHUB_WORKSPACE`""
  "`"$env:ProgramFiles\Git\bin\bash.exe`" scripts/app-check.sh --only $Part > `"$log`" 2>&1 < nul"
  "> `"$end`" echo %errorlevel%"
) | Set-Content -Encoding ascii $script
New-Item -ItemType File $log | Out-Null

# 16384 is BELOW_NORMAL_PRIORITY_CLASS, which the processes it starts inherit.
$startup = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ PriorityClass = [uint32]16384 }
$started = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
  CommandLine = "cmd.exe /c `"$script`""
  ProcessStartupInformation = $startup
}
if ($started.ReturnValue -ne 0) { throw "the check did not start: $($started.ReturnValue)" }

$reader = [IO.StreamReader]::new([IO.File]::Open($log, 'Open', 'Read', 'ReadWrite, Delete'))
$limit = (Get-Date).AddMinutes($Minutes)
while (-not (Test-Path $end) -and (Get-Date) -lt $limit) {
  Start-Sleep -Seconds 5
  while ($null -ne ($line = $reader.ReadLine())) {
    if ($line.StartsWith('==> app:')) { Write-Host "$(Get-Date -Format HH:mm:ss) $line" }
  }
}
Start-Sleep -Seconds 1
$reader.Dispose()

if (Test-Path $end) {
  Get-Content $log
  exit [int](Get-Content $end)
}

Write-Host "Not done after $Minutes minutes. The end of the log:"
Get-Content $log -Tail 60
Write-Host 'What still runs:'
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 12 Id, ProcessName, StartTime,
  @{ Name = 'MB'; Expression = { [int]($_.WorkingSet64 / 1MB) } } | Format-Table | Out-String -Width 220
taskkill /T /F /PID $started.ProcessId | Out-Null
exit 1
