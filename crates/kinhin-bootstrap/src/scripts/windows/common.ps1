$ErrorActionPreference = 'Stop'
# Windows PowerShell draws a progress bar for each download, which makes it many times slower.
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Puts a published file at $Path, or what is in it when it is an archive. Nothing is left there of one that is not the
# published one.
function Install-Release($What, $Url, $Digest, $Path) {
    if ($Digest -notmatch '^[0-9a-fA-F]{64}$') {
        throw "kinhin: there is no published SHA-256 for $What, so the download cannot be checked"
    }
    $file = Join-Path ([IO.Path]::GetTempPath()) 'kinhin-download'
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $file
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash -ne $Digest) {
        Remove-Item -LiteralPath $file
        throw "kinhin: the download of $What does not have the published SHA-256"
    }
    # What an earlier try left would stop the unpacking.
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
    if ($Url -like '*.zip') {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($file, $Path)
        Remove-Item -LiteralPath $file
    } else {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
        Move-Item -LiteralPath $file -Destination $Path
    }
}

# The SHA-256 of $Name in a published list with a line `<SHA-256>  <name>` for each file.
function Get-ListedDigest($Url, $Name) {
    $list = Join-Path ([IO.Path]::GetTempPath()) 'kinhin-digests'
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $list
    foreach ($line in Get-Content -LiteralPath $list) {
        $digest, $file = $line.Trim() -split '\s+\*?', 2
        if ($file -ceq $Name) { return $digest }
    }
}
