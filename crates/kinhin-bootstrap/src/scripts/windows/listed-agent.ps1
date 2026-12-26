$agent = '{{folder}}'
# An agent in the image saves every job this download.
if (-not (Test-Path -LiteralPath (Join-Path $agent '{{program}}'))) {
    $digest = Get-ListedDigest '{{release}}/{{list}}' '{{asset}}'
    Install-Release '{{what}}' '{{release}}/{{asset}}' $digest {{path}}
}
