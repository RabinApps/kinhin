$ErrorActionPreference = 'Stop'
# Scripts run in it before Windows has set itself up.
for ($try = 0; $true; $try++) {
    $setup = Get-ItemProperty -Path 'HKLM:\SYSTEM\Setup'
    if (-not $setup.SystemSetupInProgress -and -not $setup.OOBEInProgress) { break }
    if ($try -ge 360) { throw 'Windows did not finish setting itself up within half an hour' }
    Start-Sleep -Seconds 5
}
# They hold the password.
foreach ($answers in 'Panther\unattend.xml', 'Panther\unattend-original.xml', 'System32\Sysprep\unattend.xml') {
    Remove-Item -LiteralPath (Join-Path $env:SystemRoot $answers) -Force -ErrorAction SilentlyContinue
}
# Windows on a PC runs no script file at all, so a step of a job would fail.
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine -Force
# A VM lives for one job: it must not fall asleep in it, nor spend it on updates that are thrown away.
powercfg.exe /change standby-timeout-ac 0
powercfg.exe /hibernate off
$updates = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
New-Item -Path $updates -Force | Out-Null
Set-ItemProperty -Path $updates -Name NoAutoUpdate -Value 1 -Type DWord
