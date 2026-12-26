# Without redirections of its own, Start-Process hands over none of this script's pipes. The runner would hold them open,
# and `docker exec` would wait for the end of its job.
$run = '/d /c run.cmd{{arguments}} > run.log 2>&1 < NUL'
$runner = Start-Process -FilePath cmd.exe -ArgumentList $run -WorkingDirectory $agent -WindowStyle Hidden -PassThru
# Without this, .NET forgets the process and its exit code when it ends.
$null = $runner.Handle
# A runner that dies at once (bad config, job already cancelled) must fail the registration with its own output, not look
# started.
Start-Sleep -Seconds {{seconds}}
if ({{failed}}) {
    'runner exited immediately:'
    Get-Content -LiteralPath run.log -Tail 20
    exit 1
}
'runner started'
