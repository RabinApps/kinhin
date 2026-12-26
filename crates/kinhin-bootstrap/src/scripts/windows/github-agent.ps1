$agent = 'C:\actions-runner'
# A runner in the image saves every job this download, and GitHub's limit of 60 such questions an hour.
if (-not (Test-Path -LiteralPath (Join-Path $agent 'bin\Runner.Listener.exe'))) {
    # Always the newest one: GitHub refuses a runner that is older than a month or so.
    $release = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/actions/runner/releases/latest'
    $version = $release.tag_name -replace '^v', ''
    if ($version -notmatch '^[0-9]+(\.[0-9]+)+$') {
        throw 'kinhin: GitHub did not say which version of its runner is the newest'
    }
    $digest = ''
    if ($release.body -match '<!-- BEGIN SHA win-x64 -->([0-9a-fA-F]{64})<!-- END SHA win-x64 -->') {
        $digest = $Matches[1]
    }
    $url = "https://github.com/actions/runner/releases/download/v$version/actions-runner-win-x64-$version.zip"
    Install-Release "GitHub's runner $version" $url $digest $agent
}
