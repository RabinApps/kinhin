# What is missing, the first of it.
$problem = 'none'
if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { $problem = 'module' }
elseif ((Get-Service -Name vmms -ErrorAction SilentlyContinue).Status -ne 'Running') { $problem = 'service' }
elseif (-not (Test-Rights)) { $problem = 'rights' }
elseif (-not (Get-VMSwitch | Where-Object { $_.Name -eq $request.switch })) { $problem = 'switch' }
elseif (-not (Test-Path -LiteralPath $request.image -PathType Leaf)) { $problem = 'image' }
Write-Answer $problem
