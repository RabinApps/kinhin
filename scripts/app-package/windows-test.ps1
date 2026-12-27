# Installs the MSI, upgrades it while the app and the daemon run, and removes it. It changes this machine, so it runs only
# where CI is set, or with -Force. Needs an administrator.
#
#   scripts/app-package/windows-test.ps1 -Old <msi> -New <msi of a higher version> -Failing <msi that fails> -Version <old version>
param(
    [Parameter(Mandatory)][string]$Old,
    [Parameter(Mandatory)][string]$New,
    [Parameter(Mandatory)][string]$Failing,
    [Parameter(Mandatory)][string]$Version,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
if (-not $env:CI -and -not $Force) { throw 'this changes the machine: run it in CI, or with -Force' }

$app = "$env:ProgramFiles\kinhin"
$data = "$env:LOCALAPPDATA\Kinhin"
$shortcut = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Kinhin.lnk"
$key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
$work = Join-Path ([IO.Path]::GetTempPath()) "kinhin-test-$([guid]::NewGuid())"
New-Item -ItemType Directory $work | Out-Null

function Ok($text) { Write-Output "  ok: $text" }
function Check($condition, $text) { if (-not $condition) { throw "FAIL: $text" } }
# Without the names of variables in it being replaced.
function MachinePath { (Get-Item $key).GetValue('Path', '', 'DoNotExpandEnvironmentNames') }
function PathEntries { @((MachinePath) -split ';' | Where-Object { $_.TrimEnd('\') -eq $app }).Count }
# The files that Windows deletes at its next start.
function AtRestart {
    $manager = Get-Item 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
    @($manager.GetValue('PendingFileRenameOperations', @()) | Where-Object { $_ } | ForEach-Object { $_ -replace '^!?\\\?\?\\', '' })
}
function Entries {
    @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -eq 'Kinhin' })
}

# Runs Windows Installer without windows, and returns its exit code. 3010 means that it is done, and that a file in use goes
# at the next start of Windows.
$script:runs = 0
function Installer($verb, $file) {
    $script:runs++
    $log = "$work\msi.log"
    $process = Start-Process msiexec.exe -PassThru -ArgumentList @($verb, "`"$file`"", '/qn', '/norestart', '/l*v', "`"$log`"")
    if (-not $process.WaitForExit(300000)) { $process.Kill(); throw "FAIL: msiexec $verb did not end" }
    $process.WaitForExit()
    Copy-Item $log "$work\msi-$($script:runs).log" -ErrorAction SilentlyContinue
    $process.ExitCode
}
# What the installer said about a file that it left behind, in each of its runs.
function Explain($files) {
    Write-Host "at the next start of Windows: $((AtRestart) -join ', ')"
    foreach ($file in $files) {
        foreach ($run in 1..$script:runs) {
            Select-String -SimpleMatch $file.Name "$work\msi-$run.log" -ErrorAction SilentlyContinue |
                Select-Object -First 5 | ForEach-Object { Write-Host "run ${run}: $($_.Line)" }
        }
    }
}
function Expect($code, $allowed, $text) {
    if ($code -in $allowed) { return }
    Get-Content "$work\msi.log" -ErrorAction SilentlyContinue | Select-String 'Return value 3|Error \d+|MainEngineThread' -Context 5, 1 |
        Select-Object -Last 10 | Out-String | Write-Output
    throw "FAIL: $text ended with $code"
}

# The command, found on the PATH that a new terminal has.
function Run-Kinhin([string[]]$arguments) {
    $kept = $env:Path
    try {
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
        $found = (Get-Command kinhin -ErrorAction Stop).Source
        Check ($found -eq "$app\kinhin.exe") "kinhin on the PATH is $found"
        & $found @arguments 2>&1 | Out-String
    } finally { $env:Path = $kept }
}
# Start-Process hands over to the shell of Windows, so the program inherits no output, and the step can end while it runs.
function Launch($program, $arguments) {
    $options = if ($arguments) { @{ ArgumentList = $arguments; WindowStyle = 'Hidden' } } else { @{} }
    (Start-Process $program -PassThru @options).Id
}
function Lives($id) { $null -ne (Get-Process -Id $id -ErrorAction SilentlyContinue) }
# Whether the app says in its log that it reached the daemon, `$times` times so far.
function Attached($times) {
    @(Select-String -SimpleMatch 'attached to the daemon' "$data\logs\kinhin-app.log" -ErrorAction SilentlyContinue).Count -ge $times
}
# The kinhin.exe that carries the calls of the app.
function Relays { @(Get-CimInstance Win32_Process -Filter "Name = 'kinhin.exe'" | Where-Object { $_.CommandLine -like '*__app-relay*' }) }
# The task that starts the daemon when this user logs on.
function DaemonTask { Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'kinhin-daemon-*' } }
function Answers { (Run-Kinhin @('status', '--json')) -match '"daemonRunning": true' }

$appId = $null
$daemonId = $null
try {
    Check (-not (Test-Path $app)) "$app is there already"
    Check (-not (Test-Path $data)) "$data is there already"
    $before = MachinePath

    $broken = "$work\broken.msi"
    [IO.File]::WriteAllBytes($broken, [byte[]](Get-Content $Old -AsByteStream -TotalCount 1000000))
    Check ((Installer '/i' $broken) -ne 0) 'a broken file was installed'
    Check (-not (Test-Path $app)) 'a broken file left something'
    Ok 'a broken file is refused and leaves nothing'

    Expect (Installer '/i' $Old) @(0) 'the install'
    Check ((Entries).Count -eq 1) 'it is not in the list of apps'
    Ok "installed $((Entries)[0].DisplayVersion)"
    Check (-not (Get-Process kinhin, kinhin_app -ErrorAction SilentlyContinue)) 'the install started something'
    Check (-not (Get-Service '*kinhin*')) 'the install added a service'
    Check (-not (Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like '*kinhin*' })) 'the install added a task'
    Check (-not (Test-Path $data)) 'the install made files of the user'
    Ok 'nothing was started'
    Check ((PathEntries) -eq 1) "the PATH has $(PathEntries) entries: $(MachinePath)"
    $said = (Run-Kinhin @('--version')).Trim()
    Check ($said.Split(' ')[-1] -eq $Version) "the CLI says '$said', not $Version"
    Ok "$said, from the PATH"
    $target = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut).TargetPath
    Check ($target -eq "$app\kinhin_app.exe") "the start menu opens '$target'"
    Ok 'the start menu has the app'

    New-Item -ItemType Directory $data | Out-Null
    Set-Content "$data\mine.txt" 'mine'
    $daemonId = Launch "$app\kinhin.exe" 'daemon'
    for ($i = 0; $i -lt 30 -and -not (Answers); $i++) { Start-Sleep -Seconds 1 }
    Check (Answers) 'the daemon does not answer'
    $appId = Launch "$app\kinhin_app.exe"
    Start-Sleep -Seconds 20
    Check (Lives $appId) 'the app ended by itself'
    $log = "$data\logs\kinhin-app.log"
    Check ((Test-Path $log) -and (Select-String -Quiet 'the app starts' $log)) 'the app did not get to its start'
    for ($i = 0; $i -lt 30 -and -not (Attached 1); $i++) { Start-Sleep -Seconds 1 }
    Check (Attached 1) "the app does not reach the daemon: $(Get-Content $log -Tail 20 | Out-String)"
    $relay = Relays
    Check ($relay.Count -eq 1 -and $relay[0].ParentProcessId -eq $appId) "the app has $($relay.Count) relays, not one of its own"
    Check ((Get-Process -Id $relay[0].ProcessId).MainWindowHandle -eq 0) 'the relay has a window'
    Ok 'the app and the daemon run, and talk'
    # The installer cannot set aside a file that does not let itself be renamed: it leaves a copy behind.
    $locked = @(Get-ChildItem -File "$app\data\flutter_assets\assets\icons" | Where-Object {
            try { Rename-Item $_.FullName "$($_.Name).moved" } catch { return $true }
            Rename-Item "$($_.FullName).moved" $_.Name
            $false
        })
    Check ($locked.Count -eq 0) "the app keeps locked: $($locked.FullName -join ', ')"
    Ok 'the app locks none of its icons'

    $installed = (Entries)[0].DisplayVersion
    Expect (Installer '/i' $Failing) @(1603) 'the upgrade that must fail'
    Check ((Entries).Count -eq 1 -and (Entries)[0].DisplayVersion -eq $installed) 'a failed upgrade changed the installed version'
    Check ((PathEntries) -eq 1 -and (Test-Path $shortcut)) 'a failed upgrade took the PATH or the start menu'
    Check ((Run-Kinhin @('--version')).Trim() -eq $said) 'the CLI is broken after a failed upgrade'
    Check ((Lives $appId) -and (Lives $daemonId) -and (Answers)) 'a failed upgrade ended the app or the daemon'
    Ok "a failed upgrade leaves $installed, and what runs"

    $code = Installer '/i' $New
    Expect $code @(0, 3010) 'the upgrade'
    Check ((Entries).Count -eq 1 -and (Entries)[0].DisplayVersion -ne $installed) 'the old version is still in the list of apps'
    Check ((PathEntries) -eq 1) "after the upgrade the PATH has $(PathEntries) entries"
    Check ((Test-Path "$app\kinhin.exe") -and (Test-Path "$app\kinhin_app.exe")) 'the upgrade moved the programs'
    Check (Lives $daemonId) 'the upgrade ended the daemon'
    Check (Lives $appId) 'the upgrade ended the app'
    Check (Answers) 'the old daemon does not answer the new CLI'
    Ok "upgraded to $((Entries)[0].DisplayVersion) (exit code $code); the app and the daemon run on"

    Check ((Installer '/i' $Old) -ne 0) 'an older version was installed over a newer one'
    Check ((Entries).Count -eq 1 -and (Test-Path "$app\kinhin.exe")) 'the refused downgrade changed something'
    Ok 'an older version is refused'

    Stop-Process -Id $appId, $daemonId -Force
    Start-Sleep -Seconds 2
    $appId = Launch "$app\kinhin_app.exe"
    Start-Sleep -Seconds 15
    Check (Lives $appId) 'the app of the new version ended by itself'
    Ok 'the app of the new version runs'
    Stop-Process -Id $appId -Force
    Start-Sleep -Seconds 2
    Check ((Relays).Count -eq 0) 'a relay outlived its app'
    Ok 'the relay ends with the app, also when that is killed'

    $said = Run-Kinhin @('daemon', 'install')
    Check ($LASTEXITCODE -eq 0) "the daemon was not installed: $said"
    Check (@(DaemonTask).Count -eq 1) 'the daemon has no task'
    Check (Answers) 'the daemon of the task does not answer'
    $said = Run-Kinhin @('daemon', 'restart')
    Check ($LASTEXITCODE -eq 0 -and (Answers)) "the daemon was not restarted: $said"
    $said = Run-Kinhin @('daemon', 'uninstall')
    Check ($LASTEXITCODE -eq 0) "the daemon was not removed: $said"
    Check (@(DaemonTask).Count -eq 0) 'the task is still there'
    Check (-not (Get-Process kinhin, kinhin-background -ErrorAction SilentlyContinue)) 'the daemon still runs'
    Ok 'the daemon runs as a task, restarts, and goes without a trace'

    Expect (Installer '/x' $New) @(0, 3010) 'the removal'
    Check ((Entries).Count -eq 0) 'it is still in the list of apps'
    # A file that the old app had open during the upgrade was set aside, and goes at the next start of Windows.
    $later = AtRestart
    $left = @(Get-ChildItem -Recurse -File $app -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notin $later })
    if ($left.Count -gt 0) { Explain $left }
    Check ($left.Count -eq 0) "left behind: $($left.FullName -join ', ')"
    Check (-not (Test-Path $shortcut)) 'the start menu still has it'
    Check ((MachinePath) -eq $before) "the PATH was '$before' and is '$(MachinePath)'"
    Check ((Get-Content "$data\mine.txt") -eq 'mine') "the removal took the user's files"
    Ok "removed; nothing is left but the user's files"
} finally {
    DaemonTask | ForEach-Object { Stop-ScheduledTask $_.TaskName; Unregister-ScheduledTask $_.TaskName -Confirm:$false }
    foreach ($id in $appId, $daemonId) { if ($id) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue } }
    Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
Write-Output 'package test: passed'
