$ErrorActionPreference = 'Stop'
$folders = 'C:\actions-runner\_diag\pages', 'C:\azure-agent\_diag\pages', 'C:\gitea-runner\joblogs'
$output = [Console]::OpenStandardOutput()
$buffer = New-Object byte[] 65536
# The number of each file, and how much of it was read.
$numbers = @{}
$offsets = @{}
$last = ''
$is_first = $true
$end = (Get-Date).AddHours(6)
while ((Get-Date) -lt $end) {
    # The one runner of the container is of the same user as this script, so a link of its job leads to nothing that the job
    # could not print by itself.
    foreach ($file in Get-ChildItem -Path $folders -Filter *.log -File -ErrorAction SilentlyContinue) {
        $path = $file.FullName
        try {
            $page = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite, Delete')
        } catch {
            continue
        }
        try {
            if (-not $numbers.ContainsKey($path)) {
                $numbers[$path] = $numbers.Count + 1
                $offsets[$path] = if ($resume -and $is_first) { $page.Length } else { 0 }
            }
            # What the folder says about the length is late while the runner writes.
            if ($page.Length -le $offsets[$path]) { continue }
            # A header only when the file changes, so that nothing is put into a letter of several bytes.
            if ($last -ne $path) {
                # A job can choose the name of a file: nothing in it may start another header.
                $job = ($file.BaseName -split '_')[0] -replace '[^A-Za-z0-9.-]', ''
                if ($job.Length -gt 64) { $job = $job.Substring(0, 64) }
                if (-not $job) { $job = 'x' }
                $header = [Text.Encoding]::ASCII.GetBytes("$([char]30)KINHIN-STEP $($numbers[$path]) 1 $job`n")
                $output.Write($header, 0, $header.Length)
                $last = $path
            }
            $null = $page.Seek($offsets[$path], 'Begin')
            while (($count = $page.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $offsets[$path] += $count
                # Only this script writes the character that starts a header.
                [byte[]]$text = @($buffer[0..($count - 1)] -ne 30)
                $output.Write($text, 0, $text.Length)
            }
            $output.Flush()
        } finally {
            $page.Dispose()
        }
    }
    $is_first = $false
    Start-Sleep -Seconds 1
}
