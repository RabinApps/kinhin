# Runs a bash script of the repository and shows what it prints.
#
#   scripts/app-package/windows-detached.ps1 -Minutes 40 scripts/app-package.sh --version 0.9.3
#
# Flutter's build leaves programs behind. They would inherit the output of a step in GitHub Actions, which then never ends
# and loses its log. A program that Windows starts for us inherits nothing, so this one only reads the log of it. While
# that runs, only its stages (`==> …`) are printed, and the whole log follows at the end. It runs below normal priority, so
# that the program that reports to GitHub always gets its turn.
param(
    [int]$Minutes = 30,
    [Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$Command
)
$ErrorActionPreference = 'Stop'
$folder = Join-Path ([IO.Path]::GetTempPath()) "kinhin-$([guid]::NewGuid())"
New-Item -ItemType Directory $folder | Out-Null
$log = "$folder\log.txt"
$end = "$folder\exit.txt"
$script = "$folder\run.cmd"
$lines = @('@echo off')
# It would start with the variables of the system, not with those of the step.
foreach ($name in 'PATH', 'WIX', 'TEMP', 'TMP', 'CARGO_TARGET_DIR', 'RUNNER_TEMP', 'KINHIN_PACKAGE_FAILS', 'SOURCE_DATE_EPOCH') {
    $value = [Environment]::GetEnvironmentVariable($name)
    if ($value) { $lines += "set `"$name=$value`"" }
}
$lines += 'set "CI=true"'
$lines += "cd /d `"$(Get-Location)`""
$lines += "`"$env:ProgramFiles\Git\bin\bash.exe`" $($Command -join ' ') > `"$log`" 2>&1 < nul"
$lines += "> `"$end`" echo %errorlevel%"
$lines | Set-Content -Encoding ascii $script
New-Item -ItemType File $log | Out-Null
# 16384 is BELOW_NORMAL_PRIORITY_CLASS, which the programs that it starts inherit.
$startup = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ PriorityClass = [uint32]16384 }
$started = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = "cmd.exe /c `"$script`""
    ProcessStartupInformation = $startup
}
if ($started.ReturnValue -ne 0) { throw "it did not start: $($started.ReturnValue)" }
$reader = [IO.StreamReader]::new([IO.File]::Open($log, 'Open', 'Read', 'ReadWrite, Delete'))
$limit = (Get-Date).AddMinutes($Minutes)
while (-not (Test-Path $end) -and (Get-Date) -lt $limit) {
    Start-Sleep -Seconds 5
    while ($null -ne ($line = $reader.ReadLine())) {
        if ($line.StartsWith('==> ')) { Write-Host "$(Get-Date -Format HH:mm:ss) $line" }
    }
}
Start-Sleep -Seconds 1
$reader.Dispose()
Get-Content $log
if (-not (Test-Path $end)) {
    Write-Output "Not done after $Minutes minutes. What still runs:"
    Get-CimInstance Win32_Process | Where-Object { $_.CreationDate -gt (Get-Date).AddMinutes(-$Minutes - 5) } |
        Format-Table ProcessId, ParentProcessId, CommandLine -Wrap | Out-String -Width 220
    taskkill /T /F /PID $started.ProcessId | Out-Null
    exit 1
}
$code = [int](Get-Content $end)
Remove-Item -Recurse -Force $folder -ErrorAction SilentlyContinue
exit $code
