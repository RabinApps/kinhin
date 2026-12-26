# Adds folders to the PATH of every process that starts from now on, and of this one.
function Add-ToPath($Folders) {
    $path = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    [Environment]::SetEnvironmentVariable('Path', (@($Folders) + $path) -join ';', 'Machine')
    $env:Path = (@($Folders) + $env:Path) -join ';'
}

# Jobs check out with Git, and many of their steps are for its Bash.
if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
    $release = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/git-for-windows/git/releases/latest'
    $asset = @($release.assets | Where-Object { $_.name -match '^PortableGit-[0-9.]+-64-bit\.7z\.exe$' })[0]
    # A program that unpacks itself.
    $unpack = Join-Path ([IO.Path]::GetTempPath()) 'git\unpack.exe'
    Install-Release $asset.name $asset.browser_download_url ($asset.digest -replace '^sha256:', '') $unpack
    $unpacking = Start-Process -FilePath $unpack -ArgumentList '-y -o"C:\git"' -Wait -PassThru
    Remove-Item -LiteralPath (Split-Path -Parent $unpack) -Recurse -Force
    if ($unpacking.ExitCode -ne 0) { throw "kinhin: Git could not be unpacked (exit $($unpacking.ExitCode))" }
    Add-ToPath 'C:\git\cmd', 'C:\git\bin'
}
git.exe --version

# The runner of Gitea and Forgejo has no Node.js of its own for the actions, as the others do.
if (-not (Get-Command node.exe -ErrorAction SilentlyContinue)) {
    $releases = 'https://nodejs.org/dist/latest-v24.x'
    $list = Join-Path ([IO.Path]::GetTempPath()) 'kinhin-digests'
    Invoke-WebRequest -UseBasicParsing -Uri "$releases/SHASUMS256.txt" -OutFile $list
    $found = @(Get-Content -LiteralPath $list | Where-Object { $_ -match '^[0-9a-f]{64}  node-v[0-9.]+-win-x64\.zip$' })
    if ($found.Count -ne 1) { throw 'kinhin: nodejs.org did not say which version of Node.js is the newest' }
    $digest, $archive = $found[0] -split '  '
    Install-Release $archive "$releases/$archive" $digest 'C:\nodejs'
    Add-ToPath ('C:\nodejs\' + ($archive -replace '\.zip$', ''))
}
node.exe --version
