$ErrorActionPreference = 'Stop'
# Windows PowerShell draws a progress bar for each download, which makes it many times slower.
$ProgressPreference = 'SilentlyContinue'
$agent = 'C:\actions-runner'
$listener = Join-Path $agent 'bin\Runner.Listener.exe'
# A runner in the image saves every job this download, and GitHub's limit of 60 such questions an hour.
if (-not (Test-Path -LiteralPath $listener)) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    # Always the newest one: GitHub refuses a runner that is older than a month or so.
    $release = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/actions/runner/releases/latest'
    $version = $release.tag_name -replace '^v', ''
    if ($version -notmatch '^[0-9]+(\.[0-9]+)+$') {
        throw 'kinhin: GitHub did not say which version of its runner is the newest'
    }
    if ($release.body -notmatch '<!-- BEGIN SHA win-x64 -->([0-9a-fA-F]{64})<!-- END SHA win-x64 -->') {
        throw "kinhin: GitHub publishes no SHA-256 for its runner $version, so the download cannot be checked"
    }
    $digest = $Matches[1]
    $archive = Join-Path ([IO.Path]::GetTempPath()) 'actions-runner.zip'
    $url = "https://github.com/actions/runner/releases/download/v$version/actions-runner-win-x64-$version.zip"
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $archive
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash -ne $digest) {
        throw "kinhin: the download of GitHub's runner $version does not have the published SHA-256"
    }
    # What an earlier try left would stop the unpacking.
    if (Test-Path -LiteralPath $agent) { Remove-Item -LiteralPath $agent -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($archive, $agent)
    Remove-Item -LiteralPath $archive
}
Set-Location -LiteralPath $agent
# An agent left from an earlier registration would hold the runner's session and make the new one fail to connect.
Get-Process -Name 'Runner.Listener' -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq $listener } | Stop-Process -Force
